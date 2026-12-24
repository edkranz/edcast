import Foundation

/// One running timer, stopwatch or alarm, held as a date so no clock has to count it down.
struct TimerItem: Identifiable, Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case timer, stopwatch, alarm }

    let id: UUID
    let kind: Kind
    let label: String?
    /// How long a timer was set for, so it can run again; zero for the other two.
    private(set) var length: TimeInterval
    /// When a timer or an alarm rings, or when a stopwatch would have started had it never paused.
    private(set) var date: Date
    private(set) var pausedAt: Date?

    init(_ request: TimerRequest, now: Date, id: UUID = UUID()) {
        self.id = id
        label = request.label
        switch request {
        case .timer(let seconds, _): (kind, length, date) = (.timer, seconds, now.addingTimeInterval(seconds))
        case .stopwatch: (kind, length, date) = (.stopwatch, 0, now)
        case .alarm(let ringsAt, _): (kind, length, date) = (.alarm, 0, ringsAt)
        }
    }

    var isPaused: Bool { pausedAt != nil }

    /// Time left on a timer or an alarm, time gone on a stopwatch.
    func reading(at now: Date) -> TimeInterval {
        let now = pausedAt ?? now
        return max(kind == .stopwatch ? now.timeIntervalSince(date) : date.timeIntervalSince(now), 0)
    }

    /// Nil for what never rings: a stopwatch, and anything paused.
    var ringsAt: Date? { kind == .stopwatch || isPaused ? nil : date }

    /// An alarm names a time of day, so there is nothing about it to hold.
    mutating func togglePause(at now: Date) {
        guard kind != .alarm else { return }
        if let pausedAt {
            date += now.timeIntervalSince(pausedAt)
            self.pausedAt = nil
        } else {
            pausedAt = now
        }
    }

    mutating func restart(at now: Date) {
        guard kind != .alarm else { return }
        date = now.addingTimeInterval(length)
        pausedAt = nil
    }

    mutating func extend(by seconds: TimeInterval) {
        guard kind == .timer else { return }
        date += seconds
        length += seconds
    }

    /// The same item ringing again shortly: a snooze keeps its name and its kind.
    func snoozed(for seconds: TimeInterval, from now: Date) -> TimerItem {
        var item = self
        item.date = now.addingTimeInterval(seconds)
        item.pausedAt = nil
        return item
    }
}
