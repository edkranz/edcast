import Foundation

/// Reads `5 min timer`, `set an alarm for half past 7 tomorrow` or `remind me in an hour to call mum`.
struct TimerPhrase {
    private typealias Vocabulary = TimerVocabulary

    private static let longestPhrase = 32
    private static let longestTimer: TimeInterval = 100 * 3600

    private let text: String
    private let tokens: [TimerPhraseToken]
    private let now: Date
    private let calendar: Calendar
    private var used: [Bool]

    /// The launcher's reading: nothing answers unless the phrase names a timer, stopwatch or alarm.
    static func request(in text: String, now: Date, calendar: Calendar) -> TimerRequest? {
        var phrase = TimerPhrase(text: text, now: now, calendar: calendar)
        return phrase?.namedRequest()
    }

    /// The Timers screen's reading, where `5` or `7am` alone is already enough.
    static func looseRequest(in text: String, now: Date, calendar: Calendar) -> TimerRequest? {
        if let request = request(in: text, now: now, calendar: calendar) { return request }
        var phrase = TimerPhrase(text: text, now: now, calendar: calendar)
        return phrase?.bareRequest()
    }

    private init?(text: String, now: Date, calendar: Calendar) {
        let tokens = TimerPhraseToken.tokens(in: text)
        guard !tokens.isEmpty, tokens.count <= Self.longestPhrase else { return nil }
        let words = tokens.compactMap(\.word)
        guard !words.contains(where: Vocabulary.repeats.contains) else { return nil }
        self.text = text
        self.tokens = tokens
        self.now = now
        self.calendar = calendar
        used = Array(repeating: false, count: tokens.count)
    }

    // MARK: - Requests

    private mutating func namedRequest() -> TimerRequest? {
        guard let subject = takeSubject() else { return nil }
        switch subject {
        case .stopwatch: return stopwatch()
        case .timer: return timer()
        case .alarm: return alarm()
        case .wake: return alarm(waking: true)
        case .reminder: return reminder()
        }
    }

    private mutating func bareRequest() -> TimerRequest? {
        guard !startsWithAnEnding else { return nil }
        guard firstDuration() == nil else { return timer() }
        if namesADay || firstTime(explicitOnly: true).map(hasMeridiem) == true { return alarm() }
        return timer()
    }

    private func stopwatch() -> TimerRequest? {
        let rest = tokens.indices.filter { !used[$0] }.drop { isFiller($0) && !introducesName($0) }
        guard let first = rest.first else { return .stopwatch(label: nil) }
        // `Stopwatch Pro` is an app someone is looking for, `stopwatch for laps` is not.
        guard introducesName(first), let label = label() else { return nil }
        return .stopwatch(label: label)
    }

    private mutating func timer() -> TimerRequest? {
        if let until = takeDeadline() {
            return timer(lasting: until.timeIntervalSince(now).rounded())
        }
        if let duration = firstDuration() {
            take(duration.range)
            return timer(lasting: duration.seconds)
        }
        if let time = firstTime(explicitOnly: true), hasMeridiem(time), let date = takeDate(time) {
            return timer(lasting: date.timeIntervalSince(now).rounded())
        }
        for index in tokens.indices where !used[index] {
            if case .clock(let parts, _) = tokens[index].kind, let seconds = Self.seconds(parts) {
                take(index..<index + 1)
                return timer(lasting: seconds)
            }
            if let amount = amount(at: index) {
                take(amount.range)
                return timer(lasting: amount.value * 60)
            }
        }
        return nil
    }

    private func timer(lasting seconds: TimeInterval) -> TimerRequest? {
        guard seconds >= 1, seconds < Self.longestTimer, !leavesATimeUnread else { return nil }
        return .timer(seconds: seconds.rounded(), label: label())
    }

    private mutating func alarm(waking: Bool = false) -> TimerRequest? {
        if let duration = firstDuration() {
            take(duration.range)
            guard duration.seconds >= 1, !leavesATimeUnread else { return nil }
            return .alarm(at: now.addingTimeInterval(duration.seconds), label: label())
        }
        guard var time = firstTime(explicitOnly: true) ?? firstTime(explicitOnly: false) else { return nil }
        // `wake me at 7`, said at noon, is still about the morning.
        if waking, !namesADay, !hasMeridiem(time), (5...11).contains(time.hour) { time.half = .am }
        guard let date = takeDate(time), !leavesATimeUnread else { return nil }
        return .alarm(at: date, label: label())
    }

    private mutating func reminder() -> TimerRequest? {
        if firstDuration() != nil { return timer() }
        if let time = firstTime(explicitOnly: true) {
            guard let date = takeDate(time) else { return nil }
            return .alarm(at: date, label: label())
        }
        // `remind me at 5`, where the bare number is a time only because of the word before it.
        guard let time = firstTime(explicitOnly: false), time.range.lowerBound > 0,
            ["at", "by"].contains(tokens[time.range.lowerBound - 1].word), let date = takeDate(time)
        else { return nil }
        return .alarm(at: date, label: label())
    }

    // MARK: - Subject

    private var startsWithAnEnding: Bool {
        guard let word = tokens.first?.word else { return false }
        return Vocabulary.endings.contains(word) && tokens.dropFirst().first?.word != "watch"
    }

    private mutating func takeSubject() -> TimerVocabulary.Subject? {
        guard !startsWithAnEnding else { return nil }
        for index in tokens.indices {
            guard let word = tokens[index].word else { continue }
            let next = self.word(index + 1)
            switch (word, next) {
            case ("stop", "watch"):
                take(index..<index + 2)
                return .stopwatch
            case ("count", "down"):
                take(index..<index + 2)
                return .timer
            case ("remind", _), ("reminder", _):
                take(index..<index + 1)
                return .reminder
            case ("wake", "me"), ("wake", "up"):
                take(index..<index + 1)
                return .wake
            default:
                guard let subject = Vocabulary.subject(word) else { continue }
                take(index..<index + 1)
                return subject
            }
        }
        return nil
    }

    // MARK: - Durations

    private struct Duration {
        let seconds: TimeInterval
        let range: Range<Int>
    }

    private struct Amount {
        let value: Double
        let range: Range<Int>
    }

    private func firstDuration() -> Duration? {
        for index in tokens.indices where !used[index] {
            if let duration = duration(at: index) { return duration }
        }
        return nil
    }

    /// Descending units only, so `1 hour 30 min` is one length and `5 min 10 min` is not.
    private func duration(at start: Int) -> Duration? {
        var seconds: TimeInterval = 0
        var smallest = TimeInterval.infinity
        var end = start
        while end < tokens.count {
            var next = end
            if smallest.isFinite, word(next) == "and" { next += 1 }
            if let term = term(at: next, below: smallest) {
                seconds += term.seconds
                smallest = term.unit
                end = term.end
                continue
            }
            if smallest.isFinite, let bare = bareRemainder(at: next, of: smallest) {
                seconds += bare
                end = next + 1
            }
            break
        }
        guard smallest.isFinite else { return nil }
        return Duration(seconds: seconds, range: start..<end)
    }

    private func term(
        at index: Int, below limit: TimeInterval
    ) -> (seconds: TimeInterval, unit: TimeInterval, end: Int)? {
        if index < tokens.count, !used[index], case .clock(let parts, _) = tokens[index].kind,
            parts.count == 2, let unit = unit(at: index + 1), unit > 1, unit < limit
        {
            return (Double(parts[0]) * unit + Double(parts[1]) * unit / 60, unit, index + 2)
        }
        guard let amount = amount(at: index) else { return nil }
        let half = fraction(at: amount.range.upperBound)
        let unitIndex = half?.end ?? amount.range.upperBound
        guard let unit = unit(at: unitIndex), unit < limit else { return nil }
        // `a second timer` is another one, not a one-second one, and `7 a m` is a time of day.
        if isArticle(index), unitIndex == index + 1 {
            guard unit > 1, (word(unitIndex)?.count ?? 0) > 1 else { return nil }
        }
        var value = amount.value + (half?.value ?? 0)
        var end = unitIndex + 1
        if half == nil, let trailing = fraction(at: end), self.unit(at: trailing.end) == nil {
            value += trailing.value
            end = trailing.end
        }
        return (value * unit, unit, end)
    }

    /// `1h30` and `1 hour 30`; after minutes only a glued `5m30`, since `5 min 3 eggs` is a name.
    private func bareRemainder(at index: Int, of unit: TimeInterval) -> TimeInterval? {
        guard index < tokens.count, unit > 1, !used[index],
            case .number(let value, let digits) = tokens[index].kind, value < 60, digits.count <= 2,
            tokens[index].isGlued || unit == 3600, !isMeridiem(at: index + 1)
        else { return nil }
        return value * unit / 60
    }

    /// `and a half`, `and a quarter`, on either side of the unit.
    private func fraction(at index: Int) -> (value: Double, end: Int)? {
        guard word(index) == "and" else { return nil }
        let next = isArticle(index + 1) ? index + 2 : index + 1
        switch word(next) {
        case "half": return (0.5, next + 1)
        case "quarter": return (0.25, next + 1)
        default: return nil
        }
    }

    private func amount(at index: Int) -> Amount? {
        guard index < tokens.count, !used[index] else { return nil }
        if case .number(let value, _) = tokens[index].kind { return Amount(value: value, range: index..<index + 1) }
        guard let word = tokens[index].word else { return nil }
        switch word {
        case "a", "an":
            let next = self.word(index + 1) ?? ""
            if ["half", "quarter", "couple"].contains(next), let rest = amount(at: index + 1) {
                return Amount(value: rest.value, range: index..<rest.range.upperBound)
            }
            guard Vocabulary.unit(next) != nil else { return nil }
            return Amount(value: 1, range: index..<index + 1)
        case "half": return Amount(value: 0.5, range: index..<skippingJoiners(index + 1))
        case "quarter": return Amount(value: 0.25, range: index..<skippingJoiners(index + 1))
        case "couple": return Amount(value: 2, range: index..<skippingJoiners(index + 1))
        default: break
        }
        guard let value = Vocabulary.number(word) else { return nil }
        if value == 3, self.word(index + 1) == "quarters" {
            return Amount(value: 0.75, range: index..<skippingJoiners(index + 2))
        }
        if Vocabulary.isTens(word), let next = self.word(index + 1), let unit = Vocabulary.number(next), unit < 10 {
            return Amount(value: value + unit, range: index..<index + 2)
        }
        return Amount(value: value, range: index..<index + 1)
    }

    /// The `of an` in `a quarter of an hour`.
    private func skippingJoiners(_ index: Int) -> Int {
        var index = index
        while let word = word(index), ["of", "a", "an"].contains(word) { index += 1 }
        return index
    }

    private func unit(at index: Int) -> TimeInterval? { word(index).flatMap(Vocabulary.unit) }

    /// `1:30` is a minute and a half, `1:30:00` an hour and a half.
    private static func seconds(_ parts: [Int]) -> TimeInterval? {
        guard parts.dropFirst().allSatisfy({ (0..<60).contains($0) }) else { return nil }
        return TimeInterval(parts.reduce(0) { $0 * 60 + $1 })
    }

    // MARK: - Times of day

    private struct ClockTime {
        enum Half { case am, pm }

        var hour: Int
        var minute: Int
        /// Nil leaves both halves of the day open, for the words around it or the clock to decide.
        var half: Half?
        var is24Hour = false
        var isExplicit = false
        var range: Range<Int>
    }

    private func hasMeridiem(_ time: ClockTime) -> Bool { time.half != nil || time.is24Hour }

    private func firstTime(explicitOnly: Bool) -> ClockTime? {
        for index in tokens.indices where !used[index] {
            if let time = time(at: index), time.isExplicit || !explicitOnly { return time }
        }
        return nil
    }

    private func time(at index: Int) -> ClockTime? {
        guard var time = spokenTime(at: index) ?? digitTime(at: index) ?? wordTime(at: index) else {
            return nil
        }
        guard (0..<24).contains(time.hour), (0..<60).contains(time.minute) else { return nil }
        var end = time.range.upperBound
        if word(end) == "oclock" {
            time.isExplicit = true
            end += 1
        }
        if let meridiem = meridiem(at: end) {
            guard time.hour <= 12 || meridiem.half == .pm else { return nil }
            if time.hour <= 12 { time.half = meridiem.half }
            time.isExplicit = true
            end = meridiem.end
        } else if unit(at: end) != nil {
            return nil
        }
        time.range = index..<end
        return time
    }

    /// `noon`, `half past seven`, `quarter to 8`, `ten past 6`.
    private func spokenTime(at index: Int) -> ClockTime? {
        switch word(index) {
        case "noon", "midday":
            return ClockTime(
                hour: 12, minute: 0, is24Hour: true, isExplicit: true, range: index..<index + 1)
        case "midnight":
            return ClockTime(hour: 0, minute: 0, is24Hour: true, isExplicit: true, range: index..<index + 1)
        default: break
        }
        let minutes: Int
        var next = index + 1
        switch word(index) {
        case "half": minutes = 30
        case "quarter": minutes = 15
        default:
            guard let amount = amount(at: index), amount.value > 0, amount.value < 60 else { return nil }
            minutes = Int(amount.value)
            next = amount.range.upperBound
        }
        guard let joiner = word(next), ["past", "after", "to", "til", "till", "before"].contains(joiner),
            let hour = amount(at: next + 1), hour.value == hour.value.rounded(), (1...12).contains(hour.value)
        else { return nil }
        let isPast = joiner == "past" || joiner == "after"
        let hourBefore = hour.value == 1 ? 12 : Int(hour.value) - 1
        return ClockTime(
            hour: isPast ? Int(hour.value) : hourBefore, minute: isPast ? minutes : 60 - minutes,
            isExplicit: true, range: index..<hour.range.upperBound)
    }

    private func digitTime(at index: Int) -> ClockTime? {
        guard index < tokens.count, !used[index] else { return nil }
        let range = index..<index + 1
        switch tokens[index].kind {
        case .word: return nil
        case .clock(let parts, let digits):
            guard parts.count == 2 else { return nil }
            return ClockTime(
                hour: parts[0], minute: parts[1], is24Hour: is24Hour(parts[0], digits), isExplicit: true,
                range: range)
        case .number(let value, let digits):
            let parts = digits.split(whereSeparator: { ".,".contains($0) })
            if parts.count == 2, parts[1].count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) {
                return ClockTime(
                    hour: hour, minute: minute, is24Hour: is24Hour(hour, digits), range: range)
            }
            guard value == value.rounded(), value >= 0, value < 2400, let whole = Int(digits) else { return nil }
            if let minute = spacedMinute(after: index) {
                return ClockTime(
                    hour: whole, minute: minute, is24Hour: is24Hour(whole, digits), range: index..<index + 2)
            }
            guard digits.count >= 3 else {
                return ClockTime(hour: whole, minute: 0, is24Hour: is24Hour(whole, digits), range: range)
            }
            return ClockTime(
                hour: whole / 100, minute: whole % 100, is24Hour: is24Hour(whole / 100, digits), range: range)
        }
    }

    /// The `30` of `7 30 am`; without the meridiem it is as likely a number of something else.
    private func spacedMinute(after index: Int) -> Int? {
        guard index + 1 < tokens.count, !used[index + 1],
            case .number(let minute, let digits) = tokens[index + 1].kind, digits.count == 2,
            isMeridiem(at: index + 2)
        else { return nil }
        return Int(minute)
    }

    private func is24Hour(_ hour: Int, _ digits: String) -> Bool {
        hour == 0 || hour > 12 || digits.hasPrefix("0")
    }

    /// `seven`, `seven thirty`, `six forty five`.
    private func wordTime(at index: Int) -> ClockTime? {
        guard let hour = word(index).flatMap(Vocabulary.number), (1...12).contains(hour) else { return nil }
        var end = index + 1
        var minute = 0
        if word(end) != nil, let minutes = amount(at: end), minutes.value >= 10, minutes.value < 60 {
            minute = Int(minutes.value)
            end = minutes.range.upperBound
        }
        return ClockTime(hour: Int(hour), minute: minute, range: index..<end)
    }

    private func meridiem(at index: Int) -> (half: ClockTime.Half, end: Int)? {
        switch word(index) {
        case "am": return (.am, index + 1)
        case "pm": return (.pm, index + 1)
        case let letter? where letter == "a" || letter == "p":
            let half = letter == "a" ? ClockTime.Half.am : .pm
            if word(index + 1) == "m" { return (half, index + 2) }
            return tokens[index].isGlued ? (half, index + 1) : nil
        default: return nil
        }
    }

    private func isMeridiem(at index: Int) -> Bool { meridiem(at: index) != nil }

    // MARK: - Dates

    private enum Day: Equatable { case today, tomorrow, weekday(Int) }

    private var namesADay: Bool {
        tokens.contains { token in
            guard let word = token.word else { return false }
            return Vocabulary.isTomorrow(word) || Vocabulary.weekday(word) != nil
                || ["today", "tonight", "morning", "evening", "afternoon"].contains(word)
        }
    }

    /// `until 3pm`, or nil when no time follows it.
    private mutating func takeDeadline() -> Date? {
        guard
            let index = tokens.indices.first(where: {
                !used[$0] && ["until", "till", "til", "untill"].contains(word($0))
            }), let time = time(at: index + 1)
        else { return nil }
        take(index..<index + 1)
        return takeDate(time)
    }

    private mutating func takeDate(_ time: ClockTime) -> Date? {
        take(time.range)
        var day: Day?
        var half = time.half
        for index in tokens.indices where !used[index] {
            guard let word = word(index) else { continue }
            if Vocabulary.isTomorrow(word) {
                day = .tomorrow
            } else if let weekday = Vocabulary.weekday(word) {
                day = .weekday(weekday)
            } else if word == "today" {
                day = .today
            } else if word == "morning" {
                half = half ?? .am
            } else if ["afternoon", "evening"].contains(word) {
                half = half ?? .pm
            } else if ["night", "tonight"].contains(word) {
                half = half ?? (time.hour == 12 || time.hour < 5 ? .am : .pm)
            } else {
                continue
            }
            take(index..<index + 1)
        }
        return date(time, half: half, day: day)
    }

    private func date(_ time: ClockTime, half: ClockTime.Half?, day: Day?) -> Date? {
        let hours: [Int]
        if time.is24Hour {
            hours = [time.hour]
        } else if let half {
            hours = [time.hour % 12 + (half == .pm ? 12 : 0)]
        } else if day == nil || day == .today {
            hours = [time.hour % 12, time.hour % 12 + 12]
        } else {
            hours = [time.hour]
        }
        let dates = hours.compactMap { hour in next(hour: hour, minute: time.minute, on: day) }
        return dates.min()
    }

    private func next(hour: Int, minute: Int, on day: Day?) -> Date? {
        var components = DateComponents(hour: hour, minute: minute, second: 0)
        var after = now
        switch day {
        case .tomorrow:
            guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            else { return nil }
            // One second early, so midnight itself still counts as after it.
            after = tomorrow.addingTimeInterval(-1)
        case .weekday(let weekday): components.weekday = weekday
        case .today, nil: break
        }
        guard let date = calendar.nextDate(after: after, matching: components, matchingPolicy: .nextTime)
        else { return nil }
        return day == .today && !calendar.isDate(date, inSameDayAs: now) ? nil : date
    }

    // MARK: - Name

    /// `5 min 10 min timer` asks for two things, so it gets no answer rather than the first of them.
    private var leavesATimeUnread: Bool {
        if firstDuration() != nil { return true }
        if let time = firstTime(explicitOnly: true), time.half != nil { return true }
        let rest = tokens.indices.filter { !used[$0] && !isFiller($0) }
        return !rest.isEmpty && rest.allSatisfy { tokens[$0].isNumeric }
    }

    /// What the reader called it: whatever is left once the words that only join are off its ends.
    private func label() -> String? {
        var parts: [String] = []
        var index = 0
        while index < tokens.count {
            guard !used[index] else {
                index += 1
                continue
            }
            let end = tokens.indices[index...].first { used[$0] } ?? tokens.count
            var run = index..<end
            while let first = run.first, isFiller(first) { run = first + 1..<run.upperBound }
            while let last = run.last, isFiller(last) { run = run.lowerBound..<last }
            if let first = run.first, let last = run.last {
                parts.append(String(text[tokens[first].range.lowerBound..<tokens[last].range.upperBound]))
            }
            index = end
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    private func isFiller(_ index: Int) -> Bool { word(index).map(Vocabulary.filler.contains) ?? false }

    private func introducesName(_ index: Int) -> Bool {
        word(index).map { ["for", "called", "named", "to"].contains($0) } ?? false
    }

    private func isArticle(_ index: Int) -> Bool { word(index) == "a" || word(index) == "an" }

    // MARK: - Tokens

    private func word(_ index: Int) -> String? {
        tokens.indices.contains(index) && !used[index] ? tokens[index].word : nil
    }

    private mutating func take(_ range: Range<Int>) {
        for index in range { used[index] = true }
    }
}
