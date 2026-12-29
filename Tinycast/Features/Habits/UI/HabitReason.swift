import Foundation

/// The few words at the end of a Smart Suggestions row: why it is there.
enum HabitReason {
    /// Nil for a usual favorite, and for a habit too vague to put into words.
    static func text(
        for pick: HabitLearner.Pick?, in moment: HabitMoment?, name: (String) -> String?
    ) -> String? {
        guard let item = pick?.item, let reason = pick?.reason, let moment else { return nil }
        switch reason {
        case .time, .dayTime:
            return String(localized: "Around this time")
        case .day:
            return moment.isWeekend
                ? String(localized: "Often on weekends") : String(localized: "Often on weekdays")
        case .front, .appPair:
            return moment.front.flatMap(name).map { String(localized: "Often after \($0)") }
        case .previous:
            return moment.recent.first.flatMap(name).map { String(localized: "Often after \($0)") }
        case .wake:
            return (moment.minutesSinceWake ?? .max) < 60
                ? String(localized: "After waking your Mac") : String(localized: "Later in the day")
        case .displays, .displayTime:
            return String(localized: "With these displays")
        case .meeting:
            switch moment.meeting {
            case .soon: return String(localized: "Before a meeting")
            case .underway: return String(localized: "During meetings")
            case .ended: return String(localized: "After a meeting")
            case .some(.none), nil: return String(localized: "Between meetings")
            }
        case .open:
            return String(localized: "With what's open")
        case .unread:
            return moment.unread?.contains(item) == true ? String(localized: "Has a badge") : nil
        case .copied, .appCopied:
            guard let copied = moment.copied, copied != .none else { return nil }
            return String(localized: "For what you copied")
        case .lastLaunch:
            return moment.lastLaunch.flatMap(name).map { String(localized: "Often after \($0)") }
        case .audio:
            return moment.audio.map { String(localized: "Often with \($0)") }
        case .site:
            return moment.site.map { String(localized: "Often while on \($0)") }
        }
    }
}
