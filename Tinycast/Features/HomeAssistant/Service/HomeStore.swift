import Foundation

/// The home as last heard: connected while its screen is up and for a short while after.
@MainActor
@Observable
final class HomeStore {
    enum Phase: Equatable {
        case notSetUp
        case connecting
        case ready
        case failed(HomeError)
    }

    struct Timing: Sendable {
        /// Kept after the screen goes, so a second visit is instant.
        var linger: Duration = .seconds(120)
        var connect: Duration = .seconds(12)
        /// How long a row may show what was asked for before the home has said so.
        var anticipation: Duration = .seconds(6)
        var ping: Duration = .seconds(30)
    }

    private(set) var phase: Phase = .notSetUp
    private(set) var directory = HomeDirectory()

    @ObservationIgnored private let loadCredentials: () -> HomeCredentials?
    @ObservationIgnored private let makeSocket: (HomeAddress) -> any HomeSocket
    @ObservationIgnored private let timing: Timing
    @ObservationIgnored private var credentials: HomeCredentials?
    @ObservationIgnored private var connection: HomeConnection?
    @ObservationIgnored private var attempt: Task<Void, Never>?
    @ObservationIgnored private var lingering: Task<Void, Never>?
    @ObservationIgnored private var pinging: Task<Void, Never>?
    @ObservationIgnored private var early: [HomeStateChange] = []
    /// What the home last said of a row that is showing what was asked for instead.
    @ObservationIgnored private var reported: [String: HomeEntity] = [:]
    @ObservationIgnored private(set) var isOpen = false

    init(
        loadCredentials: @escaping () -> HomeCredentials?,
        makeSocket: @escaping (HomeAddress) -> any HomeSocket = { HomeWebSocket(address: $0) },
        timing: Timing = Timing()
    ) {
        self.loadCredentials = loadCredentials
        self.makeSocket = makeSocket
        self.timing = timing
    }

    var address: HomeAddress? { credentials?.address }

    // MARK: - Lifetime

    /// Settings runs in another process, so what it saved is read again on every open.
    func open() {
        isOpen = true
        lingering?.cancel()
        let current = loadCredentials()
        guard let current else {
            disconnect()
            credentials = nil
            directory = HomeDirectory()
            phase = .notSetUp
            return
        }
        if current != credentials {
            disconnect()
            directory = HomeDirectory()
            credentials = current
        } else if phase == .ready || phase == .connecting {
            return
        }
        connect()
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        lingering = Task { [weak self, timing] in
            try? await Task.sleep(for: timing.linger)
            guard !Task.isCancelled else { return }
            self?.disconnect()
        }
    }

    func disconnect() {
        attempt?.cancel()
        attempt = nil
        pinging?.cancel()
        connection?.close()
        connection = nil
        early = []
        reported = [:]
        if phase != .notSetUp { phase = .failed(.lost) }
    }

    private func connect() {
        disconnect()
        guard let credentials else { return }
        phase = .connecting
        let connection = HomeConnection(socket: makeSocket(credentials.address))
        self.connection = connection
        connection.onChange = { [weak self] in self?.receive($0) }
        attempt = Task { [weak self, timing] in
            let deadline = Task {
                try await Task.sleep(for: timing.connect)
                connection.close()
            }
            defer { deadline.cancel() }
            do {
                let directory = try await Self.load(over: connection, token: credentials.token)
                self?.connected(connection, directory)
            } catch {
                let failure = error as? HomeError ?? .lost
                let late = failure == .lost
                self?.failed(
                    connection, late ? .unreachable(isLocal: credentials.address.isLocal) : failure)
            }
        }
    }

    /// Subscribed before the states are asked for, so no change falls between the two.
    private static func load(
        over connection: HomeConnection, token: String
    ) async throws -> HomeDirectory {
        try await connection.authenticate(token: token)
        try await connection.request("subscribe_events", ["event_type": .string("state_changed")])
        async let areas = connection.request("config/area_registry/list")
        async let devices = connection.request("config/device_registry/list")
        async let registry = connection.request("config/entity_registry/list_for_display")
        async let states = connection.request("get_states")
        return await build(
            areas: try await areas, devices: try await devices, registry: try await registry,
            states: try await states)
    }

    @concurrent
    private nonisolated static func build(
        areas: JSONValue, devices: JSONValue, registry: JSONValue, states: JSONValue
    ) async -> HomeDirectory {
        HomeDirectory(areas: areas, devices: devices, registry: registry, states: states)
    }

    private func connected(_ connection: HomeConnection, _ loaded: HomeDirectory) {
        guard connection === self.connection else { return connection.close() }
        directory = loaded
        phase = .ready
        let missed = early
        early = []
        missed.forEach(receive)
        connection.onClose = { [weak self] _ in self?.dropped(connection) }
        pinging = Task { [weak self, timing] in
            while !Task.isCancelled {
                try? await Task.sleep(for: timing.ping)
                guard !Task.isCancelled, let self else { return }
                await ping(connection)
            }
        }
    }

    private func failed(_ connection: HomeConnection, _ error: HomeError) {
        connection.close()
        guard connection === self.connection else { return }
        self.connection = nil
        phase = .failed(error)
    }

    /// A connection that had worked is worth one more try while someone is looking at it.
    private func dropped(_ connection: HomeConnection) {
        guard connection === self.connection else { return }
        disconnect()
        if isOpen { connect() }
    }

    /// A Mac that slept keeps a socket nobody answers, which only an unanswered ping reveals.
    private func ping(_ connection: HomeConnection) async {
        let deadline = Task { [timing] in
            try await Task.sleep(for: timing.connect)
            connection.closeAsLost()
        }
        _ = try? await connection.request("ping")
        deadline.cancel()
    }

    // MARK: - State

    private func receive(_ change: HomeStateChange) {
        guard phase == .ready else {
            early.append(change)
            return
        }
        switch change {
        case .updated(let entity): reported[entity.id] = nil
        case .removed(let id): reported[id] = nil
        }
        directory.apply(change)
    }

    /// Shown at once, sent, and taken back unless the home agrees.
    func perform(_ command: HomeCommand, on entities: [HomeEntity]) async throws {
        guard phase == .ready, let connection else { throw HomeError.lost }
        let targets = entities.compactMap { directory.entity(id: $0.id) }
        guard let call = Self.call(command, for: targets) else { return }
        for target in targets where reported[target.id] == nil { reported[target.id] = target }
        directory.replace(targets.map { $0.anticipating(command) })
        do {
            try await connection.request("call_service", call.payload)
        } catch {
            settle(targets.map(\.id))
            throw error
        }
        let asked = directory.entities(ids: targets.map(\.id))
        Task { [weak self, timing] in
            try? await Task.sleep(for: timing.anticipation)
            guard let self else { return }
            // A later press of the same row has its own wait.
            settle(asked.filter { self.directory.entity(id: $0.id) == $0 }.map(\.id))
        }
    }

    private static func call(_ command: HomeCommand, for targets: [HomeEntity]) -> HomeServiceCall? {
        guard let first = targets.first, let call = first.call(for: command) else { return nil }
        return HomeServiceCall(
            domain: call.domain, service: call.service, entityIDs: targets.map(\.id), data: call.data)
    }

    private func settle(_ ids: [String]) {
        let unconfirmed = ids.compactMap { reported.removeValue(forKey: $0) }
        if !unconfirmed.isEmpty { directory.replace(unconfirmed) }
    }
}
