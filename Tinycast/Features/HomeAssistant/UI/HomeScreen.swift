import SwiftUI

/// Every home's rooms, or one room's devices. A search from the rooms finds devices in all of them.
struct HomeScreen: PaletteScreen {
    enum Row: Identifiable, Equatable {
        /// `home` is named where the list itself does not say it.
        case room(HomeRoom, HomeItemID, home: String?)
        /// `place` is where it was found, for a list that spans rooms.
        case entity(HomeEntity, HomeItemID, place: String?)
        /// A home among several that has nothing to list yet, or no longer answers.
        case home(UUID, name: String, phase: HomeStore.Phase)

        var id: String {
            switch self {
            case .room(_, let id, _): id.roomEntryID
            case .entity(_, let id, _): id.deviceEntryID
            case .home(let id, _, _): id.uuidString
            }
        }

        var server: UUID {
            switch self {
            case .room(_, let id, _), .entity(_, let id, _): id.server
            case .home(let id, _, _): id
            }
        }
    }

    struct Group: Identifiable {
        let id: String
        let title: String
        let rows: [Row]
    }

    let coordinator: HomeCoordinator
    let vm: PaletteState
    let openActions: () -> Void
    let rows: [Row]
    private let groups: [Group]
    private let phase: HomeStore.Phase

    init(coordinator: HomeCoordinator, vm: PaletteState, openActions: @escaping () -> Void) {
        self.coordinator = coordinator
        self.vm = vm
        self.openActions = openActions
        let query = vm.query.trimmingCharacters(in: .whitespaces)
        if vm.mode == .homeRoom {
            phase = coordinator.roomPhase
            groups = Self.roomGroups(coordinator, query: query, phase: phase)
        } else {
            phase = coordinator.phase
            groups =
                query.isEmpty
                ? Self.homeGroups(coordinator) : Self.resultGroups(coordinator, query: query, phase: phase)
        }
        rows = groups.flatMap(\.rows)
    }

    // MARK: - Rows

    private static func roomGroups(
        _ coordinator: HomeCoordinator, query: String, phase: HomeStore.Phase
    ) -> [Group] {
        guard let id = coordinator.roomID, let room = coordinator.room else { return [] }
        let entities =
            query.isEmpty ? room.entities : HomeDirectory.matches(query, in: [room]).map(\.entity)
        let rows = entities.map {
            Row.entity($0, HomeItemID(server: id.server, id: $0.id), place: nil)
        }
        let home = coordinator.homes.count > 1 ? coordinator.manager.title(id.server) : nil
        return group(title: title(phase) ?? HomeWording.place(room: room, home: home), rows: rows)
    }

    private static func homeGroups(_ coordinator: HomeCoordinator) -> [Group] {
        let homes = coordinator.homes
        guard homes.count > 1 else {
            guard let home = homes.first else { return [] }
            return group(title: title(home.phase) ?? String(localized: "Rooms"), rows: roomRows(home))
        }
        return homes.map { home in
            let state = home.phase == .ready ? [] : [Row.home(home.id, name: home.name, phase: home.phase)]
            return Group(id: home.id.uuidString, title: home.name, rows: state + roomRows(home))
        }
    }

    private static func roomRows(_ home: HomeCoordinator.Home) -> [Row] {
        home.rooms.map { .room($0, HomeItemID(server: home.id, id: $0.id), home: nil) }
    }

    private static func resultGroups(
        _ coordinator: HomeCoordinator, query: String, phase: HomeStore.Phase
    ) -> [Group] {
        let homes = coordinator.homes
        let rooms = homes.flatMap { home in
            home.rooms.filter { HomeWording.name($0).localizedStandardContains(query) }
                .map {
                    let name = homes.count > 1 ? home.name : nil
                    return Row.room($0, HomeItemID(server: home.id, id: $0.id), home: name)
                }
        }
        let devices = homes.flatMap { home in
            HomeDirectory.matches(query, in: home.rooms).map { match in
                Row.entity(
                    match.entity, HomeItemID(server: home.id, id: match.entity.id),
                    place: HomeWording.place(room: match.room, home: homes.count > 1 ? home.name : nil))
            }
        }
        return group(title: title(phase) ?? String(localized: "Results"), rows: rooms + devices)
    }

    private static func group(title: String, rows: [Row]) -> [Group] {
        rows.isEmpty ? [] : [Group(id: "list", title: title, rows: rows)]
    }

    /// A home that stopped answering says so above what it last reported.
    private static func title(_ phase: HomeStore.Phase) -> String? {
        guard case .failed(let error) = phase else { return nil }
        return HomeWording.failure(error)
    }

    private func row(at selection: Int) -> Row? {
        rows.indices.contains(selection) ? rows[selection] : nil
    }

    private var current: Row? { row(at: min(max(vm.selection, 0), max(rows.count - 1, 0))) }

    // MARK: - Actions

    /// With nothing to list, ↵ mends the connection instead.
    var actsWithoutRows: Bool {
        guard rows.isEmpty else { return false }
        switch phase {
        case .notSetUp, .failed: return true
        case .connecting, .ready: return false
        }
    }

    private static func needsSetUp(_ phase: HomeStore.Phase) -> Bool {
        phase == .notSetUp || phase == .failed(.refusedToken) || phase == .failed(.needsHTTPS)
    }

    private static func mendTitle(_ phase: HomeStore.Phase) -> String {
        needsSetUp(phase) ? String(localized: "Set Up Home Assistant") : String(localized: "Try Again")
    }

    var primaryActionTitle: String {
        switch current {
        case .room: String(localized: "Open Room")
        case .entity(let entity, _, _):
            entity.primaryCommand.map { HomeWording.title($0, entity) } ?? String(localized: "Turn On")
        case .home(_, _, let phase): Self.mendTitle(phase)
        case nil: Self.mendTitle(phase)
        }
    }

    func hasPrimaryAction(at selection: Int) -> Bool {
        switch row(at: selection) {
        case .entity(let entity, _, _): entity.primaryCommand != nil
        case .home(_, _, let phase): phase != .connecting
        case .room, nil: true
        }
    }

    func hasActions(at selection: Int) -> Bool { !rows.isEmpty }

    func activate(at selection: Int) {
        switch row(at: selection) {
        case .room(_, let id, _): coordinator.open(id)
        case .entity(let entity, let id, _):
            if let command = entity.primaryCommand { coordinator.run(command, on: entity, server: id.server) }
        case .home(_, _, let phase): mend(phase)
        case nil: if actsWithoutRows { mend(phase) }
        }
    }

    private func mend(_ phase: HomeStore.Phase) {
        guard phase != .connecting else { return }
        if Self.needsSetUp(phase) { coordinator.setUp() } else { coordinator.manager.open() }
    }

    func secondary(at selection: Int) -> Bool { false }

    /// Left and right belong to the row only while there is no text for the caret to move through.
    func move(_ delta: Int, axis: PaletteAxis, from selection: Int) -> Int? {
        guard axis == .horizontal, vm.query.isEmpty,
            case .entity(let entity, let id, _) = row(at: selection),
            coordinator.step(entity, server: id.server, by: delta)
        else { return nil }
        return selection
    }

    func perform(_ shortcut: PaletteShortcut, at selection: Int) -> Bool {
        guard shortcut == .openInApp, let server = row(at: selection)?.server else { return false }
        return coordinator.openInBrowser(server)
    }

    func actions(at selection: Int) -> PopoverMenuContent? {
        guard let row = row(at: selection) else { return nil }
        let openInBrowser = PopoverMenuItem(
            title: String(localized: "Open Home Assistant"), systemImage: "safari", startsSection: true,
            shortcut: "⌘O"
        ) { _ = coordinator.openInBrowser(row.server) }
        switch row {
        case .room(let room, let id, _):
            let open = PopoverMenuItem(
                title: String(localized: "Open Room"), systemImage: "arrow.right", shortcut: "↵"
            ) { coordinator.open(id) }
            let items = HomeActionsMenu.items(room: room, server: id.server, coordinator: coordinator)
            return PopoverMenuContent(
                header: HomeWording.name(room), items: [open] + items + [openInBrowser])
        case .entity(let entity, let id, _):
            let items = HomeActionsMenu.items(entity: entity) {
                coordinator.run($0, on: entity, server: id.server)
            }
            return PopoverMenuContent(
                header: entity.name, items: items + [launcherItem(id), openInBrowser])
        case .home(_, let name, let phase):
            guard phase != .connecting else { return nil }
            let retry = PopoverMenuItem(
                title: Self.mendTitle(phase), systemImage: "arrow.clockwise", shortcut: "↵"
            ) { mend(phase) }
            return PopoverMenuContent(header: name, items: [retry, openInBrowser])
        }
    }

    private func launcherItem(_ id: HomeItemID) -> PopoverMenuItem {
        let isShown = coordinator.isInLauncher(id)
        return PopoverMenuItem(
            title: isShown
                ? String(localized: "Hide from Root Search") : String(localized: "Show in Root Search"),
            systemImage: isShown ? "eye.slash" : "magnifyingglass", startsSection: true
        ) { coordinator.setInLauncher(!isShown, id) }
    }

    // MARK: - Body

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        guard !rows.isEmpty else { return AnyView(empty) }
        return AnyView(
            HomeList(
                groups: groups, selectedID: row(at: selection)?.id, scroll: scroll,
                onActivate: { id in
                    guard let index = select(id) else { return }
                    if hasPrimaryAction(at: index) { activate(at: index) }
                },
                onActions: { id in if select(id) != nil { openActions() } }))
    }

    private func select(_ id: String) -> Int? {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return nil }
        vm.selection = index
        return index
    }

    private var empty: EmptyResults<Image> {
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
