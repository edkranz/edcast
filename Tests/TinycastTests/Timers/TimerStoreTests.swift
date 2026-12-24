import Foundation
import Testing

@testable import Tinycast

@MainActor
@Suite struct TimerStoreTests {
    /// Moved by hand, so no test waits for a real timer.
    private final class Clock {
        var now = Date(timeIntervalSinceReferenceDate: 1000)
    }

    private let clock = Clock()
    private let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json")

    private func makeStore() -> TimerStore {
        TimerStore(fileURL: file, clock: { [clock] in clock.now })
    }

    @Test func aTimerRingsOnceItIsUpAndNotBefore() {
        defer { try? FileManager.default.removeItem(at: file) }
        let store = makeStore()
        var rung: [Bool] = []
        store.onRing = { _, onTime in rung.append(onTime) }
        store.add(.timer(seconds: 60, label: "tea"))
        clock.now += 59
        store.ringDue()
        #expect(rung.isEmpty)
        clock.now += 1
        store.ringDue()
        #expect(rung == [true])
        #expect(store.items.isEmpty)
        #expect(store.ringing.map(\.label) == ["tea"])
    }

    @Test func oneMissedByAnHourStillShowsButStaysQuiet() {
        defer { try? FileManager.default.removeItem(at: file) }
        let store = makeStore()
        var rung: [Bool] = []
        store.onRing = { _, onTime in rung.append(onTime) }
        store.add(.alarm(at: clock.now + 60, label: nil))
        clock.now += 3660
        store.ringDue()
        #expect(rung == [false])
        #expect(store.ringing.count == 1)
    }

    @Test func pausingHoldsTheTimeLeft() throws {
        defer { try? FileManager.default.removeItem(at: file) }
        let store = makeStore()
        let id = store.add(.timer(seconds: 300, label: nil)).id
        clock.now += 100
        store.togglePause(id)
        clock.now += 5000
        store.ringDue()
        #expect(try #require(store.items.first).reading(at: clock.now) == 200)
        store.togglePause(id)
        #expect(try #require(store.items.first).ringsAt == clock.now + 200)
    }

    @Test func aStopwatchCountsOnlyWhileItRuns() throws {
        defer { try? FileManager.default.removeItem(at: file) }
        let store = makeStore()
        let id = store.add(.stopwatch(label: nil)).id
        clock.now += 30
        store.togglePause(id)
        clock.now += 30
        store.togglePause(id)
        clock.now += 5
        #expect(try #require(store.items.first).reading(at: clock.now) == 35)
        store.restart(id)
        #expect(try #require(store.items.first).reading(at: clock.now) == 0)
    }

    @Test func everythingRunningSurvivesARelaunch() {
        defer { try? FileManager.default.removeItem(at: file) }
        let store = makeStore()
        store.add(.timer(seconds: 300, label: "tea"))
        store.add(.alarm(at: clock.now + 900, label: nil))
        #expect(makeStore().items == store.items)
    }

    @Test func anAnsweredTimerRunsItsFullLengthAgain() throws {
        defer { try? FileManager.default.removeItem(at: file) }
        let store = makeStore()
        let id = store.add(.timer(seconds: 60, label: nil)).id
        clock.now += 60
        store.ringDue()
        store.repeatTimer(id)
        #expect(store.ringing.isEmpty)
        #expect(try #require(store.items.first).ringsAt == clock.now + 60)
    }

    @Test func aSnoozedAlarmComesBack() throws {
        defer { try? FileManager.default.removeItem(at: file) }
        let store = makeStore()
        let id = store.add(.alarm(at: clock.now + 60, label: "gym")).id
        clock.now += 60
        store.ringDue()
        store.snooze(id, for: 300)
        #expect(store.ringing.isEmpty)
        #expect(try #require(store.items.first).ringsAt == clock.now + 300)
        #expect(store.items.first?.label == "gym")
    }

    @Test(arguments: [(299.2, true, "5:00"), (3723, true, "1:02:03"), (61.9, false, "1:01")])
    func theFaceReadsLikeAClock(_ seconds: TimeInterval, _ countsDown: Bool, _ expected: String) {
        #expect(TimerText.clock(seconds, countsDown: countsDown) == expected)
    }
}
