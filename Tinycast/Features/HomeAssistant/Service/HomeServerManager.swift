import Foundation

/// Every home the user has added, each with a connection of its own.
@MainActor
@Observable
final class HomeServerManager {
    private(set) var servers: [HomeServer] = []
    private(set) var isOpen = false
    let outlines: HomeOutlineStore

    private var stores: [UUID: HomeStore] = [:]
    @ObservationIgnored private let loadServers: () -> [HomeServer]
    @ObservationIgnored private let makeSocket: (HomeAddress) -> any HomeSocket
    @ObservationIgnored private let timing: HomeStore.Timing

    init(
        outlines: HomeOutlineStore, loadServers: @escaping () -> [HomeServer],
        makeSocket: @escaping (HomeAddress) -> any HomeSocket = { HomeWebSocket(address: $0) },
        timing: HomeStore.Timing = .init()
    ) {
        self.outlines = outlines
        self.loadServers = loadServers
        self.makeSocket = makeSocket
        self.timing = timing
    }

    func store(_ server: UUID) -> HomeStore? { stores[server] }

    func title(_ server: UUID) -> String {
        let outline = outlines.outlines[server]
        return servers.first { $0.id == server }?.title(outline: outline) ?? outline?.name ?? ""
    }

    // MARK: - Lifetime

    /// Settings runs in another process, so the list it saved is read again on every open.
    func open() {
        isOpen = true
        reload()
        for store in stores.values { store.open() }
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        for store in stores.values { store.close() }
    }

    func reload() {
        let loaded = loadServers()
        for (id, store) in stores where !loaded.contains(where: { $0.id == id }) {
            store.disconnect()
            stores[id] = nil
        }
        servers = loaded
        for server in loaded where stores[server.id] == nil { stores[server.id] = makeStore(server.id) }
        // Compared outside `servers`: a sort in place holds it while `title` reads it.
        let titles = loaded.map { (server: $0, title: title($0.id)) }
        servers = titles.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            .map(\.server)
    }

    private func makeStore(_ id: UUID) -> HomeStore {
        let store = HomeStore(
            loadCredentials: { [weak self] in self?.servers.first { $0.id == id }?.credentials },
            makeSocket: makeSocket, timing: timing)
        store.onLoad = { [weak self] directory in
            guard let self, let server = servers.first(where: { $0.id == id }) else { return }
            outlines.set(directory.outline(named: server.name), for: id)
        }
        return store
    }

    /// One home connected for one command, and let go of again unless a screen holds it.
    func connected(to server: UUID) async throws -> HomeStore {
        if stores[server] == nil { reload() }
        guard let store = stores[server] else { throw HomeError.lost }
        store.open()
        defer { if !isOpen { store.close() } }
        try await store.ready()
        return store
    }

    /// Homes added before their rooms were kept are asked for them once.
    func learnMissingOutlines() async {
        reload()
        for server in servers where outlines.outlines[server.id] == nil {
            _ = try? await connected(to: server.id)
        }
    }
}
