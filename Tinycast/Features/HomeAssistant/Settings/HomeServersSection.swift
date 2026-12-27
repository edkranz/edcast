import SwiftUI

/// Every home, and whether each still answers.
struct HomeServersSection: View {
    @Environment(HomeOutlineStore.self) private var outlines
    @Environment(AppSettings.self) private var settings
    @Environment(VisibilityStore.self) private var visibility

    private static let credentials = HomeCredentialStore()

    @State private var servers: [HomeServer] = []
    /// Nil while a home is being asked.
    @State private var answers: [UUID: Result<Void, HomeError>] = [:]
    @State private var editor: HomeServerEditorTarget?
    @State private var pendingRemoval: HomeServer?
    @State private var removalError: String?

    var body: some View {
        Section {
            if servers.isEmpty {
                Text("No homes yet.").foregroundStyle(.secondary)
            }
            ForEach(servers) { server in row(server) }
            Button {
                editor = HomeServerEditorTarget(server: nil)
            } label: {
                Label {
                    SettingsRowTitle(.homeAssistantHomes, "Add Home Assistant")
                } icon: {
                    Image(systemName: "plus").foregroundStyle(.primary)
                }
            }
            if let removalError {
                Label(removalError, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
        } header: {
            SettingsSectionHeader(.homeAssistantHomes)
        }
        .settingsEditorPanel(item: $editor) { target in
            HomeServerEditor(target: target, onSave: save, onCancel: { editor = nil })
        }
        .confirmationDialog(
            pendingRemoval.map { String(localized: "Remove \(title($0))?") } ?? "",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            presenting: pendingRemoval
        ) { server in
            Button("Remove", role: .destructive) { remove(server) }
        } message: { _ in
            Text("Its rooms and devices leave the launcher, and its access token is deleted from this Mac.")
        }
        .task {
            servers = Self.credentials.servers()
            await withTaskGroup { group in
                for server in servers { group.addTask { await ask(server) } }
            }
        }
    }

    private func title(_ server: HomeServer) -> String {
        server.title(outline: outlines.outlines[server.id])
    }

    private func row(_ server: HomeServer) -> some View {
        SettingsRow(title: title(server), subtitle: subtitle(server)) {
            SettingsSymbolTile(symbol: "house.fill", tint: SettingsTab.homeAssistant.tint)
        } trailing: {
            Button {
                editor = HomeServerEditorTarget(server: server)
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.plain)
            .help("Edit \(title(server))")
            .accessibilityLabel("Edit \(title(server))")
            Button {
                pendingRemoval = server
            } label: {
                Image(systemName: "trash").foregroundStyle(Theme.Colors.destructive)
            }
            .buttonStyle(.plain)
            .help("Remove \(title(server))")
            .accessibilityLabel("Remove \(title(server))")
        }
    }

    private func subtitle(_ server: HomeServer) -> String {
        let state =
            switch answers[server.id] {
            case nil: String(localized: "Connecting…")
            case .success: String(localized: "Connected")
            case .failure(let error): HomeWording.failure(error)
            }
        return "\(state) · \(server.credentials.address.url.absoluteString)"
    }

    /// Also how the list of devices below is brought up to date.
    private func ask(_ server: HomeServer) async {
        do {
            let directory = try await HomeConnection.check(server.credentials)
            guard !Task.isCancelled, servers.contains(server) else { return }
            outlines.set(directory.outline(named: server.name), for: server.id)
            answers[server.id] = .success(())
        } catch {
            guard !Task.isCancelled else { return }
            answers[server.id] = .failure(error as? HomeError ?? .lost)
        }
    }

    /// Returns what went wrong; nil has saved it and closed the editor.
    private func save(_ server: HomeServer, _ directory: HomeDirectory) -> String? {
        let server = replacingSameHome(server)
        do {
            try Self.credentials.save(server)
        } catch {
            return String(localized: "The Keychain couldn’t save the token.")
        }
        servers = Self.credentials.servers()
        answers[server.id] = .success(())
        outlines.set(directory.outline(named: server.name), for: server.id)
        editor = nil
        return nil
    }

    /// Adding a home that is already here renews its token rather than listing it twice.
    private func replacingSameHome(_ server: HomeServer) -> HomeServer {
        guard !servers.contains(where: { $0.id == server.id }),
            let known = servers.first(where: { $0.credentials.address == server.credentials.address })
        else { return server }
        return HomeServer(
            id: known.id, name: server.name.isEmpty ? known.name : server.name, credentials: server.credentials)
    }

    private func remove(_ server: HomeServer) {
        pendingRemoval = nil
        do {
            try Self.credentials.remove(id: server.id)
        } catch {
            removalError = String(localized: "The Keychain couldn’t remove the token.")
            return
        }
        removalError = nil
        servers.removeAll { $0.id == server.id }
        settings.homeLauncherDevices.removeAll { HomeItemID(rawValue: $0)?.server == server.id }
        let rooms = outlines.outlines[server.id]?.rooms ?? []
        visibility.removeItemKeys(Set(rooms.map { HomeItemID(server: server.id, id: $0.id).roomEntryID }))
        outlines.set(nil, for: server.id)
    }
}
