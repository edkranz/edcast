import Foundation

/// Address and token together, so no setting or import can send the token somewhere else.
struct HomeCredentials: Equatable, Sendable {
    let address: HomeAddress
    let token: String
}

struct HomeCredentialStore: Sendable {
    /// One home, so one Keychain item under a name that never changes.
    private static let account = UUID(uuidString: "6F0C1E53-5C2B-4B0E-9D0D-6B1E2C6B7A10")!

    private let keychain: KeychainSecretStore

    init(keychain: KeychainSecretStore = .homeAssistant) {
        self.keychain = keychain
    }

    /// A read that fails reads as none, which the screen shows as not set up.
    func load() -> HomeCredentials? {
        guard let values = try? keychain.values(for: Self.account), let token = values["token"],
            let address = values["address"].flatMap(HomeAddress.init)
        else { return nil }
        return HomeCredentials(address: address, token: token)
    }

    func save(_ credentials: HomeCredentials) throws {
        try keychain.setValues(
            ["address": credentials.address.url.absoluteString, "token": credentials.token],
            for: Self.account)
    }

    func remove() throws { try keychain.removeSecret(for: Self.account) }
}
