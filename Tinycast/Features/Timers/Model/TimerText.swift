import Foundation

/// How a length of time is written, on the clock face and in a sentence.
enum TimerText {
    /// `4:59`, `1:02:03`. A countdown rounds up, so it reads zero only once it is over.
    static func clock(_ seconds: TimeInterval, countsDown: Bool) -> String {
        let whole = Int(countsDown ? seconds.rounded(.up) : seconds.rounded(.down))
        let pattern: Duration.TimeFormatStyle.Pattern =
            whole >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(whole).formatted(.time(pattern: pattern).locale(Locale(identifier: "en_US")))
    }

    /// `1 hr, 30 min`, in the reader's language.
    static func length(_ seconds: TimeInterval, locale: Locale) -> String {
        Duration.seconds(Int(seconds.rounded())).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated).locale(locale))
    }

    /// Time to go until an alarm, where seconds would only be noise.
    static func distance(_ seconds: TimeInterval, locale: Locale) -> String {
        let minutes = max((seconds / 60).rounded(.up), 1)
        return Duration.seconds(Int(minutes) * 60).formatted(
            .units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 2)
                .locale(locale))
    }
}
