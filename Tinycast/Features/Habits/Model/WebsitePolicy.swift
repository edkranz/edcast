import Foundation

/// What may be kept of the page in front.
enum WebsitePolicy {
    private static let privateMarkers = ["private browsing", "incognito", "inprivate", "private window"]

    /// Best effort: a browser that doesn't say so in its title can't be told apart.
    static func isPrivate(title: String) -> Bool {
        let title = title.lowercased()
        return privateMarkers.contains { title.contains($0) }
    }

    /// The host alone, so a path or query never leaves the reader.
    static func site(of url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
            let host = url.host(percentEncoded: false)?.lowercased(), !host.isEmpty
        else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
