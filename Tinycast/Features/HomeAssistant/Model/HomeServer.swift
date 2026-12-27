import Foundation

/// Address and token together, so no setting or import can send the token somewhere else.
struct HomeCredentials: Equatable, Sendable {
    let address: HomeAddress
    let token: String
}

/// One Home Assistant the user has added.
struct HomeServer: Identifiable, Equatable, Sendable {
    let id: UUID
    /// The user's own name for it; empty means the home's.
    var name: String
    var credentials: HomeCredentials

    /// The home's own name stands in once it has been heard.
    func title(outline: HomeOutline?) -> String {
        [name, outline?.name ?? "", credentials.address.url.host() ?? ""].first { !$0.isEmpty } ?? ""
    }
}

/// A room or device by its server too, because two homes may both have a `light.kitchen`.
struct HomeItemID: Hashable, Sendable {
    let server: UUID
    let id: String

    init(server: UUID, id: String) {
        self.server = server
        self.id = id
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: "/", maxSplits: 1)
        guard parts.count == 2, let server = UUID(uuidString: String(parts[0])) else { return nil }
        self.init(server: server, id: String(parts[1]))
    }

    var rawValue: String { server.uuidString.lowercased() + "/" + id }

    static let roomPrefix = "home-room:"
    static let devicePrefix = "home-device:"

    var roomEntryID: String { Self.roomPrefix + rawValue }
    var deviceEntryID: String { Self.devicePrefix + rawValue }

    init?(entryID: String) {
        guard let prefix = [Self.roomPrefix, Self.devicePrefix].first(where: entryID.hasPrefix) else {
            return nil
        }
        self.init(rawValue: String(entryID.dropFirst(prefix.count)))
    }
}
