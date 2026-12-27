import SwiftUI

struct HomeServerEditorTarget: Identifiable {
    /// Nil adds a new one.
    let server: HomeServer?
    let id = UUID()
}

/// One home's address and token, proved to work before they are kept.
struct HomeServerEditor: View {
    let target: HomeServerEditorTarget
    let onSave: (HomeServer, HomeDirectory) -> String?
    let onCancel: () -> Void

    @State private var name: String
    @State private var address: String
    @State private var token: String
    @State private var error: String?
    @State private var check: Task<Void, Never>?

    init(
        target: HomeServerEditorTarget, onSave: @escaping (HomeServer, HomeDirectory) -> String?,
        onCancel: @escaping () -> Void
    ) {
        self.target = target
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: target.server?.name ?? "")
        _address = State(initialValue: target.server?.credentials.address.url.absoluteString ?? "")
        _token = State(initialValue: target.server?.credentials.token ?? "")
    }

    private var typed: HomeCredentials? {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty, let address = HomeAddress(address) else { return nil }
        return HomeCredentials(address: address, token: token)
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsEditorHeader(
                title: target.server == nil ? "Add Home Assistant" : "Edit Home Assistant"
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding([.horizontal, .top], Theme.Spacing.dialogInset)
            .padding(.bottom, Theme.Spacing.xl)

            Form {
                Section {
                    SettingsEditorField("Name") {
                        TextField("Name", text: $name, prompt: Text("Optional"))
                            .settingsEditorTextField()
                    }
                    SettingsEditorField("Address") {
                        TextField(
                            "Address", text: $address, prompt: Text(verbatim: "homeassistant.local:8123")
                        )
                        .autocorrectionDisabled()
                        .settingsEditorTextField()
                    }
                    SettingsEditorField("Access Token") {
                        RevealableSecureField(title: String(localized: "Access Token"), text: $token)
                            .settingsEditorTextField()
                    }
                    if let error {
                        Text(error)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } footer: {
                    Text(
                        """
                        In Home Assistant, open your profile, choose Security, and create a long-lived access \
                        token. It is kept in this Mac’s Keychain and sent only to the address above.
                        """
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)

            Divider()
            HStack(spacing: Theme.Spacing.md) {
                if check != nil { ProgressView().controlSize(.small) }
                Button("Cancel", action: onCancel)
                    .buttonStyle(.modalAction(.cancel))
                    .keyboardShortcut(.cancelAction)
                Button("Connect", action: connect)
                    .disabled(typed == nil || check != nil)
                    .buttonStyle(.modalAction(.primary))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(Theme.Spacing.dialogInset)
        }
        .frame(width: 560, height: 400)
        .settingsEditorPanelSurface()
        .onDisappear { check?.cancel() }
    }

    /// Kept only once the home has accepted it, so the launcher never holds a token that fails.
    private func connect() {
        guard let typed else { return }
        guard !typed.address.isExposed else {
            error = HomeWording.advice(.needsHTTPS)
            return
        }
        error = nil
        let server = HomeServer(
            id: target.server?.id ?? UUID(), name: name.trimmingCharacters(in: .whitespaces),
            credentials: typed)
        check = Task {
            defer { check = nil }
            do {
                let directory = try await HomeConnection.check(typed)
                guard !Task.isCancelled else { return }
                error = onSave(server, directory)
            } catch {
                guard !Task.isCancelled else { return }
                let reason = error as? HomeError ?? .lost
                self.error = [HomeWording.failure(reason), HomeWording.advice(reason)]
                    .compactMap(\.self).joined(separator: ". ")
            }
        }
    }
}
