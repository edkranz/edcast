import Foundation
import Testing

@testable import Tinycast

extension HabitsSuite {
    @MainActor
    @Suite("Habit manager")
    struct HabitManagerTests {
        private let scratch: ScratchDirectory
        private let repository: HabitLogRepository
        private let date = HabitHistory.start
        private let clock = Clock()

        private final class Clock {
            var now = HabitHistory.start
        }

        init() throws {
            scratch = try ScratchDirectory("habits")
            repository = HabitLogRepository(directory: scratch.url.appending(path: "habits"))
        }

        private func manager(usage: [String: Double] = ["app1": 500, "app2": 300]) -> HabitManager {
            HabitManager(
                repository: repository, monitor: nil, usage: { usage }, now: { [clock] in clock.now })
        }

        private func example(_ item: String, minute: Int = 600) -> HabitRecord {
            .opened(
                HabitExample(
                    at: date, source: .launch, item: item,
                    moment: HabitMoment(minute: minute, weekday: 1, isWeekend: false)))
        }

        @Test func theLogComesBackInOrderAcrossMonths() throws {
            let later = date.addingTimeInterval(40 * 86_400)
            try repository.append(example("second"), at: later)
            try repository.append(example("first"), at: date)
            #expect(repository.recent() == [example("first"), example("second")])
        }

        @Test func aLineCutShortCostsOnlyItself() throws {
            try repository.append(example("kept"), at: date)
            let file = try #require(
                FileManager.default.contentsOfDirectory(
                    at: repository.directory, includingPropertiesForKeys: nil
                ).first)
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(#"{"opened":{"_0":"#.utf8))
            try handle.close()
            try repository.append(example("after"), at: date)
            #expect(repository.recent() == [example("kept"), example("after")])
        }

        @Test func theLogIsReadableOnlyByItsOwner() throws {
            try repository.append(example("item"), at: date)
            let folder = try FileManager.default.attributesOfItem(atPath: repository.directory.path)
            #expect(folder[.posixPermissions] as? Int == 0o700)
        }

        @Test func aLaunchIsLoggedWithTheMomentItWasOfferedIn() async throws {
            let manager = manager()
            manager.apply(enabled: true, readsOtherApps: false)
            await manager.flush()
            manager.prepare(from: ["app1", "app2"], front: "editor")
            manager.launched("app1")
            await manager.flush()

            let records = repository.recent()
            #expect(manager.summary.launches == 1)
            #expect(records.count == 2)
            #expect(records.first == .seed(["app1": 500, "app2": 300], at: date))
            guard case .opened(let example)? = records.last else {
                Issue.record("No launch was logged")
                return
            }
            #expect(example.item == "app1")
            #expect(example.moment.front == "editor")
        }

        @Test func theLaunchersOwnLaunchIsNotCountedTwice() async {
            let manager = manager()
            manager.apply(enabled: true, readsOtherApps: false)
            await manager.flush()
            manager.launched("app1")
            let moment = HabitMoment(minute: 600, weekday: 1, isWeekend: false)
            manager.switched(to: "app1", in: moment, at: date.addingTimeInterval(20))
            manager.switched(to: "browser", in: moment, at: date.addingTimeInterval(1))
            manager.switched(to: "chat", in: moment, at: date.addingTimeInterval(60))
            await manager.flush()
            let items = repository.recent().compactMap { record -> String? in
                guard case .opened(let example) = record else { return nil }
                return example.item
            }
            #expect(Set(items) == ["app1", "chat"])
            #expect(items.count == 2)
        }

        @Test func aLaunchRemembersTheOneBeforeItForAWhile() async {
            let manager = manager()
            manager.apply(enabled: true, readsOtherApps: false)
            await manager.flush()
            for (item, minutes) in [("app1", 0.0), ("app2", 5.0), ("app3", 45.0)] {
                clock.now = date.addingTimeInterval(minutes * 60)
                manager.prepare(from: [], front: nil)
                manager.launched(item)
            }
            await manager.flush()
            let before = repository.recent().compactMap { record -> [String?]? in
                guard case .opened(let example) = record else { return nil }
                return [example.moment.lastLaunch]
            }
            #expect(before == [[nil], ["app1"], [nil]])
        }

        @Test func onlyAFreshCopyCountsAndOnlyItsKind() {
            func kind(_ text: String, age: TimeInterval = 60) -> HabitMoment.Copied {
                let item = ClipboardItem(
                    id: UUID(), kind: .text, text: text, imagePath: nil,
                    createdAt: date.addingTimeInterval(-age), sourceBundleID: nil)
                return HabitMomentMonitor.copied(item, at: date)
            }
            #expect(kind("https://example.com/a?b=c") == .link)
            #expect(kind("someone@example.com") == .email)
            #expect(kind("just some words") == .text)
            #expect(kind("https://example.com", age: 3_600) == .none)
        }

        @Test func onlyTheHostOfAPageIsKept() throws {
            func site(_ text: String) throws -> String? {
                WebsitePolicy.site(of: try #require(URL(string: text)))
            }
            #expect(try site("https://www.Example.com/private/path?token=1") == "example.com")
            #expect(try site("file:///Users/someone/notes.html") == nil)
            #expect(WebsitePolicy.isPrivate(title: "Example — Private Browsing"))
            #expect(!WebsitePolicy.isPrivate(title: "Example"))
        }

        @Test func picksHoldStillWhileTheLauncherIsUp() async throws {
            for record in HabitManagerTests.mornings { try repository.append(record, at: date) }
            let manager = manager()
            manager.apply(enabled: true, readsOtherApps: false)
            await manager.flush()
            #expect(manager.summary.isProven)
            manager.prepare(from: ["claude", "app1", "app2", "app3"], front: nil)
            let shown = manager.picks
            #expect(shown.count == HabitLearner.pickCount)
            for _ in 0..<5 { manager.launched("app3") }
            manager.forget(try #require(shown.first).item)
            await manager.flush()
            #expect(manager.picks == shown)
        }

        @Test func turningItOffKeepsTheLogAndRecordsNothing() async {
            let manager = manager()
            manager.apply(enabled: true, readsOtherApps: false)
            await manager.flush()
            manager.apply(enabled: false, readsOtherApps: false)
            manager.launched("app1")
            manager.prepare(from: ["app1", "app2"], front: nil)
            await manager.flush()
            #expect(manager.picks.isEmpty)
            #expect(!manager.summary.isEmpty)
            #expect(repository.recent().count == 1)
        }

        @Test func clearingDeletesWhatWasLearned() async throws {
            for record in HabitManagerTests.mornings { try repository.append(record, at: date) }
            let manager = manager()
            manager.apply(enabled: true, readsOtherApps: false)
            await manager.flush()
            #expect(manager.summary.launches > 0)
            manager.clear()
            await manager.flush()
            #expect(manager.summary.isEmpty)
            #expect(repository.recent() == [.seed(["app1": 500, "app2": 300], at: date)])
        }

        @Test func clearingWhileOffLeavesNothing() async throws {
            try repository.append(example("item"), at: date)
            let manager = manager()
            manager.apply(enabled: false, readsOtherApps: false)
            #expect(!manager.summary.isEmpty)
            manager.clear()
            await manager.flush()
            #expect(repository.isEmpty)
            #expect(manager.summary.isEmpty)
        }

        @Test func aMeetingAboutToStartOutranksTheOneUnderway() {
            func meeting(
                _ start: TimeInterval, _ length: TimeInterval, declined: Bool = false
            ) -> MeetingEvent {
                MeetingEvent(
                    id: "\(start)", title: "", start: date.addingTimeInterval(start),
                    end: date.addingTimeInterval(start + length), isAllDay: false, isDeclined: declined,
                    calendarID: "", calendarName: "", calendarColor: nil, calendarItemID: "", link: nil)
            }
            let underway = meeting(-600, 3_600)
            #expect(HabitMomentMonitor.meeting(in: [], at: date) == .none)
            #expect(HabitMomentMonitor.meeting(in: [underway], at: date) == .underway)
            #expect(HabitMomentMonitor.meeting(in: [underway, meeting(300, 60)], at: date) == .soon)
            #expect(HabitMomentMonitor.meeting(in: [meeting(-2_000, 1_700)], at: date) == .ended)
            #expect(HabitMomentMonitor.meeting(in: [meeting(-9_000, 1_700)], at: date) == .none)
            #expect(HabitMomentMonitor.meeting(in: [meeting(300, 60, declined: true)], at: date) == .none)
        }

        private static let mornings: [HabitRecord] = {
            var history = HabitHistory(seed: 3)
            for day in 0..<20 {
                history.open("claude", on: day, minute: 540)
                history.open("claude", on: day, minute: 545)
                for hour in 11..<18 {
                    let item = history.anyApp()
                    history.open(item, on: day, minute: hour * 60)
                }
            }
            return history.records
        }()
    }
}
