import Foundation

/// One signed-in conversation: numbered requests out, their answers and state changes back.
@MainActor
final class HomeConnection {
    var onChange: ((HomeStateChange) -> Void)?
    var onClose: ((HomeError) -> Void)?

    private let socket: any HomeSocket
    private var lastID = 0
    private var waiting: [Int: CheckedContinuation<JSONValue, any Error>] = [:]
    private var pump: Task<Void, Never>?
    /// One at a time: Home Assistant refuses a number lower than the last it saw.
    private var sending: Task<Void, Never>?
    private var isClosed = false

    init(socket: any HomeSocket) {
        self.socket = socket
    }

    /// Home Assistant speaks first; the token goes out only once it has asked.
    func authenticate(token: String) async throws {
        while true {
            for message in await HomeMessage.parse(try await socket.receive()) {
                switch message {
                case .authRequired:
                    try await send(["type": .string("auth"), "access_token": .string(token)])
                case .authOK:
                    listen()
                    return
                case .authInvalid: throw HomeError.refusedToken
                default: break
                }
            }
        }
    }

    /// Patient, because the first try waits on macOS asking about the local network.
    static func check(_ credentials: HomeCredentials, timeout: Duration = .seconds(45)) async throws {
        let connection = HomeConnection(socket: HomeWebSocket(address: credentials.address))
        let deadline = Task {
            try await Task.sleep(for: timeout)
            connection.close()
        }
        defer {
            deadline.cancel()
            connection.close()
        }
        try await connection.authenticate(token: credentials.token)
    }

    @discardableResult
    func request(_ type: String, _ payload: [String: JSONValue] = [:]) async throws -> JSONValue {
        guard !isClosed else { throw HomeError.lost }
        lastID += 1
        let id = lastID
        var message = payload
        message["id"] = .number(Double(id))
        message["type"] = .string(type)
        return try await withCheckedThrowingContinuation { continuation in
            waiting[id] = continuation
            sending = Task { [previous = sending] in
                await previous?.value
                do { try await send(message) } catch { end(with: .lost) }
            }
        }
    }

    func close() {
        onClose = nil
        end(with: .lost)
    }

    /// Ends it as the network would, so whoever holds it hears.
    func closeAsLost() { end(with: .lost) }

    private func send(_ message: [String: JSONValue]) async throws {
        let data = try JSONSerialization.data(withJSONObject: JSONValue.object(message).jsonObject)
        try await socket.send(String(decoding: data, as: UTF8.self))
    }

    private func listen() {
        pump = Task { [weak self, socket] in
            while !Task.isCancelled {
                guard let data = try? await socket.receive() else { break }
                for message in await HomeMessage.parse(data) { self?.handle(message) }
            }
            self?.end(with: .lost)
        }
    }

    private func handle(_ message: HomeMessage) {
        switch message {
        case .result(let id, let value): waiting.removeValue(forKey: id)?.resume(returning: value)
        case .pong(let id): waiting.removeValue(forKey: id)?.resume(returning: .null)
        case .failure(let id, let text):
            waiting.removeValue(forKey: id)?.resume(throwing: HomeError.declined(text))
        case .change(let change): onChange?(change)
        case .authRequired, .authOK, .authInvalid, .other: break
        }
    }

    private func end(with error: HomeError) {
        guard !isClosed else { return }
        isClosed = true
        pump?.cancel()
        socket.close()
        let abandoned = waiting
        waiting = [:]
        for continuation in abandoned.values { continuation.resume(throwing: error) }
        onClose?(error)
    }
}
