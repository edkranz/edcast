import Foundation

/// One Keychain item per home, holding its address, token and the name the user gave it.
struct HomeCredentialStore: Sendable {
    private let keychain: KeychainSecretStore

    init(keychain: KeychainSecretStore = .homeAssistant) {
        self.keychain = keychain
    }

    /// A read that fails reads as none, which the screen shows as not set up.
    func servers() -> [HomeServer] {
        let accounts = (try? keychain.accounts()) ?? []
        return accounts.compactMap(server).sorted { $0.id.uuidString < $1.id.uuidString }
    }

    private func server(id: UUID) -> HomeServer? {
        guard let values = try? keychain.values(for: id.uuidString), let token = values["token"],
            let address = values["address"].flatMap(HomeAddress.init)
        else { return nil }
        return HomeServer(
            id: id, name: values["name"] ?? "", credentials: HomeCredentials(address: address, token: token))
    }

    func save(_ server: HomeServer) throws {
        var values = [
            "address": server.credentials.address.url.absoluteString, "token": server.credentials.token
        ]
        if !server.name.isEmpty { values["name"] = server.name }
        try keychain.setValues(values, for: server.id.uuidString)
    }

    func remove(id: UUID) throws { try keychain.removeSecret(for: id.uuidString) }
}
