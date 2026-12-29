import Foundation

/// Learns what follows which circumstances: counts per signal, plus how far to trust each signal.
///
/// A signal's opinion is a lift: how much more often an item was opened in this circumstance than
/// usual. Scores add the log lifts, each scaled by a learned trust, to how often it is opened anyway.
struct HabitModel: Sendable {
    enum Signal: String, CaseIterable, Sendable {
        case time, day, front, previous, lastLaunch, wake, displays, audio, meeting, copied, site
        /// About each item itself: whether it is running, or has a badge.
        case open, unread
        /// Habits that exist only as a combination, such as Friday at 4.
        case dayTime, appPair, appCopied, displayTime

        var parents: (Signal, Signal)? {
            switch self {
            case .dayTime: (.time, .day)
            case .appPair: (.front, .previous)
            case .appCopied: (.front, .copied)
            case .displayTime: (.displays, .time)
            default: nil
            }
        }

        /// Below 1, because signals repeat each other: waking up and 9am are often one fact.
        var initialTrust: Double {
            switch self {
            case .open, .dayTime, .appPair, .appCopied, .displayTime: 0.5
            default: 0.7
            }
        }

        static let membership: [Signal] = [.open, .unread]
        static let single = allCases.filter { $0.parents == nil && !membership.contains($0) }
        static let combined = allCases.filter { $0.parents != nil }
    }

    struct Score: Sendable {
        let item: String
        /// Unnormalized log probability.
        let value: Double
        let probability: Double
        /// The signal that argued hardest for this item, when one clearly did.
        let reason: Signal?
    }

    private struct Reading {
        let value: String
        let weight: Double
    }

    private struct Seen {
        var total = 0.0
        var items: [String: Double] = [:]
    }

    /// How being in a list, such as the badged apps, goes with being opened.
    private struct Membership {
        var total = 0.0
        /// How often each app was in the list, and how often an item was when it was opened.
        var seen: [String: Double] = [:]
        var picked: [String: Double] = [:]
        var pickTotal: [String: Double] = [:]
        /// Over every item together, so a badge can matter on an app that never had one before.
        var hits = 0.0
        var expected = 0.0
    }

    /// A habit counts for half after a month.
    static let halfLife: TimeInterval = 30 * 86_400
    static let switchWeight = 0.3
    /// Pseudo-counts pulling a lift towards 1, so a single coincidence says little.
    private static let singleSmoothing = 20.0
    private static let combinedSmoothing = 40.0
    private static let seedWeight = 20.0
    private static let floor = 0.2
    private static let learningRate = 0.03
    private static let trustPull = 0.002
    private static let liftRange = -2.5...3.5
    /// Enough of a push (in log odds) to name as the reason.
    private static let reasonThreshold = 0.7

    private(set) var trust: [Signal: Double]
    private var epoch: Date?
    private var seed: [String: Double] = [:]
    private var launches: [String: Double] = [:]
    private var opens: [String: Double] = [:]
    private var seen: [Signal: [String: Seen]] = [:]
    private var opensTotal = 0.0
    private var memberships: [Signal: Membership] = [:]

    init() {
        trust = Dictionary(uniqueKeysWithValues: Signal.allCases.map { ($0, $0.initialTrust) })
    }

    var known: Set<String> { Set(opens.keys).union(seed.keys) }

    // MARK: - Learning

    mutating func apply(_ seed: [String: Double]) {
        self.seed = seed
    }

    mutating func learn(_ example: HabitExample) {
        let isLaunch = example.source == .launch
        if isLaunch {
            adjustTrust(example)
        }
        let weight = scale(at: example.at) * (isLaunch ? 1 : Self.switchWeight)
        let item = example.item
        if isLaunch { launches[item, default: 0] += weight }
        for signal in Signal.membership {
            guard let members = Self.members(signal, of: example.moment) else { continue }
            learn(item, among: members, signal, weight: weight, front: example.moment.front)
        }
        opens[item, default: 0] += weight
        opensTotal += weight
        for (signal, readings) in Self.readings(of: example.moment) {
            for reading in readings {
                seen[signal, default: [:]][reading.value, default: Seen()].total += weight * reading.weight
                seen[signal]?[reading.value]?.items[item, default: 0] += weight * reading.weight
            }
        }
        if epoch == nil { epoch = example.at }
    }

    private mutating func learn(
        _ item: String, among members: Set<String>, _ signal: Signal, weight: Double, front: String?
    ) {
        var membership = memberships[signal] ?? Membership()
        membership.total += weight
        membership.pickTotal[item, default: 0] += weight
        for app in members { membership.seen[app, default: 0] += weight }
        if members.contains(item) {
            membership.picked[item, default: 0] += weight
            membership.hits += weight
        }
        // The app in front can't be the one opened, so it is no part of what to expect.
        let frontOpens = front.flatMap { opens[$0] } ?? 0
        let memberOpens = members.reduce(0) { $0 + ($1 == front ? 0 : opens[$1] ?? 0) }
        if opensTotal > frontOpens {
            membership.expected += weight * memberOpens / (opensTotal - frontOpens)
        }
        memberships[signal] = membership
    }

    private static func members(_ signal: Signal, of moment: HabitMoment) -> Set<String>? {
        (signal == .open ? moment.open : moment.unread).map(Set.init)
    }

    mutating func forget(_ item: String) {
        seed[item] = nil
        launches[item] = nil
        opensTotal -= opens.removeValue(forKey: item) ?? 0
        for signal in memberships.keys {
            memberships[signal]?.picked[item] = nil
            memberships[signal]?.pickTotal[item] = nil
        }
        for signal in seen.keys {
            for value in seen[signal]?.keys.map({ $0 }) ?? [] {
                guard let count = seen[signal]?[value]?.items.removeValue(forKey: item) else { continue }
                seen[signal]?[value]?.total -= count
            }
        }
    }

    /// One step of logistic regression: up for signals that favored what was opened, else down.
    private mutating func adjustTrust(_ example: HabitExample) {
        let candidates = known.subtracting([example.moment.front].compactMap { $0 }).sorted()
        guard let picked = candidates.firstIndex(of: example.item), candidates.count > 1 else { return }
        let lifts = lifts(for: candidates, in: example.moment, at: example.at)
        let probabilities = Self.softmax(values(of: candidates, lifts: lifts, at: example.at))
        for (signal, lift) in lifts {
            let expected = zip(probabilities, lift).reduce(0) { $0 + $1.0 * $1.1 }
            let current = trust[signal] ?? signal.initialTrust
            let next =
                current + Self.learningRate * (lift[picked] - expected)
                - Self.trustPull * (current - signal.initialTrust)
            trust[signal] = min(1.5, max(0, next))
        }
    }

    // MARK: - Scoring

    /// Every candidate, likeliest first. `corrections` are added to the scores before ranking.
    func scores(
        for candidates: [String], in moment: HabitMoment, at date: Date,
        corrections: [String: Double] = [:]
    ) -> [Score] {
        guard !candidates.isEmpty else { return [] }
        let lifts = lifts(for: candidates, in: moment, at: date)
        var values = values(of: candidates, lifts: lifts, at: date)
        for index in candidates.indices { values[index] += corrections[candidates[index]] ?? 0 }
        let probabilities = Self.softmax(values)
        return candidates.indices.map { index in
            Score(
                item: candidates[index], value: values[index], probability: probabilities[index],
                reason: reason(at: index, lifts: lifts))
        }
        .sorted { $0.value != $1.value ? $0.value > $1.value : $0.item < $1.item }
    }

    private func reason(at index: Int, lifts: [Signal: [Double]]) -> Signal? {
        let pushes = lifts.map { signal, lift in (signal, (trust[signal] ?? 0) * lift[index]) }
        guard let best = pushes.max(by: { ($0.1, $1.0.rawValue) < ($1.1, $0.0.rawValue) }),
            best.1 >= Self.reasonThreshold
        else { return nil }
        return best.0
    }

    private func values(
        of candidates: [String], lifts: [Signal: [Double]], at date: Date
    ) -> [Double] {
        let base = shares(of: candidates, in: launches, at: date)
        return candidates.indices.map { index in
            lifts.reduce(log(base[index])) { $0 + (trust[$1.key] ?? 0) * $1.value[index] }
        }
    }

    /// Each candidate's share of everything opened, before the moment is considered.
    private func shares(
        of candidates: [String], in counts: [String: Double], at date: Date
    ) -> [Double] {
        let scale = scale(at: date)
        let seeded = max(candidates.reduce(0) { $0 + (seed[$1] ?? 0) }, .leastNormalMagnitude)
        let raw = candidates.map {
            (counts[$0] ?? 0) / scale + Self.seedWeight * (seed[$0] ?? 0) / seeded + Self.floor
        }
        let total = raw.reduce(0, +)
        return raw.map { $0 / total }
    }

    private func lifts(
        for candidates: [String], in moment: HabitMoment, at date: Date
    ) -> [Signal: [Double]] {
        let readings = Self.readings(of: moment)
        let scale = scale(at: date)
        let usual = shares(of: candidates, in: opens, at: date)
        var lifts: [Signal: [Double]] = [:]
        for signal in Signal.single {
            guard let values = readings[signal] else { continue }
            lifts[signal] = lift(
                signal, values, candidates, expected: usual, smoothing: Self.singleSmoothing,
                scale: scale)
        }
        for signal in Signal.membership {
            guard let members = Self.members(signal, of: moment), let membership = memberships[signal]
            else { continue }
            lifts[signal] = lift(candidates, among: members, membership, scale: scale)
        }
        for signal in Signal.combined {
            guard let values = readings[signal], let (first, second) = signal.parents else { continue }
            // Expects what its two parts already predict, so it only adds what they miss.
            let raw = candidates.indices.map {
                usual[$0] * exp((lifts[first]?[$0] ?? 0) + (lifts[second]?[$0] ?? 0))
            }
            let total = raw.reduce(0, +)
            lifts[signal] = lift(
                signal, values, candidates, expected: raw.map { max($0 / total, 1e-6) },
                smoothing: Self.combinedSmoothing, scale: scale)
        }
        return lifts
    }

    private func lift(
        _ signal: Signal, _ readings: [Reading], _ candidates: [String], expected: [Double],
        smoothing: Double, scale: Double
    ) -> [Double] {
        var result = [Double](repeating: 0, count: candidates.count)
        for reading in readings {
            let seen = seen[signal]?[reading.value]
            let total = (seen?.total ?? 0) / scale
            for index in candidates.indices {
                let share = expected[index]
                let count = (seen?.items[candidates[index]] ?? 0) / scale
                let ratio = (count + smoothing * share) / (total + smoothing) / expected[index]
                result[index] += reading.weight * Self.clamp(log(ratio))
            }
        }
        return result
    }

    private func lift(
        _ candidates: [String], among members: Set<String>, _ membership: Membership, scale: Double
    ) -> [Double] {
        let smoothing = Self.singleSmoothing
        // What being listed does in general is the starting guess for each item.
        let general =
            (membership.hits / scale + smoothing) / (membership.expected / scale + smoothing)
        return candidates.map { item in
            let listed = ((membership.seen[item] ?? 0) / scale + 1) / (membership.total / scale + 2)
            let guess = min(0.98, listed * general)
            let picked =
                ((membership.picked[item] ?? 0) / scale + smoothing * guess)
                / ((membership.pickTotal[item] ?? 0) / scale + smoothing)
            return Self.clamp(
                log(members.contains(item) ? picked / listed : (1 - picked) / (1 - listed)))
        }
    }

    // MARK: - Reading a moment

    private static func readings(of moment: HabitMoment) -> [Signal: [Reading]] {
        var readings: [Signal: [Reading]] = [:]
        // Half hours, spread over the neighbors: 8:59 and 9:01 are the same habit.
        let slot = moment.minute / 30
        readings[.time] = [
            Reading(value: "\((slot + 47) % 48)", weight: 0.25), Reading(value: "\(slot)", weight: 0.5),
            Reading(value: "\((slot + 1) % 48)", weight: 0.25)
        ]
        readings[.day] = [Reading(value: moment.isWeekend ? "weekend" : "week", weight: 1)]
        readings[.dayTime] = [Reading(value: "\(moment.weekday)-\(moment.minute / 120)", weight: 1)]
        if let front = moment.front {
            readings[.front] = [Reading(value: front, weight: 1)]
            if let last = moment.recent.first {
                readings[.appPair] = [Reading(value: front + "|" + last, weight: 1)]
            }
        }
        let recent = zip(moment.recent, [0.6, 0.25, 0.15]).map { Reading(value: $0, weight: $1) }
        if !recent.isEmpty { readings[.previous] = recent }
        if let minutes = moment.minutesSinceWake {
            readings[.wake] = [
                Reading(value: minutes < 10 ? "just" : minutes < 60 ? "hour" : "later", weight: 1)
            ]
        }
        if let displays = moment.displays {
            readings[.displays] = [Reading(value: displays, weight: 1)]
            readings[.displayTime] = [
                Reading(value: "\(displays)|\(moment.minute / 360)", weight: 1)
            ]
        }
        if let meeting = moment.meeting {
            readings[.meeting] = [Reading(value: meeting.rawValue, weight: 1)]
        }
        if let copied = moment.copied {
            readings[.copied] = [Reading(value: copied.rawValue, weight: 1)]
            if let front = moment.front {
                readings[.appCopied] = [Reading(value: front + "|" + copied.rawValue, weight: 1)]
            }
        }
        if let last = moment.lastLaunch { readings[.lastLaunch] = [Reading(value: last, weight: 1)] }
        if let audio = moment.audio { readings[.audio] = [Reading(value: audio, weight: 1)] }
        if let site = moment.site { readings[.site] = [Reading(value: site, weight: 1)] }
        return readings
    }

    // MARK: - Arithmetic

    /// New counts grow instead of every old one shrinking; reads divide it back out.
    private func scale(at date: Date) -> Double {
        guard let epoch else { return 1 }
        return exp2(date.timeIntervalSince(epoch) / Self.halfLife)
    }

    private static func clamp(_ value: Double) -> Double {
        min(liftRange.upperBound, max(liftRange.lowerBound, value))
    }

    static func softmax(_ values: [Double]) -> [Double] {
        guard let top = values.max() else { return [] }
        let raw = values.map { exp($0 - top) }
        let total = raw.reduce(0, +)
        return raw.map { $0 / total }
    }
}
