import Foundation

/// Where Home Assistant answers, from however it was typed.
struct HomeAddress: Equatable, Sendable {
    /// What a browser opens: scheme, host, port and any path a proxy adds, with no trailing slash.
    let url: URL

    init?(_ typed: String) {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let namesScheme = text.contains("://")
        if !namesScheme { text = "http://" + text }
        guard var parts = URLComponents(string: text), let host = parts.host, !host.isEmpty else {
            return nil
        }
        switch parts.scheme?.lowercased() {
        case "http", "ws": parts.scheme = "http"
        case "https", "wss": parts.scheme = "https"
        default: return nil
        }
        if !namesScheme {
            // Bare names on the home network speak plain HTTP on 8123; anything public is HTTPS.
            if Self.isLocal(host) { parts.port = parts.port ?? 8123 } else { parts.scheme = "https" }
        }
        parts.user = nil
        parts.password = nil
        parts.query = nil
        parts.fragment = nil
        while parts.path.hasSuffix("/") { parts.path.removeLast() }
        guard let url = parts.url else { return nil }
        self.url = url
    }

    var webSocketURL: URL {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        parts.scheme = parts.scheme == "https" ? "wss" : "ws"
        parts.path += "/api/websocket"
        return parts.url!
    }

    var isLocal: Bool { Self.isLocal(url.host() ?? "") }

    /// The token would cross the open internet in the clear.
    var isExposed: Bool { url.scheme == "http" && !isLocal }

    /// Names no public server can have; all but `.local` are repeated in Info.plist's exceptions.
    private static let homeSuffixes = [".local", ".lan", ".home", ".internal", ".home.arpa"]

    static func isLocal(_ host: String) -> Bool {
        let host = host.lowercased()
        if host.contains(":") || host.hasPrefix("[") { return true }
        let numbers = host.split(separator: ".", omittingEmptySubsequences: false).map { UInt8($0) }
        if numbers.count == 4, !numbers.contains(nil) {
            switch (numbers[0]!, numbers[1]!) {
            case (10, _), (127, _), (192, 168), (169, 254), (172, 16...31), (100, 64...127): return true
            default: return false
            }
        }
        return !host.contains(".") || homeSuffixes.contains { host.hasSuffix($0) }
    }
}
