import SwiftUI

/// The nearest timer's face, reading the store here so only this label redraws each second.
struct TimerMenuBarLabel: View {
    private var store: TimerStore { AppCore.shared.timers }

    var body: some View {
        if let item = store.ringing.first {
            Image(systemName: "bell.fill").accessibilityLabel(TimerWording.title(item))
        } else if let item = shown {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: item.isPaused ? "pause.fill" : TimerWording.symbol(item.kind))
                if item.kind != .alarm { Text(TimerWording.face(item, now: store.now)).monospacedDigit() }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text(verbatim: "\(TimerWording.title(item)): \(TimerWording.face(item, now: store.now))"))
        }
    }

    /// The timer that rings first, then a stopwatch, then an alarm, and paused ones last.
    private var shown: TimerItem? {
        store.items.min { rank($0) < rank($1) }
    }

    private func rank(_ item: TimerItem) -> (Int, Date) {
        let kind =
            switch item.kind {
            case .timer: 0
            case .stopwatch: 1
            case .alarm: 2
            }
        return (item.isPaused ? kind + 3 : kind, item.date)
    }
}

struct TimerMenuBarMenu: View {
    var body: some View {
        let coordinator = AppCore.shared.timerCoordinator
        let store = AppCore.shared.timers
        Group {
            ForEach(store.ringing) { item in
                Section(TimerWording.title(item)) {
                    Button("Stop", systemImage: "stop.fill") { coordinator.silence(item) }
                    Button("Snooze", systemImage: "zzz") { coordinator.snooze(item) }
                }
            }
            ForEach(store.items) { item in
                Section(heading(item)) {
                    if item.kind != .alarm {
                        Button(
                            item.isPaused ? "Resume" : "Pause",
                            systemImage: item.isPaused ? "play.fill" : "pause.fill"
                        ) { store.togglePause(item.id) }
                    }
                    if item.kind == .timer {
                        Button("Add 1 Minute", systemImage: "plus") { store.extend(item.id, by: 60) }
                    }
                    Button("Delete", systemImage: "trash") { store.remove(item.id) }
                }
            }
            Divider()
            Button(CommandID.timers.name, systemImage: "list.bullet") { coordinator.show() }
        }
        .labelStyle(.titleAndIcon)
    }

    /// The end rather than the face: a menu is drawn once, so a countdown in it would stand still.
    private func heading(_ item: TimerItem) -> String {
        item.kind == .alarm
            ? "\(TimerWording.title(item)) · \(TimerWording.moment(item.date, now: Date()))"
            : "\(TimerWording.title(item)) · \(TimerWording.detail(item, now: Date()))"
    }
}
