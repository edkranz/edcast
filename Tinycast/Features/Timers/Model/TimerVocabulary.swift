import Foundation

/// The words a phrase is built from, and how far off a keyword may be spelled.
enum TimerVocabulary {
    enum Subject { case timer, stopwatch, alarm, reminder, wake }

    /// Words that carry no meaning at either end of a name: `for`, `set a`, `to`.
    static let filler: Set<String> = [
        "a", "an", "the", "my", "me", "for", "to", "in", "at", "on", "of", "by", "and", "with", "from", "now",
        "please", "pls", "set", "start", "begin", "create", "make", "add", "new", "next", "go", "give", "need",
        "i", "want", "called", "named", "name", "label", "labelled", "labeled", "titled", "about", "that",
        "this", "clock", "up", "off", "is", "it", "hey", "can", "you", "around", "exactly", "just", "quick", "long",
        "lasting", "going", "have", "get", "ring"
    ]

    /// Asking to end one is not asking for another.
    static let endings: Set<String> = [
        "stop", "cancel", "end", "delete", "remove", "clear", "pause", "resume", "reset", "kill", "dismiss",
        "silence", "snooze"
    ]

    /// Nothing here repeats, so a phrase asking for that gets no answer rather than half of one.
    static let repeats: Set<String> = ["every", "everyday", "daily", "weekly", "weekdays", "weekends", "each"]

    /// Real words one slip away from `timer` or `alarm`, which must stay themselves.
    private static let lookalikes: Set<String> = [
        "time", "times", "timed", "tier", "tiger", "timber", "tamer", "tiler", "alarmed", "alar"
    ]

    static func subject(_ word: String) -> Subject? {
        if ["timer", "timers", "countdown"].contains(word) { return .timer }
        if ["alarm", "alarms"].contains(word) { return .alarm }
        guard !lookalikes.contains(word) else { return nil }
        if word.first == "t", isNear(word, "timer", within: 1) { return .timer }
        if word.first == "a", isNear(word, "alarm", within: 1) { return .alarm }
        if word.first == "c", isNear(word, "countdown", within: 2) { return .timer }
        if word.first == "s", isNear(word, "stopwatch", within: 2) { return .stopwatch }
        return nil
    }

    static func unit(_ word: String) -> TimeInterval? {
        switch word {
        case "s", "sec", "secs", "second", "seconds": return 1
        case "m", "min", "mins", "minute", "minutes", "mn", "mnt", "minit", "minits": return 60
        case "h", "hr", "hrs", "hour", "hours": return 3600
        default: break
        }
        guard word.count >= 6 else { return nil }
        if word.first == "m", isNear(word, "minutes", within: 2) { return 60 }
        if word.first == "s", isNear(word, "seconds", within: 2) { return 1 }
        return nil
    }

    static func number(_ word: String) -> Double? { small[word] ?? tens[word] }

    static func isTens(_ word: String) -> Bool { tens[word] != nil }

    private static let small: [String: Double] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
        "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16,
        "seventeen": 17, "eighteen": 18, "nineteen": 19
    ]

    private static let tens: [String: Double] = [
        "twenty": 20, "thirty": 30, "forty": 40, "fourty": 40, "fifty": 50, "sixty": 60, "ninety": 90
    ]

    /// Sunday is 1, as `Calendar` counts.
    static func weekday(_ word: String) -> Int? {
        switch word {
        case "sunday", "sun": 1
        case "monday", "mon": 2
        case "tuesday", "tue", "tues": 3
        case "wednesday", "wed", "weds": 4
        case "thursday", "thu", "thur", "thurs": 5
        case "friday", "fri": 6
        case "saturday", "sat": 7
        default: nil
        }
    }

    static func isTomorrow(_ word: String) -> Bool {
        ["tomorrow", "tmr", "tmrw", "tomoz", "tomo"].contains(word)
            || word.first == "t" && word.count >= 7 && isNear(word, "tomorrow", within: 2)
    }

    /// Edits between two words, a swap of neighbours counting as one.
    static func isNear(_ word: String, _ target: String, within limit: Int) -> Bool {
        let a = Array(word)
        let b = Array(target)
        guard abs(a.count - b.count) <= limit else { return false }
        var beforeLast: [Int] = []
        var last = Array(0...b.count)
        for i in a.indices {
            var row = [i + 1]
            for j in b.indices {
                var cost = min(last[j] + (a[i] == b[j] ? 0 : 1), last[j + 1] + 1, row[j] + 1)
                if i > 0, j > 0, a[i] == b[j - 1], a[i - 1] == b[j] { cost = min(cost, beforeLast[j - 1] + 1) }
                row.append(cost)
            }
            beforeLast = last
            last = row
        }
        return last[b.count] <= limit
    }
}
