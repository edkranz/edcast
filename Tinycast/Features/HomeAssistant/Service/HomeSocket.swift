import Foundation

/// The wire under a `HomeConnection`; the suites put a scripted home in its place.
protocol HomeSocket: Sendable {
    func send(_ text: String) async throws
    func receive() async throws -> Data
    func close()
}

final class HomeWebSocket: HomeSocket {
    /// `URLSession` caps a message at 1 MB, and one answer holds every state in the home.
    private static let largestMessage = 128 * 1024 * 1024

    /// Private and ephemeral, like every other networked surface: no cookie jar, no shared cache.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    private let task: URLSessionWebSocketTask
    private let address: HomeAddress

    init(address: HomeAddress) {
        self.address = address
        task = Self.session.webSocketTask(with: address.webSocketURL)
        task.maximumMessageSize = Self.largestMessage
        task.resume()
    }

    func send(_ text: String) async throws {
        do { try await task.send(.string(text)) } catch { throw homeError(for: error) }
    }

    func receive() async throws -> Data {
        do {
            return switch try await task.receive() {
            case .string(let text): Data(text.utf8)
            case .data(let data): data
            @unknown default: Data()
            }
        } catch {
            throw homeError(for: error)
        }
    }

    func close() { task.cancel(with: .goingAway, reason: nil) }

    private func homeError(for error: any Error) -> HomeError {
        (error as? URLError)?.code == .appTransportSecurityRequiresSecureConnection
            ? .needsHTTPS : .unreachable(isLocal: address.isLocal)
    }
}
