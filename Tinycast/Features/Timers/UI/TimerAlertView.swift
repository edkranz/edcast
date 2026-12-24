import SwiftUI

/// What has rung and waits for an answer. It never takes the keyboard from what you are typing.
struct TimerAlertView: View {
    @Environment(\.metrics) private var metrics
    let items: [TimerItem]
    let coordinator: TimerCoordinator

    var body: some View {
        VStack(spacing: metrics.spacing.lg) {
            ForEach(items) { item in
                row(item)
            }
        }
        .padding(metrics.spacing.xl)
        .frame(width: metrics.scaled(Theme.Size.timerAlertWidth))
        .background(Theme.Colors.panelScrim)
        .background(GlassEffectView())
        .clipShape(RoundedRectangle(cornerRadius: metrics.radius.card, style: .continuous))
    }

    private func row(_ item: TimerItem) -> some View {
        HStack(spacing: metrics.spacing.lg) {
            IconTile(symbol: TimerWording.symbol(item.kind), tint: .orange)
                .frame(width: metrics.size.dialogButtonHeight, height: metrics.size.dialogButtonHeight)
            VStack(alignment: .leading, spacing: metrics.spacing.xxs) {
                Text(TimerWording.title(item))
                    .font(metrics.typography.panelTitle)
                    .lineLimit(1)
                Text(detail(item))
                    .font(metrics.typography.rowTrailing)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: metrics.spacing.md)
            if item.kind == .timer {
                Button("Repeat") { coordinator.repeatTimer(item) }
                    .buttonStyle(.modalAction(.standard, fillsWidth: false))
            } else {
                Button("Snooze") { coordinator.snooze(item) }
                    .buttonStyle(.modalAction(.standard, fillsWidth: false))
            }
            Button("Stop") { coordinator.silence(item) }
                .buttonStyle(.modalAction(.primary, fillsWidth: false))
        }
    }

    private func detail(_ item: TimerItem) -> String {
        item.kind == .timer
            ? String(localized: "\(TimerText.length(item.length, locale: .current)) is up")
            : TimerWording.moment(item.date, now: Date())
    }
}
