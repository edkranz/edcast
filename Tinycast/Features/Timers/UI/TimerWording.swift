import Foundation

/// Every sentence about a timer, so the card, the rows, the alert and the menu agree.
enum TimerWording {
    static func title(_ request: TimerRequest) -> String {
        if let label = request.label { return label.prefix(1).localizedUppercase + label.dropFirst() }
        switch request {
        case .timer: return String(localized: "Timer")
        case .stopwatch: return String(localized: "Stopwatch")
        case .alarm: return String(localized: "Alarm")
        }
    }

    static func title(_ item: TimerItem) -> String {
        if let label = item.label { return label.prefix(1).localizedUppercase + label.dropFirst() }
        return kind(item.kind)
    }

    static func kind(_ kind: TimerItem.Kind) -> String {
        switch kind {
        case .timer: String(localized: "Timer")
        case .stopwatch: String(localized: "Stopwatch")
        case .alarm: String(localized: "Alarm")
        }
    }

    /// `7:00 AM`, or with its day once that is not today.
    static func moment(_ date: Date, now: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return time }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
            calendar.isDate(date, inSameDayAs: tomorrow)
        {
            return String(localized: "\(time) tomorrow")
        }
        let day = date.formatted(.dateTime.weekday(.wide))
        return String(localized: "\(day) at \(time)")
    }

    static func started(_ request: TimerRequest, now: Date) -> String {
        switch request {
        case .timer(let seconds, _):
            String(localized: "Timer set for \(TimerText.length(seconds, locale: .current))")
        case .stopwatch: String(localized: "Stopwatch started")
        case .alarm(let date, _): String(localized: "Alarm set for \(moment(date, now: now))")
        }
    }

    static func detail(_ item: TimerItem, now: Date) -> String {
        if item.isPaused { return String(localized: "Paused") }
        switch item.kind {
        case .timer:
            return String(localized: "Ends at \(moment(item.date, now: now))")
        case .stopwatch:
            return String(localized: "Running")
        case .alarm:
            let distance = TimerText.distance(item.reading(at: now), locale: .current)
            return String(localized: "Rings in \(distance)")
        }
    }

    static func face(_ item: TimerItem, now: Date) -> String {
        item.kind == .alarm
            ? moment(item.date, now: now)
            : TimerText.clock(item.reading(at: now), countsDown: item.kind == .timer)
    }

    static func symbol(_ kind: TimerItem.Kind) -> String {
        switch kind {
        case .timer: "timer"
        case .stopwatch: "stopwatch.fill"
        case .alarm: "alarm.fill"
        }
    }
}

extension TimerRequest {
    var kind: TimerItem.Kind {
        switch self {
        case .timer: .timer
        case .stopwatch: .stopwatch
        case .alarm: .alarm
        }
    }
}
