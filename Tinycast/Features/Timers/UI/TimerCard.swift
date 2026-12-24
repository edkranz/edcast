import SwiftUI

/// The launcher's answer to `5 min timer`: what ↵ starts, and when it would ring.
struct TimerCard: View {
    @Environment(\.metrics) private var metrics
    let request: TimerRequest
    let selected: Bool

    var body: some View {
        HStack(spacing: metrics.spacing.xl) {
            SymbolImage(name: TimerWording.symbol(request.kind), size: metrics.size.headerIconSlot)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: metrics.spacing.xs) {
                Text(headline)
                    .font(metrics.typography.calcResult.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let subtitle {
                    Text(subtitle)
                        .font(metrics.typography.rowTrailing)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, metrics.spacing.xl)
        .padding(.vertical, metrics.spacing.xxl)
        .leadCard(selected: selected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var headline: String {
        switch request {
        case .timer(let seconds, _): TimerText.length(seconds, locale: .current)
        case .stopwatch: TimerWording.title(request)
        case .alarm(let date, _): TimerWording.moment(date, now: Date())
        }
    }

    private var subtitle: String? {
        let now = Date()
        let detail: String
        switch request {
        case .timer(let seconds, _):
            let end = TimerWording.moment(now.addingTimeInterval(seconds), now: now)
            detail = String(localized: "Ends at \(end)")
        case .stopwatch: return nil
        case .alarm(let date, _):
            let distance = TimerText.distance(date.timeIntervalSince(now), locale: .current)
            detail = String(localized: "Rings in \(distance)")
        }
        return "\(TimerWording.title(request)) · \(detail)"
    }
}

extension TimerRequest {
    var actionTitle: String {
        switch self {
        case .timer: String(localized: "Start Timer")
        case .stopwatch: String(localized: "Start Stopwatch")
        case .alarm: String(localized: "Set Alarm")
        }
    }
}

@MainActor
enum TimerRequestMenu {
    static func content(request: TimerRequest, core: AppCore) -> PopoverMenuContent {
        PopoverMenuContent(
            header: TimerWording.title(request),
            items: [
                PopoverMenuItem(
                    title: request.actionTitle, systemImage: TimerWording.symbol(request.kind), shortcut: "↵"
                ) {
                    core.timerCoordinator.run(request)
                },
                PopoverMenuItem(title: CommandID.timers.name, systemImage: "list.bullet", startsSection: true) {
                    core.timerCoordinator.show()
                }
            ])
    }
}
