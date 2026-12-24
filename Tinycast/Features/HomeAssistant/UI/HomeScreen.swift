import SwiftUI

/// Rooms, or one room's devices. A search from the rooms finds devices in all of them.
struct HomeScreen: PaletteScreen {
    enum Row: Identifiable, Equatable {
        case room(HomeRoom)
        case entity(HomeEntity, room: HomeRoom?)

        var id: String {
            switch self {
            case .room(let room): "room-\(room.id)"
            case .entity(let entity, _): entity.id
            }
        }
    }

    private static let whites = [2700, 4000, 6000]
    private static let colors = ["red", "orange", "yellow", "green", "blue", "purple", "pink"]

    let coordinator: HomeCoordinator
    let vm: PaletteState
    let openActions: () -> Void
    let rows: [Row]
    private let phase: HomeStore.Phase

    init(coordinator: HomeCoordinator, vm: PaletteState, openActions: @escaping () -> Void) {
        self.coordinator = coordinator
        self.vm = vm
        self.openActions = openActions
        phase = coordinator.store.phase
        let rooms = coordinator.store.directory.rooms
        let query = vm.query.trimmingCharacters(in: .whitespaces)
        if vm.mode == .homeRoom {
            let room = coordinator.room
            let entities =
                query.isEmpty
                ? room?.entities ?? []
                : HomeDirectory.matches(query, in: room.map { [$0] } ?? []).map(\.entity)
            rows = entities.map { .entity($0, room: nil) }
        } else if query.isEmpty {
            rows = rooms.map(Row.room)
        } else {
            rows =
                rooms.filter { HomeWording.name($0).localizedStandardContains(query) }.map(Row.room)
                + HomeDirectory.matches(query, in: rooms).map { .entity($0.entity, room: $0.room) }
        }
    }

    private func row(at selection: Int) -> Row? {
        rows.indices.contains(selection) ? rows[selection] : nil
    }

    private func entity(at selection: Int) -> HomeEntity? {
        guard case .entity(let entity, _) = row(at: selection) else { return nil }
        return entity
    }

    private var current: Row? { row(at: min(max(vm.selection, 0), max(rows.count - 1, 0))) }

    /// With nothing to list, ↵ mends the connection instead.
    var actsWithoutRows: Bool {
        guard rows.isEmpty else { return false }
        switch phase {
        case .notSetUp, .failed: return true
        case .connecting, .ready: return false
        }
    }

    private var needsSetUp: Bool {
        phase == .notSetUp || phase == .failed(.refusedToken) || phase == .failed(.needsHTTPS)
    }

    var primaryActionTitle: String {
        switch current {
        case .room: String(localized: "Open Room")
        case .entity(let entity, _):
            entity.primaryCommand.map { HomeWording.title($0, entity) } ?? String(localized: "Turn On")
        case nil where needsSetUp: String(localized: "Set Up Home Assistant")
        case nil: String(localized: "Try Again")
        }
    }

    func hasPrimaryAction(at selection: Int) -> Bool {
        guard let entity = entity(at: selection) else { return true }
        return entity.primaryCommand != nil
    }

    func hasActions(at selection: Int) -> Bool { !rows.isEmpty }

    func activate(at selection: Int) {
        switch row(at: selection) {
        case .room(let room): coordinator.open(room)
        case .entity(let entity, _):
            if let command = entity.primaryCommand { coordinator.run(command, on: entity) }
        case nil:
            guard actsWithoutRows else { return }
            if needsSetUp { coordinator.setUp() } else { coordinator.store.open() }
        }
    }

    func secondary(at selection: Int) -> Bool { false }

    /// Left and right belong to the row only while there is no text for the caret to move through.
    func move(_ delta: Int, axis: PaletteAxis, from selection: Int) -> Int? {
        guard axis == .horizontal, vm.query.isEmpty, let entity = entity(at: selection),
            coordinator.step(entity, by: delta)
        else { return nil }
        return selection
    }

    func perform(_ shortcut: PaletteShortcut, at selection: Int) -> Bool {
        guard shortcut == .openInApp, coordinator.store.address != nil else { return false }
        coordinator.openInBrowser()
        return true
    }

    // MARK: - Actions

    func actions(at selection: Int) -> PopoverMenuContent? {
        switch row(at: selection) {
        case .room(let room): roomActions(room)
        case .entity(let entity, _): entityActions(entity)
        case nil: nil
        }
    }

    private var openInBrowser: PopoverMenuItem {
        PopoverMenuItem(
            title: String(localized: "Open Home Assistant"), systemImage: "safari", startsSection: true,
            shortcut: "⌘O"
        ) { coordinator.openInBrowser() }
    }

    private func roomActions(_ room: HomeRoom) -> PopoverMenuContent {
        var items = [
            PopoverMenuItem(
                title: String(localized: "Open Room"), systemImage: "arrow.right", shortcut: "↵"
            ) { coordinator.open(room) }
        ]
        let lights = room.lights
        if lights.contains(where: \.isActive) {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Turn Off All Lights"), systemImage: "lightbulb.slash"
                ) { coordinator.switchLights(in: room, on: false) })
        }
        if lights.contains(where: { !$0.isActive }) {
            items.append(
                PopoverMenuItem(title: String(localized: "Turn On All Lights"), systemImage: "lightbulb") {
                    coordinator.switchLights(in: room, on: true)
                })
        }
        return PopoverMenuContent(header: HomeWording.name(room), items: items + [openInBrowser])
    }

    private func entityActions(_ entity: HomeEntity) -> PopoverMenuContent {
        func item(
            _ command: HomeCommand, title: String? = nil, startsSection: Bool = false,
            shortcut: String? = nil
        ) -> PopoverMenuItem {
            PopoverMenuItem(
                title: title ?? HomeWording.title(command, entity),
                systemImage: HomeWording.symbol(command), startsSection: startsSection, shortcut: shortcut
            ) { coordinator.run(command, on: entity) }
        }
        var items = entity.commands.enumerated().map { index, command in
            item(command, shortcut: index == 0 ? "↵" : nil)
        }
        if let level = HomeLevel(entity) {
            let up = item(
                .level(level.stepped(1)), title: raise(level.kind), startsSection: true, shortcut: "→")
            let down = item(.level(level.stepped(-1)), title: lower(level.kind), shortcut: "←")
            items += [up, down]
            if level.isPercentage {
                items += [100, 75, 50, 25].filter(level.range.contains).map { item(.level($0)) }
            }
        }
        for (index, option) in entity.options.enumerated() where option != entity.state {
            items.append(item(.option(option), startsSection: index == 0))
        }
        if entity.isAvailable, entity.takesWhites || entity.takesColors {
            items += Self.whites.enumerated().map { item(.white(kelvin: $1), startsSection: $0 == 0) }
        }
        if entity.isAvailable, entity.takesColors {
            items += Self.colors.enumerated().map { item(.color($1), startsSection: $0 == 0) }
        }
        return PopoverMenuContent(header: entity.name, items: items + [openInBrowser])
    }

    private func raise(_ kind: HomeLevel.Kind) -> String {
        switch kind {
        case .brightness: String(localized: "Brighter")
        case .position: String(localized: "Open Further")
        case .speed: String(localized: "Faster")
        case .volume: String(localized: "Louder")
        case .temperature: String(localized: "Warmer")
        case .humidity, .number: String(localized: "Increase")
        }
    }

    private func lower(_ kind: HomeLevel.Kind) -> String {
        switch kind {
        case .brightness: String(localized: "Dimmer")
        case .position: String(localized: "Close Further")
        case .speed: String(localized: "Slower")
        case .volume: String(localized: "Quieter")
        case .temperature: String(localized: "Cooler")
        case .humidity, .number: String(localized: "Decrease")
        }
    }

    // MARK: - Body

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        guard !rows.isEmpty else { return AnyView(empty) }
        return AnyView(
            HomeList(
                rows: rows, title: title, selectedID: row(at: selection)?.id, scroll: scroll,
                onActivate: { index in
                    vm.selection = index
                    if hasPrimaryAction(at: index) { activate(at: index) }
                },
                onActions: { index in
                    vm.selection = index
                    openActions()
                }))
    }

    private var title: String {
        guard case .failed(let error) = phase else {
            if vm.mode == .homeRoom { return coordinator.room.map(HomeWording.name) ?? "" }
            return vm.query.isEmpty ? String(localized: "Rooms") : String(localized: "Results")
        }
        return HomeWording.failure(error)
    }

    private var empty: EmptyResults {
        switch phase {
        case .notSetUp:
            EmptyResults(
                text: String(localized: "Home Assistant isn’t set up yet"),
                detail: String(localized: "Press ↵ to add its address and an access token in Settings."),
                systemImage: "house")
        case .connecting:
            EmptyResults(text: String(localized: "Connecting to Home Assistant…"), systemImage: "house")
        case .failed(let error):
            EmptyResults(
                text: HomeWording.failure(error), detail: HomeWording.advice(error),
                systemImage: "wifi.exclamationmark")
        case .ready:
            EmptyResults(
                text: vm.query.isEmpty
                    ? String(localized: "No rooms or devices yet") : String(localized: "No matching devices"))
        }
    }
}
