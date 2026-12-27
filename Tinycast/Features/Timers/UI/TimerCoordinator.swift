import AppKit
import SwiftUI

/// Starts, lists and rings timers, stopwatches and alarms.
@MainActor
final class TimerCoordinator {
    static let snooze: TimeInterval = 5 * 60

    let store: TimerStore

    private let settings: AppSettings
    private let paletteCoordinator: PaletteCoordinator
    private unowned let core: AppCore
    private let chime = TimerChime()
    private let alert: HUDPresenter
    private var isScreenUp = false

    init(
        store: TimerStore, settings: AppSettings, paletteCoordinator: PaletteCoordinator, core: AppCore
    ) {
        self.store = store
        self.settings = settings
        self.paletteCoordinator = paletteCoordinator
        self.core = core
        alert = HUDPresenter(
            anchor: .heightFraction(Theme.Size.timerAlertHeight), dwell: 0,
            screen: { [settings] in settings.openOnCursorScreen ? .underCursor : .primary })
    }

    func start() {
        store.onRing = { [weak self] item, onTime in
            guard let self else { return }
            if onTime { chime.play(for: item.kind) }
            showAlert()
        }
        store.start()
        observe()
    }

    // MARK: - Asking

    /// The launcher's card, read again at each keystroke; a phrase costs microseconds.
    func request(in query: String) -> TimerRequest? {
        TimerPhrase.request(in: query, now: Date(), calendar: .current)
    }

    func looseRequest(in query: String) -> TimerRequest? {
        TimerPhrase.looseRequest(in: query, now: Date(), calendar: .current)
    }

    func run(_ request: TimerRequest) {
        paletteCoordinator.hidePalette()
        add(request)
    }

    func startStopwatch() { run(.stopwatch(label: nil)) }

    /// The screen's own ↵, which leaves the list up to show what it added.
    func add(_ request: TimerRequest) {
        store.add(request)
        guard !isScreenUp else { return }
        core.showMessage(TimerWording.started(request, now: Date()))
    }

    // MARK: - Screen

    func show() { paletteCoordinator.togglePalette(mode: .timers) }

    func screenDidOpen() {
        isScreenUp = true
        applyTicking()
    }

    func screenDidClose() {
        isScreenUp = false
        applyTicking()
    }

    /// Hiding closes the screen, and the first layout of a summon lands before the palette is visible.
    func screenDidChange(to mode: PaletteMode) {
        guard paletteCoordinator.isVisible else { return }
        if mode == .timers { screenDidOpen() } else { screenDidClose() }
    }

    func copyReading(of item: TimerItem) {
        let seconds = item.reading(at: Date())
        let text = TimerText.clock(seconds, countsDown: item.kind != .stopwatch)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        core.showMessage(String(localized: "Copied \(text)"))
    }

    // MARK: - Ringing

    func silence(_ item: TimerItem) {
        store.silence(item.id)
        answered()
    }

    func snooze(_ item: TimerItem) {
        store.snooze(item.id, for: Self.snooze)
        answered()
    }

    func repeatTimer(_ item: TimerItem) {
        store.repeatTimer(item.id)
        answered()
    }

    private func answered() {
        chime.stop()
        if store.ringing.isEmpty { alert.dismiss() } else { showAlert() }
    }

    private func showAlert() {
        alert.show(
            TimerAlertView(items: store.ringing, coordinator: self)
                .environment(\.metrics, settings.interfaceMetrics),
            dwells: false, interactive: true)
    }

    // MARK: - Ticking

    private var wantsTicks: Bool {
        let moving = store.items.filter { !$0.isPaused }
        if isScreenUp, !moving.isEmpty { return true }
        return settings.timersShowInMenuBar && moving.contains { $0.kind != .alarm }
    }

    private func applyTicking() { store.setTicking(wantsTicks) }

    private func observe() {
        withObservationTracking {
            applyTicking()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }
}
