import Foundation

/// Actions for one fallback row. It answers the query rather than naming a thing, so nothing
/// here pins, ranks or reveals it — the two entries are running it and changing the list.
@MainActor
enum FallbackActionsMenu {
    static func content(
        fallback: Fallback, entry: AppEntry, query: String, core: AppCore
    ) -> PopoverMenuContent {
        PopoverMenuContent(
            header: entry.name,
            items: [
                PopoverMenuItem(
                    title: fallback.openVerb, systemImage: "list.bullet.rectangle", shortcut: "↵"
                ) { core.fallbackCoordinator.run(fallback, query: query) }
            ] + terminals(for: fallback, query: query, core: core) + [
                PopoverMenuItem(
                    title: String(localized: "Configure Fallbacks…"), systemImage: "slider.horizontal.3",
                    startsSection: true
                ) {
                    core.fallbackCoordinator.showSettings()
                }
            ])
    }

    /// The other places this one command could run, without changing the setting.
    private static func terminals(
        for fallback: Fallback, query: String, core: AppCore
    ) -> [PopoverMenuItem] {
        guard fallback == .builtin(.runShellCommand) else { return [] }
        let chosen = core.customCommandCoordinator.shellTerminal
        let command = Fallback.shellCommand(in: query) ?? query
        return ShellTerminalLauncher.available.filter { $0 != chosen }.map { terminal in
            PopoverMenuItem(
                title: String(localized: "Run in \(terminal.title)"), systemImage: "terminal"
            ) { core.customCommandCoordinator.openShell(running: command, in: terminal) }
        }
    }
}
