import AppKit

/// Owns the Home Assistant screens and what the launcher shows of the homes.
@MainActor
@Observable
final class HomeCoordinator {
    /// One home as a list needs it.
    struct Home: Identifiable {
        let id: UUID
        let name: String
        let phase: HomeStore.Phase
        let rooms: [HomeRoom]
    }

    let manager: HomeServerManager
    private(set) var roomID: HomeItemID?

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let palette: PaletteState
    @ObservationIgnored private let paletteCoordinator: PaletteCoordinator
    @ObservationIgnored private unowned let core: AppCore

    init(
        manager: HomeServerManager, settings: AppSettings, palette: PaletteState,
        paletteCoordinator: PaletteCoordinator, core: AppCore
    ) {
        self.manager = manager
        self.settings = settings
        self.palette = palette
        self.paletteCoordinator = paletteCoordinator
        self.core = core
    }

    func start() {
        manager.outlines.onChange = { [weak self] in
            self?.manager.reload()
            self?.applyPresence()
        }
        applyPresence()
        Task { await manager.learnMissingOutlines() }
    }

    // MARK: - Homes

    var homes: [Home] {
        manager.servers.map { server in
            let store = manager.store(server.id)
            return Home(
                id: server.id, name: manager.title(server.id), phase: store?.phase ?? .notSetUp,
                rooms: store?.directory.rooms ?? [])
        }
    }

    /// Of all homes together: one that answers is enough.
    var phase: HomeStore.Phase {
        let phases = homes.map(\.phase)
        if phases.contains(.ready) { return .ready }
        if phases.contains(.connecting) { return .connecting }
        return phases.first ?? .notSetUp
    }

    var room: HomeRoom? {
        roomID.flatMap { manager.store($0.server)?.directory.room(id: $0.id) }
    }

    var roomPhase: HomeStore.Phase {
        roomID.flatMap { manager.store($0.server)?.phase } ?? .notSetUp
    }

    // MARK: - Screens

    func show() { paletteCoordinator.togglePalette(mode: .home) }

    func open(_ room: HomeItemID) {
        roomID = room
        manager.open()
        palette.push(mode: .homeRoom)
    }

    func screenDidOpen() { manager.open() }
    func screenDidClose() { manager.close() }

    /// Hiding closes the screen, and the first layout of a summon lands before the palette is visible.
    func screenDidChange(to mode: PaletteMode) {
        guard paletteCoordinator.isVisible else { return }
        switch mode {
        case .home, .homeRoom: manager.open()
        // A launcher row may have connected already; hiding the palette lets go.
        case .launcher: break
        default: manager.close()
        }
    }

    func setUp() {
        paletteCoordinator.hidePalette(restoreFocus: false)
        core.settingsCoordinator.showSettings(tab: .homeAssistant)
    }

    func openInBrowser(_ server: UUID) -> Bool {
        guard let home = manager.servers.first(where: { $0.id == server }) else { return false }
        paletteCoordinator.hidePalette(restoreFocus: false)
        NSWorkspace.shared.open(home.credentials.address.url)
        return true
    }

    // MARK: - Commands

    func run(_ command: HomeCommand, on entity: HomeEntity, server: UUID) {
        Task {
            guard await confirms(command, on: entity) else { return }
            await send(command, to: [entity], server: server)
        }
    }

    private func confirms(_ command: HomeCommand, on entity: HomeEntity) async -> Bool {
        guard entity.needsConfirmation(command) else { return true }
        return await core.confirm(
            title: HomeWording.question(command, entity), message: nil,
            symbol: HomeWording.symbol(entity), confirmTitle: HomeWording.title(command, entity))
    }

    /// Only the lights the command would change, so a dimmed room is not driven to full.
    func switchLights(in room: HomeRoom, server: UUID, on: Bool) {
        let lights = room.lights.filter { $0.isActive != on }
        guard !lights.isEmpty else { return }
        Task { await send(on ? .turnOn : .turnOff, to: lights, server: server) }
    }

    /// ← and →; false when the row has no number to turn.
    func step(_ entity: HomeEntity, server: UUID, by direction: Int) -> Bool {
        guard let level = HomeLevel(entity) else { return false }
        run(.level(level.stepped(direction)), on: entity, server: server)
        return true
    }

    @discardableResult
    private func send(_ command: HomeCommand, to entities: [HomeEntity], server: UUID) async -> Bool {
        do {
            try await manager.connected(to: server).perform(command, on: entities)
            return true
        } catch {
            core.showMessage(HomeWording.failure(error as? HomeError ?? .lost), tone: .danger)
            return false
        }
    }

    // MARK: - Launcher

    /// Rooms by default, and the devices the user chose, whether or not a home is connected.
    func applyPresence() {
        core.appIndex.setHomeItems(
            HomeLauncherItems.entries(
                outlines: manager.outlines.outlines, title: launcherTitle,
                showsRooms: settings.homeRoomsShowInLauncher, chosen: settings.homeLauncherDevices))
    }

    private func launcherTitle(_ server: UUID) -> String {
        let title = manager.title(server)
        return title.isEmpty ? CommandID.homeAssistant.name : title
    }

    func isInLauncher(_ device: HomeItemID) -> Bool {
        settings.homeLauncherDevices.contains(device.rawValue)
    }

    func setInLauncher(_ shown: Bool, _ device: HomeItemID) {
        settings.setHomeDevice(device, inLauncher: shown)
    }

    /// Called as a launcher row appears, so its state is there by the time it is read.
    func launcherRowDidAppear() {
        if paletteCoordinator.isVisible, !manager.isOpen { manager.open() }
    }

    func liveEntity(_ device: HomeItemID) -> HomeEntity? {
        guard let store = manager.store(device.server), store.phase == .ready else { return nil }
        return store.directory.entity(id: device.id)
    }

    /// The live entity's verb, or a neutral one until the home has said what state it is in.
    func launcherActionTitle(_ device: HomeItemID) -> String {
        if roomOpened(by: device) != nil { return String(localized: "Open Room") }
        guard let entity = liveEntity(device), let command = entity.primaryCommand else {
            return AppEntry.Kind.homeDevice.descriptor.openVerb.resolved()
        }
        return HomeWording.title(command, entity)
    }

    /// Leaves as it runs, like any launcher action; nil does what ↵ would do in the room.
    func runFromLauncher(_ device: HomeItemID, command: HomeCommand? = nil) {
        if command == nil, let room = roomOpened(by: device) { return open(room) }
        paletteCoordinator.hidePalette()
        Task {
            guard let entity = await connectedEntity(device) else { return }
            guard let command = command ?? entity.primaryCommand else {
                return core.showMessage(HomeWording.report(entity), tone: .danger)
            }
            guard await confirms(command, on: entity),
                await send(command, to: [entity], server: device.server)
            else { return }
            let now = liveEntity(device) ?? entity
            core.showMessage(now == entity ? entity.name : HomeWording.report(now))
        }
    }

    /// A sensor or a list of choices has nothing for ↵ to switch, so it leads to its room.
    private func roomOpened(by device: HomeItemID) -> HomeItemID? {
        guard let known = manager.outlines.outlines[device.server]?.device(id: device.id),
            known.device.entity.kind.opensRoom
        else { return nil }
        return HomeItemID(server: device.server, id: known.room.id)
    }

    private func connectedEntity(_ device: HomeItemID) async -> HomeEntity? {
        do {
            let store = try await manager.connected(to: device.server)
            if let entity = store.directory.entity(id: device.id) { return entity }
            core.showMessage(String(localized: "Home Assistant no longer has that device"), tone: .danger)
        } catch {
            core.showMessage(HomeWording.failure(error as? HomeError ?? .lost), tone: .danger)
        }
        return nil
    }
}
