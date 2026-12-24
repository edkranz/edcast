import SwiftUI

/// Every running app with a tick box: ↵ ticks, ⌘↵ quits what is ticked.
struct QuitAppsScreen: PaletteScreen {
    let coordinator: QuitAppsCoordinator
    let vm: PaletteState
    let openActions: () -> Void

    var rows: [QuittableApp] { coordinator.selection.matching(vm.query) }

    private func app(at selection: Int) -> QuittableApp? {
        let rows = rows
        return rows.indices.contains(selection) ? rows[selection] : nil
    }

    private var hasTicks: Bool { !coordinator.selection.ticked.isEmpty }

    private var summary: String {
        hasTicks
            ? String(localized: "\(coordinator.selection.ticked.count) selected")
            : String(localized: "Running Applications")
    }

    var primaryActionTitle: String { tickTitle(for: app(at: vm.selection)) }

    private func tickTitle(for app: QuittableApp?) -> String {
        guard let app, coordinator.selection.isTicked(app) else { return String(localized: "Select") }
        return String(localized: "Unselect")
    }

    func activate(at selection: Int) {
        guard let app = app(at: selection) else { return }
        coordinator.toggle(app)
    }

    func secondary(at selection: Int) -> Bool {
        guard hasTicks else { return false }
        coordinator.quitTicked(force: false)
        return true
    }

    func tertiary(at selection: Int) -> Bool {
        guard hasTicks else { return false }
        coordinator.quitTicked(force: true)
        return true
    }

    func perform(_ shortcut: PaletteShortcut, at selection: Int) -> Bool {
        guard shortcut == .quit || shortcut == .forceQuit, let app = app(at: selection) else {
            return false
        }
        coordinator.quit(app, force: shortcut == .forceQuit)
        return true
    }

    /// ⇥ would otherwise leave for the launcher and drop every tick.
    func tab(at selection: Int, backwards: Bool) -> Bool { true }

    func actions(at selection: Int) -> PopoverMenuContent? {
        guard let app = app(at: selection) else { return nil }
        let ticked = coordinator.selection.isTicked(app)
        var items: [PopoverMenuItem] = []
        if hasTicks {
            items = [
                PopoverMenuItem(
                    title: String(localized: "Quit Selected"), systemImage: "xmark.circle", shortcut: "⌘↵"
                ) { coordinator.quitTicked(force: false) },
                PopoverMenuItem(
                    title: String(localized: "Force Quit Selected"), systemImage: "xmark.octagon",
                    shortcut: "⌃⌘↵", isDestructive: true
                ) { coordinator.quitTicked(force: true) }
            ]
        }
        items += [
            PopoverMenuItem(
                title: String(localized: "Quit Application"), systemImage: "xmark.circle",
                sectionTitle: hasTicks ? app.name : nil, startsSection: hasTicks, shortcut: "⌃⇧Q"
            ) { coordinator.quit(app, force: false) },
            PopoverMenuItem(
                title: String(localized: "Force Quit Application"), systemImage: "xmark.octagon",
                shortcut: "⌃⌥⇧Q", isDestructive: true
            ) { coordinator.quit(app, force: true) },
            PopoverMenuItem(
                title: tickTitle(for: app), systemImage: ticked ? "circle" : "checkmark.circle",
                startsSection: true, shortcut: "↵"
            ) { coordinator.toggle(app) }
        ]
        return PopoverMenuContent(header: hasTicks ? summary : app.name, items: items)
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        let rows = rows
        guard !rows.isEmpty else {
            return AnyView(
                EmptyResults(
                    text: coordinator.selection.apps.isEmpty
                        ? String(localized: "No other applications are open")
                        : String(localized: "No matching applications")))
        }
        return AnyView(
            QuitAppsList(
                apps: rows, ticked: coordinator.selection.ticked,
                selectedID: rows.indices.contains(selection) ? rows[selection].id : nil,
                summary: summary, scroll: scroll,
                onToggle: { app in
                    highlight(app)
                    coordinator.toggle(app)
                },
                onActions: { app in
                    highlight(app)
                    openActions()
                }))
    }

    private func highlight(_ app: QuittableApp) {
        if let index = rows.firstIndex(of: app) { vm.selection = index }
    }
}
