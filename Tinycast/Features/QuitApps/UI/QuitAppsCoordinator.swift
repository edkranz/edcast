import AppKit

/// Owns the Quit Multiple Applications screen: a live list of running apps, and what is ticked.
@MainActor
@Observable
final class QuitAppsCoordinator {
    private(set) var selection = QuitSelection()

    @ObservationIgnored private let paletteCoordinator: PaletteCoordinator
    @ObservationIgnored private var observation: NSKeyValueObservation?

    init(paletteCoordinator: PaletteCoordinator) {
        self.paletteCoordinator = paletteCoordinator
    }

    func show() {
        paletteCoordinator.togglePalette(mode: .quitApps)
    }

    /// Every summon starts unticked, so nothing chosen earlier is quit by surprise.
    func open() {
        selection = QuitSelection()
        observation = NSWorkspace.shared.observe(
            \.runningApplications, options: .initial
        ) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func screenDidChange(to mode: PaletteMode) {
        if mode != .quitApps { observation = nil }
    }

    func toggle(_ app: QuittableApp) {
        selection.toggle(app)
    }

    /// The screen stays up for the next one; the row leaves when the app does.
    func quit(_ app: QuittableApp, force: Bool) {
        terminate(AppLauncher.quitAllTargets().filter { $0.processIdentifier == app.pid }, force: force)
    }

    /// Hidden first, so an app's save sheet opens over the desktop and not behind the palette.
    func quitTicked(force: Bool) {
        let targets = AppLauncher.quitAllTargets().filter {
            selection.ticked.contains($0.processIdentifier)
        }
        guard !targets.isEmpty else { return }
        let quitsPreviousApp = targets.contains { $0 == paletteCoordinator.targetApp }
        paletteCoordinator.hidePalette(restoreFocus: !quitsPreviousApp)
        terminate(targets, force: force)
    }

    private func terminate(_ apps: [NSRunningApplication], force: Bool) {
        for app in apps {
            if force { app.forceTerminate() } else { app.terminate() }
        }
    }

    private func refresh() {
        selection.list(
            AppLauncher.quitAllTargets().map { app in
                QuittableApp(
                    pid: app.processIdentifier,
                    name: app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent
                        ?? "\(app.processIdentifier)",
                    url: app.bundleURL)
            })
    }
}
