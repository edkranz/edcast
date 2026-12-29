import Foundation

/// The model with its report card: every launch is predicted first, then learned from.
struct HabitLearner: Sendable {
    struct Pick: Equatable, Sendable {
        let item: String
        /// Nil for a usual favorite, shown because nothing stood out.
        let reason: HabitModel.Signal?
    }

    /// How often the top two held what was opened, recent launches weighing most.
    struct Tally: Equatable, Sendable {
        private(set) var launches = 0
        private(set) var weight = 0.0
        private(set) var modelHits = 0.0
        private(set) var usualHits = 0.0

        var modelRate: Double { weight > 0 ? modelHits / weight : 0 }
        var usualRate: Double { weight > 0 ? usualHits / weight : 0 }

        mutating func add(model: Bool, usual: Bool) {
            launches += 1
            weight = weight * HabitLearner.tallyDecay + 1
            modelHits = modelHits * HabitLearner.tallyDecay + (model ? 1 : 0)
            usualHits = usualHits * HabitLearner.tallyDecay + (usual ? 1 : 0)
        }
    }

    static let pickCount = 2
    static let minimumLaunches = 40
    /// Below this the moment says too little, and the usual favorite is the better row.
    static let confidence = 0.12
    /// About the last two hundred launches decide whether predictions show.
    private static let tallyDecay = 0.995
    /// How much better than today's ranking it must be to start showing.
    private static let requiredGain = 1.05
    /// Once shown, predictions leave only when clearly worse, so the section doesn't flicker.
    private static let dismissal = 0.9

    private(set) var model = HabitModel()
    private(set) var tally = Tally()
    /// Everything chosen in the launcher, graded or not.
    private(set) var launchCount = 0
    private(set) var hasSwitches = false
    /// Whether predictions have earned their rows.
    private(set) var isProven = false
    /// Set only by a trial it won; nil leaves the plain model in charge.
    var network: HabitNetwork?
    /// `LauncherRankingStore`'s own decayed score, as anchors: today's ranking to beat.
    private var usual: [String: Date] = [:]

    mutating func apply(_ record: HabitRecord) {
        switch record {
        case .seed(let scores, let date):
            model.apply(scores)
            for (item, score) in scores where score > 1 {
                usual[item] = LauncherRankingStore.anchor(
                    visitedWith: score - LauncherRankingStore.visitWeight, at: date)
            }
        case .forgot(let item):
            model.forget(item)
            usual[item] = nil
        case .opened(let example):
            if example.source == .launch {
                launchCount += 1
                grade(example)
            } else {
                hasSwitches = true
            }
            model.learn(example)
            if example.source == .launch {
                let score = frecency(of: example.item, at: example.at)
                usual[example.item] = LauncherRankingStore.anchor(visitedWith: score, at: example.at)
            }
        }
    }

    private mutating func grade(_ example: HabitExample) {
        let candidates = model.known.filter { $0 != example.moment.front }.sorted()
        // A first launch is unknowable to either side, so it settles nothing.
        guard candidates.contains(example.item), candidates.count > Self.pickCount else { return }
        let predicted = scores(for: candidates, in: example.moment, at: example.at)
            .prefix(Self.pickCount).map(\.item)
        let expected = usualOrder(candidates, at: example.at).prefix(Self.pickCount)
        tally.add(model: predicted.contains(example.item), usual: expected.contains(example.item))
        guard tally.launches >= Self.minimumLaunches else { return }
        isProven = tally.modelHits >= tally.usualHits * (isProven ? Self.dismissal : Self.requiredGain)
    }

    // MARK: - Predicting

    /// The rows to offer, none before they are proven. `eligible` is what the launcher may show.
    func picks(from eligible: [String], in moment: HabitMoment, at date: Date) -> [Pick] {
        let candidates = eligible.filter { $0 != moment.front }
        guard isProven, candidates.count >= Self.pickCount else { return [] }
        let known = model.known
        // Always the same number of rows, so the list below never sits at a new height.
        var picks = scores(for: candidates.filter(known.contains), in: moment, at: date)
            .prefix(Self.pickCount)
            .filter { $0.probability >= Self.confidence }
            .map { Pick(item: $0.item, reason: $0.reason) }
        for item in usualOrder(candidates, at: date) where picks.count < Self.pickCount {
            guard !picks.contains(where: { $0.item == item }) else { continue }
            picks.append(Pick(item: item, reason: nil))
        }
        return picks
    }

    private func scores(
        for candidates: [String], in moment: HabitMoment, at date: Date
    ) -> [HabitModel.Score] {
        model.scores(
            for: candidates, in: moment, at: date, corrections: network?.corrections(in: moment) ?? [:])
    }

    /// Stable, so items never opened keep the order they came in.
    private func usualOrder(_ items: [String], at date: Date) -> [String] {
        items.enumerated()
            .map { (offset: $0.offset, item: $0.element, score: frecency(of: $0.element, at: date)) }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.offset < $1.offset }
            .map(\.item)
    }

    private func frecency(of item: String, at date: Date) -> Double {
        usual[item].map { LauncherRankingStore.frecency(anchor: $0, at: date) } ?? 1
    }
}
