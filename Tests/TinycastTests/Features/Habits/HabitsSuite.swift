import Foundation
import Testing

@testable import Tinycast

@Suite("Habits")
struct HabitsSuite {}

/// A made-up month of use, the same on every run.
struct HabitHistory {
    private var state: UInt64
    private(set) var records: [HabitRecord] = []

    static let start = Date(timeIntervalSince1970: 1_750_000_000)

    init(seed: UInt64) { state = seed }

    mutating func unit() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 40) / Double(1 << 24)
    }

    /// Popular apps first, as real use is: nothing about the moment matters.
    mutating func anyApp() -> String { "app\(Int(20 * unit() * unit()))" }

    mutating func open(
        _ item: String, on day: Int, minute: Int, change: (inout HabitMoment) -> Void = { _ in }
    ) {
        var moment = HabitMoment(minute: minute, weekday: day % 7, isWeekend: day % 7 >= 5)
        change(&moment)
        records.append(
            .opened(
                HabitExample(
                    at: Self.start.addingTimeInterval(Double(day) * 86_400 + Double(minute) * 60),
                    source: .launch, item: item, moment: moment)))
    }

    func learner() -> HabitLearner {
        var learner = HabitLearner()
        records.forEach { learner.apply($0) }
        return learner
    }

    var end: Date {
        guard case .opened(let last)? = records.last else { return Self.start }
        return last.at.addingTimeInterval(60)
    }
}
