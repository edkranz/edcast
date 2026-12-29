import SwiftUI

/// Everything running, led by whatever the search field asks for: `5` or `7am` is enough here.
struct TimersScreen: PaletteScreen {
    enum Row: Identifiable, Equatable {
        case request(TimerRequest)
        case ringing(TimerItem)
        case item(TimerItem)

        var id: String {
            switch self {
            case .request: "request"
            case .ringing(let item): "ringing-\(item.id)"
            case .item(let item): item.id.uuidString
            }
        }

        var item: TimerItem? {
            switch self {
            case .request: nil
            case .ringing(let item), .item(let item): item
            }
        }
    }

    let coordinator: TimerCoordinator
    let vm: PaletteState
    let openActions: () -> Void
    let rows: [Row]

    init(coordinator: TimerCoordinator, vm: PaletteState, openActions: @escaping () -> Void) {
        self.coordinator = coordinator
        self.vm = vm
        self.openActions = openActions
        let query = vm.query.trimmingCharacters(in: .whitespaces)
        let request = query.isEmpty ? nil : coordinator.looseRequest(in: query)
        let matches: (TimerItem) -> Bool = {
            query.isEmpty || request != nil || TimerWording.title($0).localizedStandardContains(query)
        }
        rows =
            (request.map { [.request($0)] } ?? [])
            + coordinator.store.ringing.filter(matches).map(Row.ringing)
            + coordinator.store.items.filter(matches).map(Row.item)
    }

    private func row(at selection: Int) -> Row? {
        rows.indices.contains(selection) ? rows[selection] : nil
    }

    private var current: Row? { row(at: min(max(vm.selection, 0), max(rows.count - 1, 0))) }

    var primaryActionTitle: String {
        switch current {
        case .request(let request): request.actionTitle
        case .ringing: String(localized: "Stop")
        case .item(let item) where item.isPaused: String(localized: "Resume")
        case .item: String(localized: "Pause")
        case nil: String(localized: "Start Timer")
        }
    }

    /// An alarm has nothing to pause, and ↵ must never be what deletes one.
    func hasPrimaryAction(at selection: Int) -> Bool {
        if case .item(let item) = row(at: selection) { return item.kind != .alarm }
        return true
    }

    func activate(at selection: Int) {
        switch row(at: selection) {
        case .request(let request):
            coordinator.add(request)
            vm.query = ""
        case .ringing(let item): coordinator.silence(item)
        case .item(let item): coordinator.store.togglePause(item.id)
        case nil: break
        }
    }

    func secondary(at selection: Int) -> Bool { false }

    func perform(_ shortcut: PaletteShortcut, at selection: Int) -> Bool {
        switch (shortcut, row(at: selection)) {
        case (.restart, .item(let item)) where item.kind != .alarm:
            coordinator.store.restart(item.id)
        case (.restart, .ringing(let item)) where item.kind == .timer:
            coordinator.repeatTimer(item)
        case (.delete, .item(let item)): coordinator.store.remove(item.id)
        case (.delete, .ringing(let item)): coordinator.silence(item)
        case (.deleteAll, _): coordinator.store.removeAll()
        case (.copyName, .item(let item)): coordinator.copyReading(of: item)
        default: return false
        }
        return true
    }

    func actions(at selection: Int) -> PopoverMenuContent? {
        switch row(at: selection) {
        case .request(let request):
            PopoverMenuContent(
                header: TimerWording.title(request),
                items: [
                    PopoverMenuItem(
                        title: request.actionTitle, systemImage: TimerWording.symbol(request.kind),
                        shortcut: "↵"
                    ) { activate(at: selection) }
                ])
        case .ringing(let item): ringingActions(item)
        case .item(let item): itemActions(item)
        case nil: nil
        }
    }

    private func ringingActions(_ item: TimerItem) -> PopoverMenuContent {
        var items = [
            PopoverMenuItem(title: String(localized: "Stop"), systemImage: "stop.fill", shortcut: "↵") {
                coordinator.silence(item)
            }
        ]
        if item.kind == .timer {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Repeat"), systemImage: "arrow.clockwise", shortcut: "⌘R"
                ) { coordinator.repeatTimer(item) })
        }
        items.append(
            PopoverMenuItem(title: String(localized: "Snooze"), systemImage: "zzz") {
                coordinator.snooze(item)
            })
        return PopoverMenuContent(header: TimerWording.title(item), items: items)
    }

    private func itemActions(_ item: TimerItem) -> PopoverMenuContent {
        let store = coordinator.store
        var items: [PopoverMenuItem] = []
        if item.kind != .alarm {
            items += [
                PopoverMenuItem(
                    title: item.isPaused ? String(localized: "Resume") : String(localized: "Pause"),
                    systemImage: item.isPaused ? "play.fill" : "pause.fill", shortcut: "↵"
                ) { store.togglePause(item.id) },
                PopoverMenuItem(
                    title: String(localized: "Restart"), systemImage: "arrow.clockwise", shortcut: "⌘R"
                ) { store.restart(item.id) }
            ]
        }
        if item.kind == .timer {
            items += [
                PopoverMenuItem(title: String(localized: "Add 1 Minute"), systemImage: "plus") {
                    store.extend(item.id, by: 60)
                },
                PopoverMenuItem(title: String(localized: "Add 5 Minutes"), systemImage: "plus") {
                    store.extend(item.id, by: 300)
                }
            ]
        }
        items += [
            PopoverMenuItem(
                title: String(localized: "timer-copy-time", defaultValue: "Copy Time"),
                systemImage: "doc.on.doc", startsSection: true, shortcut: "⌥⌘C"
            ) { coordinator.copyReading(of: item) },
            PopoverMenuItem(
                title: String(localized: "Delete"), systemImage: "trash", startsSection: true,
                shortcut: "⌃X", isDestructive: true
            ) { store.remove(item.id) },
            PopoverMenuItem(
                title: String(localized: "Delete All"), systemImage: "trash", shortcut: "⌃⇧X",
                isDestructive: true
            ) { store.removeAll() }
        ]
        return PopoverMenuContent(header: TimerWording.title(item), items: items)
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        guard !rows.isEmpty else {
            return AnyView(
                EmptyResults(
                    text: vm.query.isEmpty
                        ? String(localized: "Type “5 min”, “7am” or “stopwatch” to start one")
                        : String(localized: "No matching timers")))
        }
        return AnyView(
            TimersList(
                rows: rows, selectedID: row(at: selection)?.id, store: coordinator.store, scroll: scroll,
                onActivate: { index in
                    vm.selection = index
                    if hasPrimaryAction(at: index) { activate(at: index) }
                },
                onActions: { index in
                    vm.selection = index
                    openActions()
                }))
    }
}

private struct TimersList: View {
    @Environment(\.metrics) private var metrics
    let rows: [TimersScreen.Row]
    let selectedID: String?
    let store: TimerStore
    let scroll: ScrollIntent
    let onActivate: (Int) -> Void
    let onActions: (Int) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        rowView(row, selected: row.id == selectedID)
                            .selectionFrame(row.id == selectedID)
                            .contentShape(Rectangle())
                            .onTapGesture { onActivate(index) }
                            .onRightClick { onActions(index) }
                    }
                }
                .padding(.horizontal, metrics.spacing.md)
                .padding(.top, metrics.spacing.xs)
                .padding(.bottom, metrics.spacing.md)
                .hideNativeScrollers()
                .scrollOriginAnchor()
            }
            .edgeDissolve()
            .thinScrollbar()
            .scrollFollowsSelection(
                scroll, row: selectedID, atOrigin: selectedID == rows.first?.id, proxy: proxy)
        }
    }

    @ViewBuilder
    private func rowView(_ row: TimersScreen.Row, selected: Bool) -> some View {
        switch row {
        case .request(let request):
            TimerCard(request: request, selected: selected)
                .padding(.bottom, metrics.spacing.md)
        case .ringing(let item):
            TimerRow(item: item, detail: String(localized: "Ringing"), face: nil, selected: selected)
        case .item(let item):
            TimerRow(
                item: item, detail: TimerWording.detail(item, now: store.now),
                face: TimerWording.face(item, now: store.now), selected: selected)
        }
    }
}

private struct TimerRow: View {
    @Environment(\.metrics) private var metrics
    let item: TimerItem
    let detail: String
    let face: String?
    let selected: Bool
    @State private var hovered = false

    private var fill: Color {
        if selected { return Theme.Colors.selection }
        return hovered ? Theme.Colors.rowHover : .clear
    }

    var body: some View {
        HStack(spacing: metrics.spacing.lg) {
            IconTile(symbol: TimerWording.symbol(item.kind), tint: .orange)
                .frame(width: metrics.size.resultRowIcon, height: metrics.size.resultRowIcon)
            Text(TimerWording.title(item))
                .font(metrics.typography.rowTitle)
                .lineLimit(1)
            Text(detail)
                .font(metrics.typography.rowTrailing)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: metrics.spacing.md)
            if let face {
                Text(face)
                    .font(metrics.typography.rowTitle.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(item.isPaused ? .secondary : .primary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, metrics.spacing.md)
        .padding(.vertical, metrics.spacing.sm)
        .background(RoundedRectangle(cornerRadius: metrics.radius.row, style: .continuous).fill(fill))
        .armedHover($hovered)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
