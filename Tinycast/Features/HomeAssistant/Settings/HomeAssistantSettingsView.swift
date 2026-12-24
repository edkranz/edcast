import SwiftUI

/// The address and token, proved to work before they are kept.
struct HomeAssistantSettingsView: View {
    private enum Status: Equatable {
        case none
        case checking
        case connected
        case failed(String)
    }

    private static let credentials = HomeCredentialStore()

    @State private var address = ""
    @State private var token = ""
    @State private var isSaved = false
    @State private var status = Status.none
    @State private var check: Task<Void, Never>?

    private var typed: HomeCredentials? {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty, let address = HomeAddress(address) else { return nil }
        return HomeCredentials(address: address, token: token)
    }

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    TextField(
                        "Address", text: $address, prompt: Text(verbatim: "homeassistant.local:8123")
                    )
                    .labelsHidden()
                    .autocorrectionDisabled()
                } label: {
                    SettingsRowTitle(.homeAssistantConnection, "Address")
                }
                LabeledContent {
                    RevealableSecureField(title: String(localized: "Access Token"), text: $token)
                        .labelsHidden()
                } label: {
                    SettingsRowTitle(.homeAssistantConnection, "Access Token")
                }
                HStack {
                    statusLabel
                    Spacer()
                    if isSaved {
                        Button("Disconnect", role: .destructive, action: disconnect)
                    }
                    Button("Connect", action: connect)
                        .disabled(typed == nil || status == .checking)
                }
            } header: {
                SettingsSectionHeader(.homeAssistantConnection)
            } footer: {
                Text(
                    """
                    In Home Assistant, open your profile, choose Security, and create a long-lived access \
                    token. It is kept in this Mac’s Keychain and sent only to the address above.
                    """)
            }

            FeatureCommandsSection(owner: .homeAssistant, anchor: .homeAssistantCommands)
        }
        .formStyle(.grouped)
        .settingsScrollTarget(.homeAssistant)
        .task { adoptSaved() }
        .onDisappear { check?.cancel() }
    }

    @ViewBuilder private var statusLabel: some View {
        switch status {
        case .none: EmptyView()
        case .checking: ProgressView().controlSize(.small)
        case .connected:
            Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed(let reason):
            Text(reason)
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func adoptSaved() {
        guard let saved = Self.credentials.load() else { return }
        address = saved.address.url.absoluteString
        token = saved.token
        isSaved = true
    }

    /// Kept only once the home has accepted it, so the launcher never holds a token that fails.
    private func connect() {
        guard let typed else { return }
        guard !typed.address.isExposed else {
            status = .failed(HomeWording.advice(.needsHTTPS) ?? "")
            return
        }
        status = .checking
        check?.cancel()
        check = Task {
            do {
                try await HomeConnection.check(typed)
                guard !Task.isCancelled else { return }
                try Self.credentials.save(typed)
                address = typed.address.url.absoluteString
                isSaved = true
                status = .connected
            } catch let error as HomeError {
                guard !Task.isCancelled else { return }
                status = .failed(
                    [HomeWording.failure(error), HomeWording.advice(error)].compactMap(\.self)
                        .joined(separator: ". "))
            } catch {
                status = .failed(String(localized: "The Keychain couldn’t save the token."))
            }
        }
    }

    private func disconnect() {
        check?.cancel()
        do {
            try Self.credentials.remove()
            address = ""
            token = ""
            isSaved = false
            status = .none
        } catch {
            status = .failed(String(localized: "The Keychain couldn’t remove the token."))
        }
    }
}
