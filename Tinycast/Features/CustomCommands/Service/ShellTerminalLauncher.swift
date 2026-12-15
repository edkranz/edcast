import AppKit

@MainActor
enum ShellTerminalLauncher {
    static func isInstalled(_ terminal: ShellTerminal) -> Bool {
        guard let bundleID = terminal.bundleID else { return true }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }

    static var available: [ShellTerminal] { ShellTerminal.allCases.filter(isInstalled) }

    /// Never for `.outputWindow`, which is this app's own and streams instead.
    static func open(_ terminal: ShellTerminal, running command: String) async throws {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if let source = terminal.appleScript(running: command, in: home) {
            try await SystemActionRunner.runAppleScript(source)
            return
        }
        guard let bundleID = terminal.bundleID,
            let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        else { return }
        let script = FileManager.default.temporaryDirectory
            .appending(path: "tinycast-terminal-\(UUID().uuidString).command")
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let body = ShellTerminal.script(running: command, in: home, shell: shell)
        guard
            FileManager.default.createFile(
                atPath: script.path, contents: Data(body.utf8), attributes: [.posixPermissions: 0o700])
        else { throw SystemActionFailure(String(localized: "The script could not be written.")) }
        _ = try await NSWorkspace.shared.open(
            [script], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
