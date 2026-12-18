import SwiftUI

/// Every screenshot and screen recording in macOS's screenshot folder, newest first.
struct ScreenshotScreen: PaletteScreen {
    let coordinator: ScreenshotCoordinator
    let vm: PaletteState
    let openActions: () -> Void

    var rows: [Screenshot] {
        ScreenshotLibrary.visible(coordinator.shots, query: vm.query, filter: vm.screenshotFilter)
    }

    private func shot(at selection: Int) -> Screenshot? {
        let rows = rows
        return rows.indices.contains(selection) ? rows[selection] : nil
    }

    var primaryActionTitle: String { String(localized: "Copy to Clipboard") }

    func hasPrimaryAction(at selection: Int) -> Bool { shot(at: selection) != nil }

    func hasActions(at selection: Int) -> Bool { shot(at: selection) != nil }

    func actions(at selection: Int) -> PopoverMenuContent? {
        guard let shot = shot(at: selection) else { return nil }
        return ScreenshotActionsMenu.content(shot: shot, coordinator: coordinator, target: vm.pasteTarget)
    }

    func activate(at selection: Int) {
        guard let shot = shot(at: selection) else { return }
        coordinator.copy(shot)
    }

    /// ⌘↵ pastes, as the emoji grid's does, so ↵ and ⌘↵ are the two ways to hand one over.
    func secondary(at selection: Int) -> Bool {
        guard let shot = shot(at: selection) else { return false }
        coordinator.paste(shot)
        return true
    }

    func perform(_ shortcut: PaletteShortcut, at selection: Int) -> Bool {
        guard let shot = shot(at: selection) else { return false }
        return ScreenshotActionsMenu.perform(shortcut, shot: shot, coordinator: coordinator)
    }

    /// A row of tiles vertically, landing on the last tile of a shorter last row; one horizontally.
    func move(_ delta: Int, axis: PaletteAxis, from selection: Int) -> Int? {
        let count = rows.count
        switch axis {
        case .vertical:
            guard count > 0 else { return selection }
            let columns = ScreenshotGridView.columns
            let next = selection + delta * columns
            if next >= count, selection / columns < (count - 1) / columns { return count - 1 }
            return count > next && next >= 0 ? next : selection
        case .horizontal:
            // With one result or none there is nothing to step to, so the caret keeps ←/→.
            guard count > 1 else { return nil }
            return min(max(selection + delta, 0), count - 1)
        }
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(content(selection: selection, scroll: scroll))
    }

    @ViewBuilder
    private func content(selection: Int, scroll: ScrollIntent) -> some View {
        let rows = rows
        let isSearching = !vm.query.trimmingCharacters(in: .whitespaces).isEmpty
        switch coordinator.state {
        case .loading where coordinator.shots.isEmpty:
            EmptyResults(text: String(localized: "Loading screenshots…"), systemImage: "photo.on.rectangle")
        case .unreadable(let folder):
            EmptyResults(
                text: String(localized: "Tinycast can’t read your screenshot folder."),
                detail: folder.path(percentEncoded: false), systemImage: "folder.badge.questionmark")
        default:
            if rows.isEmpty {
                EmptyResults(
                    text: isSearching
                        ? String(localized: "No matching screenshots") : vm.screenshotFilter.emptyMessage,
                    systemImage: "photo.on.rectangle")
            } else {
                ScreenshotGridView(
                    title: isSearching ? String(localized: "Results") : vm.screenshotFilter.sectionTitle,
                    shots: rows, selection: selection, scroll: scroll,
                    onSelect: { vm.selection = $0 },
                    onActivate: { activate(at: vm.selection) },
                    onActions: { index in
                        vm.selection = index
                        openActions()
                    })
            }
        }
    }
}

@MainActor
enum ScreenshotActionsMenu {
    static func content(
        shot: Screenshot, coordinator: ScreenshotCoordinator, target: PasteTarget?
    ) -> PopoverMenuContent {
        var items = [
            PopoverMenuItem(
                title: String(localized: "Copy to Clipboard"), systemImage: "doc.on.doc", shortcut: "↵"
            ) { coordinator.copy(shot) },
            PopoverMenuItem(
                title: target?.pasteTitle ?? String(localized: "Paste"),
                icon: .paste(target, fallback: "doc.on.clipboard"), shortcut: "⌘↵"
            ) { coordinator.paste(shot) },
            PopoverMenuItem(
                title: String(localized: "Open"), systemImage: shot.isRecording ? "play.rectangle" : "photo",
                startsSection: true, shortcut: "⌘O"
            ) { coordinator.open(shot) },
            PopoverMenuItem(
                title: String(localized: "Show in Finder"), systemImage: "folder", shortcut: "⌘F"
            ) { coordinator.showInFinder(shot) },
            PopoverMenuItem(title: String(localized: "Quick Look"), systemImage: "eye", shortcut: "⌘Y") {
                coordinator.toggleQuickLook(shot)
            }
        ]
        if !shot.isRecording {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Copy Text"), systemImage: "text.viewfinder",
                    startsSection: true, shortcut: "⇧⌘T"
                ) { coordinator.copyText(shot) })
        }
        items += [
            PopoverMenuItem(
                title: String(localized: "Copy File"), systemImage: "doc.on.clipboard",
                startsSection: shot.isRecording, shortcut: "⇧⌘C"
            ) { coordinator.copyFile(shot) },
            PopoverMenuItem(
                title: String(localized: "Copy Path"), systemImage: "doc.on.clipboard", shortcut: "⌃⌘C"
            ) { coordinator.copyPath(shot) },
            PopoverMenuItem(
                title: String(localized: "Move to Trash"), systemImage: "trash", startsSection: true,
                shortcut: "⌃X", isDestructive: true
            ) { coordinator.trash(shot) }
        ]
        return PopoverMenuContent(header: shot.name, items: items)
    }

    static func perform(
        _ shortcut: PaletteShortcut, shot: Screenshot, coordinator: ScreenshotCoordinator
    ) -> Bool {
        switch shortcut {
        case .openInApp: coordinator.open(shot)
        case .showInFinder: coordinator.showInFinder(shot)
        case .quickLook: coordinator.toggleQuickLook(shot)
        case .copyText where !shot.isRecording: coordinator.copyText(shot)
        case .copyFile: coordinator.copyFile(shot)
        case .copyPath: coordinator.copyPath(shot)
        case .delete: coordinator.trash(shot)
        default: return false
        }
        return true
    }
}
