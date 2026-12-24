import AppKit

/// Owns the Home Assistant screens: which room is open, and what a key press asks of the home.
@MainActor
@Observable
final class HomeCoordinator {
    let store: HomeStore
    private(set) var roomID: HomeRoom.ID?

    @ObservationIgnored private let palette: PaletteState
    @ObservationIgnored private let paletteCoordinator: PaletteCoordinator
    @ObservationIgnored private unowned let core: AppCore

    init(
        store: HomeStore, palette: PaletteState, paletteCoordinator: PaletteCoordinator, core: AppCore
    ) {
        self.store = store
        self.palette = palette
        self.paletteCoordinator = paletteCoordinator
        self.core = core
    }

    var room: HomeRoom? { roomID.flatMap(store.directory.room(id:)) }

    func show() { paletteCoordinator.togglePalette(mode: .home) }

    func open(_ room: HomeRoom) {
        roomID = room.id
        palette.push(mode: .homeRoom)
    }

    func screenDidOpen() { store.open() }
    func screenDidClose() { store.close() }

    /// A mode change lands a render late, by which time the palette may have gone.
    func screenDidChange(to mode: PaletteMode) {
        let isShown = (mode == .home || mode == .homeRoom) && paletteCoordinator.isVisible
        if isShown { store.open() } else { store.close() }
    }

    func setUp() {
        paletteCoordinator.hidePalette(restoreFocus: false)
        core.settingsCoordinator.showSettings(tab: .homeAssistant)
    }

    func openInBrowser() {
        guard let url = store.address?.url else { return }
        paletteCoordinator.hidePalette(restoreFocus: false)
        NSWorkspace.shared.open(url)
    }

    func run(_ command: HomeCommand, on entity: HomeEntity) {
        guard entity.needsConfirmation(command) else { return send(command, to: [entity]) }
        Task {
            let confirmed = await core.confirm(
                title: HomeWording.question(command, entity), message: nil,
                symbol: HomeWording.symbol(entity), confirmTitle: HomeWording.title(command, entity))
            if confirmed { send(command, to: [entity]) }
        }
    }

    /// Only the lights the command would change, so a dimmed room is not driven to full.
    func switchLights(in room: HomeRoom, on: Bool) {
        send(on ? .turnOn : .turnOff, to: room.lights.filter { $0.isActive != on })
    }

    /// ← and →; false when the row has no number to turn.
    func step(_ entity: HomeEntity, by direction: Int) -> Bool {
        guard let level = HomeLevel(entity) else { return false }
        run(.level(level.stepped(direction)), on: entity)
        return true
    }

    private func send(_ command: HomeCommand, to entities: [HomeEntity]) {
        guard !entities.isEmpty else { return }
        Task {
            do {
                try await store.perform(command, on: entities)
            } catch {
                core.showMessage(HomeWording.failure(error as? HomeError ?? .lost))
            }
        }
    }
}
