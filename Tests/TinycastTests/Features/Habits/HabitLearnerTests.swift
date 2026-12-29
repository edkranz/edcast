import Foundation
import Testing

@testable import Tinycast

extension HabitsSuite {
    @Suite("Habit learner")
    struct HabitLearnerTests {
        private static let apps = (0..<20).map { "app\($0)" } + ["claude", "mail"]

        /// Mornings start with Claude; the rest is whatever.
        private static func mornings(days: Int) -> HabitHistory {
            var history = HabitHistory(seed: 7)
            for day in 0..<days {
                for minute in [540, 545] { history.open("claude", on: day, minute: minute) }
                for hour in 11..<21 {
                    let item = history.anyApp()
                    history.open(item, on: day, minute: hour * 60)
                }
            }
            return history
        }

        @Test func aHabitIsPredictedAtItsTimeAndNotAtOthers() {
            let history = Self.mornings(days: 30)
            let learner = history.learner()
            #expect(learner.isProven)
            #expect(learner.tally.modelRate > learner.tally.usualRate)

            let morning = HabitMoment(minute: 542, weekday: 1, isWeekend: false)
            let picks = learner.picks(from: Self.apps, in: morning, at: history.end)
            #expect(picks.count == HabitLearner.pickCount)
            #expect(picks.first?.item == "claude")
            #expect(picks.first?.reason != nil)

            let evening = HabitMoment(minute: 1_080, weekday: 1, isWeekend: false)
            #expect(learner.picks(from: Self.apps, in: evening, at: history.end).first?.item != "claude")
        }

        @Test func nothingShowsUntilThereIsEnoughToJudge() {
            let history = Self.mornings(days: 2)
            let learner = history.learner()
            #expect(!learner.isProven)
            let morning = HabitMoment(minute: 542, weekday: 1, isWeekend: false)
            #expect(learner.picks(from: Self.apps, in: morning, at: history.end).isEmpty)
        }

        /// Nothing says what a signal means: each has to be learned from the launches alone.
        private static func taught(_ signal: NewSignal) -> HabitHistory {
            var history = HabitHistory(seed: 11)
            for day in 0..<25 {
                for slot in 0..<12 {
                    let isOn = history.unit() < 0.2
                    let item = isOn && history.unit() < 0.8 ? "claude" : history.anyApp()
                    history.open(item, on: day, minute: 540 + slot * 50) { signal.set(isOn, in: &$0) }
                }
            }
            return history
        }

        enum NewSignal: CaseIterable {
            case copied, unread, lastLaunch, meetingEnded, audio

            func set(_ isOn: Bool, in moment: inout HabitMoment) {
                switch self {
                case .copied: moment.copied = isOn ? .link : HabitMoment.Copied.none
                case .unread: moment.unread = isOn ? ["claude"] : []
                case .lastLaunch: moment.lastLaunch = isOn ? "app5" : "app6"
                case .meetingEnded: moment.meeting = isOn ? .ended : HabitMoment.Meeting.none
                case .audio: moment.audio = isOn ? "Headphones" : "Speakers"
                }
            }

            var reason: HabitModel.Signal {
                switch self {
                case .copied: .copied
                case .unread: .unread
                case .lastLaunch: .lastLaunch
                case .meetingEnded: .meeting
                case .audio: .audio
                }
            }
        }

        @Test(arguments: NewSignal.allCases)
        func eachSignalIsLearnedFromLaunchesAlone(signal: NewSignal) {
            let history = Self.taught(signal)
            let learner = history.learner()
            #expect(learner.isProven)
            var moment = HabitMoment(minute: 700, weekday: 1, isWeekend: false)
            signal.set(true, in: &moment)
            let on = learner.picks(from: Self.apps, in: moment, at: history.end)
            #expect(on.first == HabitLearner.Pick(item: "claude", reason: signal.reason))
            signal.set(false, in: &moment)
            #expect(learner.picks(from: Self.apps, in: moment, at: history.end).first?.item != "claude")
        }

        @Test func aBadgeCountsForAnAppThatNeverHadOne() {
            var history = HabitHistory(seed: 5)
            for day in 0..<25 {
                for slot in 0..<12 {
                    let badged = "app\(3 + (day + slot) % 6)"
                    let item = history.unit() < 0.5 ? badged : history.anyApp()
                    history.open(item, on: day, minute: 540 + slot * 50) { $0.unread = [badged] }
                }
            }
            let model = history.learner().model
            var moment = HabitMoment(minute: 700, weekday: 1, isWeekend: false)
            func probability(_ item: String) -> Double {
                model.scores(for: Self.apps, in: moment, at: history.end)
                    .first { $0.item == item }?.probability ?? 0
            }
            moment.unread = []
            let without = probability("app12")
            moment.unread = ["app12"]
            #expect(probability("app12") > without * 1.5)
        }

        @Test func theAppInFrontIsNeverOffered() {
            let history = Self.mornings(days: 30)
            let morning = HabitMoment(minute: 542, weekday: 1, isWeekend: false, front: "claude")
            let picks = history.learner().picks(from: Self.apps, in: morning, at: history.end)
            #expect(!picks.contains { $0.item == "claude" })
        }

        @Test func onlyWhatTheLauncherMayShowIsOffered() {
            let history = Self.mornings(days: 30)
            let morning = HabitMoment(minute: 542, weekday: 1, isWeekend: false)
            let picks = history.learner().picks(from: ["app3", "app4"], in: morning, at: history.end)
            #expect(Set(picks.map(\.item)) == ["app3", "app4"])
        }

        @Test func forgettingAnItemDropsItsHabit() {
            let history = Self.mornings(days: 30)
            var learner = history.learner()
            learner.apply(.forgot("claude"))
            #expect(!learner.model.known.contains("claude"))
            let morning = HabitMoment(minute: 542, weekday: 1, isWeekend: false)
            #expect(learner.picks(from: Self.apps, in: morning, at: history.end).first?.item != "claude")
        }

        @Test func aSeedAloneShowsNothing() {
            var learner = HabitLearner()
            learner.apply(.seed(["app5": 900, "app6": 300], at: HabitHistory.start))
            let moment = HabitMoment(minute: 600, weekday: 1, isWeekend: false)
            #expect(learner.picks(from: Self.apps, in: moment, at: HabitHistory.start).isEmpty)
            #expect(learner.model.known == ["app5", "app6"])
        }

        /// Two apps whose turn is told only by the weekday and the half of the day together.
        private static func combination(days: Int, isReal: Bool) -> HabitHistory {
            var history = HabitHistory(seed: 21)
            for day in 0..<days {
                for slot in 0..<20 {
                    let minute = 480 + slot * 36
                    let turn = (day % 7).isMultiple(of: 2) != (minute < 840)
                    let item = isReal && history.unit() < 0.8 ? (turn ? "app20" : "app21") : history.anyApp()
                    history.open(item, on: day, minute: minute)
                }
            }
            return history
        }

        @Test func theNetworkIsKeptOnlyWhenItBeatsTheModelOnUnseenLaunches() {
            let real = Self.combination(days: 80, isReal: true)
            let noise = Self.combination(days: 80, isReal: false)
            #expect(HabitNetwork.trained(on: real.records) != nil)
            #expect(HabitNetwork.trained(on: noise.records) == nil)
        }

        @Test func theNetworkWaitsForEnoughLaunches() {
            let short = Self.combination(days: 40, isReal: true)
            #expect(short.records.count < HabitNetwork.minimumLaunches)
            #expect(HabitNetwork.trained(on: short.records) == nil)
        }
    }
}
