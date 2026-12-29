import Foundation

/// What was true of the Mac when something was opened. Facts only: never text read from a window.
struct HabitMoment: Codable, Equatable, Sendable {
    enum Meeting: String, Codable, Sendable {
        case none
        case soon
        case underway
        /// Over in the last few minutes.
        case ended
    }

    /// What kind of thing was copied: the thing itself never gets this far.
    enum Copied: String, Codable, CaseIterable, Sendable {
        /// Nothing in the last few minutes; an old clipboard says nothing.
        case none
        case text, link, email, color, image, file
    }

    /// Minutes since midnight where the Mac was.
    var minute: Int
    /// 0 is Sunday; `isWeekend` carries what the reader's region calls one.
    var weekday: Int
    var isWeekend: Bool
    /// Bundle IDs: the app in front, then the ones before it, newest first.
    var front: String?
    var recent: [String] = []
    var minutesSinceWake: Int?
    var displays: String?
    /// Nil while Calendar is off, which says nothing about meetings.
    var meeting: Meeting?
    /// The regular apps running; nil for an app switch, which would repeat them hundreds of times.
    var open: [String]?
    /// Apps with a badge in the Dock; nil while nothing may look.
    var unread: [String]?
    /// Nil while Clipboard History is off, which says nothing about copying.
    var copied: Copied?
    /// The item last opened from the launcher, while that is recent enough to belong together.
    var lastLaunch: String?
    /// The name of the sound output, such as a pair of headphones.
    var audio: String?
    /// The host of the page in front, never its path.
    var site: String?
}

extension HabitMoment {
    init(at date: Date, calendar: Calendar, front: String? = nil) {
        let parts = calendar.dateComponents([.hour, .minute, .weekday], from: date)
        self.init(
            minute: (parts.hour ?? 0) * 60 + (parts.minute ?? 0), weekday: (parts.weekday ?? 1) - 1,
            isWeekend: calendar.isDateInWeekend(date), front: front)
    }
}

/// One line of the log.
enum HabitRecord: Codable, Equatable, Sendable {
    /// Usage learned before the log began, so the first predictions are not from nothing.
    case seed([String: Double], at: Date)
    case opened(HabitExample)
    /// Drops what was learned about one item up to here.
    case forgot(String)
}

struct HabitExample: Codable, Equatable, Sendable {
    enum Source: String, Codable, Sendable {
        /// Chosen in the launcher.
        case launch
        /// Came forward any other way: weaker evidence, because a notification can do it.
        case appSwitch
    }

    var at: Date
    var source: Source
    /// `AppEntry.preferenceKey`, which for an app is its bundle ID.
    var item: String
    var moment: HabitMoment
    /// What Smart Suggestions offered, in order; nil when it was not showing.
    var offered: [String]?
}
