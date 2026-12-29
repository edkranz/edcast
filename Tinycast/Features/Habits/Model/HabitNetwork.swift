import Foundation

/// A small neural network that corrects the counting model where combinations matter.
///
/// It starts as no correction at all, trains on past launches, and is kept only if it predicts later
/// launches it never saw better than the plain model does.
struct HabitNetwork: Sendable {
    /// Fewer than this and it memorizes instead of learning.
    static let minimumLaunches = 1_500
    private static let hidden = 16
    private static let outputLimit = 32
    private static let vocabulary = 24
    private static let epochs = 24
    private static let patience = 4
    private static let learningRate: Float = 0.03
    private static let weightDecay: Float = 1e-4
    private static let validationShare = 0.2
    /// It must cut the surprise (cross-entropy) by this much, so noise alone rarely passes.
    private static let requiredGain = 0.01

    /// One past launch: what the network sees, what the model scored, and what was opened.
    private struct Sample {
        let inputs: [(index: Int, value: Float)]
        let scores: [Float]
        /// Everything outside the network's outputs, folded into one log score it cannot move.
        let rest: Float
        /// Nil when what was opened is outside the outputs.
        let target: Int?
    }

    private struct Encoder: Sendable {
        let apps: [String: Int]
        let launches: [String: Int]
        let displays: [String: Int]
        let audio: [String: Int]

        /// Sizes of each block below, in order.
        var width: Int {
            4 + 7 + 2 * apps.count + launches.count + 3 + displays.count + audio.count + 4
                + HabitMoment.Copied.allCases.count
        }

        func inputs(of moment: HabitMoment) -> [(index: Int, value: Float)] {
            let angle = Float(moment.minute) / 1_440 * 2 * .pi
            var inputs: [(index: Int, value: Float)] = [
                (0, sin(angle)), (1, cos(angle)), (2, sin(2 * angle)), (3, cos(2 * angle))
            ]
            var base = 4
            inputs.append((base + min(6, max(0, moment.weekday)), 1))
            base += 7
            if let index = moment.front.flatMap({ apps[$0] }) { inputs.append((base + index, 1)) }
            base += apps.count
            if let index = moment.recent.first.flatMap({ apps[$0] }) { inputs.append((base + index, 1)) }
            base += apps.count
            if let index = moment.lastLaunch.flatMap({ launches[$0] }) { inputs.append((base + index, 1)) }
            base += launches.count
            if let minutes = moment.minutesSinceWake {
                inputs.append((base + (minutes < 10 ? 0 : minutes < 60 ? 1 : 2), 1))
            }
            base += 3
            if let index = moment.displays.flatMap({ displays[$0] }) { inputs.append((base + index, 1)) }
            base += displays.count
            if let index = moment.audio.flatMap({ audio[$0] }) { inputs.append((base + index, 1)) }
            base += audio.count
            switch moment.meeting {
            case .some(.none): inputs.append((base, 1))
            case .soon: inputs.append((base + 1, 1))
            case .underway: inputs.append((base + 2, 1))
            case .ended: inputs.append((base + 3, 1))
            case nil: break
            }
            base += 4
            if let index = moment.copied.flatMap(HabitMoment.Copied.allCases.firstIndex(of:)) {
                inputs.append((base + index, 1))
            }
            return inputs
        }
    }

    private let encoder: Encoder
    private let outputs: [String]
    private var inputWeights: [Float]
    private var hiddenBias: [Float]
    /// Zero until trained, so an untrained network changes nothing.
    private var outputWeights: [Float]
    private var outputBias: [Float]

    private init(encoder: Encoder, outputs: [String]) {
        self.encoder = encoder
        self.outputs = outputs
        // Seeded, so the same history always trains the same network.
        var random = SplitMix64(state: 7)
        let limit = 1 / Float(Self.hidden).squareRoot()
        inputWeights = (0..<encoder.width * Self.hidden).map { _ in
            Float.random(in: -limit...limit, using: &random)
        }
        hiddenBias = [Float](repeating: 0, count: Self.hidden)
        outputWeights = [Float](repeating: 0, count: Self.hidden * outputs.count)
        outputBias = [Float](repeating: 0, count: outputs.count)
    }

    func corrections(in moment: HabitMoment) -> [String: Double] {
        let values = forward(encoder.inputs(of: moment)).output
        return Dictionary(uniqueKeysWithValues: zip(outputs, values.map(Double.init)))
    }

    // MARK: - Training

    /// Nil unless it beats the plain model on the last fifth of the launches.
    static func trained(on records: [HabitRecord]) -> HabitNetwork? {
        let launches = records.compactMap { record -> HabitExample? in
            guard case .opened(let example) = record, example.source == .launch else { return nil }
            return example
        }
        guard launches.count >= minimumLaunches else { return nil }
        let split = Int(Double(launches.count) * (1 - validationShare))
        // Chosen from the training part alone: the rest has to stay unseen.
        let training = launches.prefix(split)
        let outputs = common(training.map(\.item), limit: outputLimit)
        guard outputs.count > 1 else { return nil }
        let encoder = Encoder(
            apps: indexed(common(training.compactMap(\.moment.front), limit: vocabulary)),
            launches: indexed(common(training.compactMap(\.moment.lastLaunch), limit: vocabulary)),
            displays: indexed(common(training.compactMap(\.moment.displays), limit: 6)),
            audio: indexed(common(training.compactMap(\.moment.audio), limit: 6)))
        let samples = samples(from: records, encoder: encoder, outputs: outputs)
        guard !Task.isCancelled, samples.count == launches.count else { return nil }

        var network = HabitNetwork(encoder: encoder, outputs: outputs)
        let past = Array(samples[..<split])
        let unseen = Array(samples[split...])
        // Stops on the end of the past, never on the unseen part, which would leak the answer.
        let stopping = Array(past.suffix(past.count / 8))
        let fitting = Array(past.dropLast(past.count / 8))
        network.train(on: fitting, stoppingOn: stopping)
        guard !Task.isCancelled else { return nil }
        let plain = HabitNetwork(encoder: encoder, outputs: outputs)
        let before = plain.surprise(on: unseen)
        let after = network.surprise(on: unseen)
        guard after.loss < before.loss * (1 - requiredGain), after.hits >= before.hits else { return nil }
        return network
    }

    private static func samples(
        from records: [HabitRecord], encoder: Encoder, outputs: [String]
    ) -> [Sample] {
        var model = HabitModel()
        let positions = indexed(outputs)
        var samples: [Sample] = []
        for record in records {
            if Task.isCancelled { return [] }
            switch record {
            case .seed(let scores, _): model.apply(scores)
            case .forgot(let item): model.forget(item)
            case .opened(let example):
                if example.source == .launch {
                    let candidates = model.known.union(outputs).subtracting(
                        [example.moment.front].compactMap { $0 })
                    // Scored before it is learned, as it would have been at the time.
                    var scores = [Float](repeating: -30, count: outputs.count)
                    var rest = 0.0
                    for score in model.scores(
                        for: Array(candidates), in: example.moment, at: example.at)
                    {
                        if let position = positions[score.item] {
                            scores[position] = Float(log(max(score.probability, 1e-12)))
                        } else {
                            rest += score.probability
                        }
                    }
                    samples.append(
                        Sample(
                            inputs: encoder.inputs(of: example.moment), scores: scores,
                            rest: Float(log(max(rest, 1e-12))), target: positions[example.item]))
                }
                model.learn(example)
            }
        }
        return samples
    }

    private mutating func train(on samples: [Sample], stoppingOn held: [Sample]) {
        var best = self
        var bestLoss = surprise(on: held).loss
        var waited = 0
        var order = Array(samples.indices)
        var random = SplitMix64(state: 11)
        for epoch in 0..<Self.epochs {
            guard !Task.isCancelled else { return }
            order.shuffle(using: &random)
            let rate = Self.learningRate / (1 + Float(epoch) * 0.15)
            for index in order { step(samples[index], rate: rate) }
            let loss = surprise(on: held).loss
            if loss < bestLoss {
                (best, bestLoss, waited) = (self, loss, 0)
            } else {
                waited += 1
                if waited >= Self.patience { break }
            }
        }
        self = best
    }

    private mutating func step(_ sample: Sample, rate: Float) {
        let (activation, output) = forward(sample.inputs)
        let probabilities = Self.probabilities(sample, output).items
        var errors = [Float](repeating: 0, count: Self.hidden)
        for position in outputs.indices {
            let error = probabilities[position] - (position == sample.target ? 1 : 0)
            for unit in 0..<Self.hidden {
                let index = position * Self.hidden + unit
                errors[unit] += error * outputWeights[index]
                let gradient: Float = error * activation[unit]
                let decay: Float = Self.weightDecay * outputWeights[index]
                outputWeights[index] -= rate * (gradient + decay)
            }
            outputBias[position] -= rate * error
        }
        for unit in 0..<Self.hidden {
            let error = errors[unit] * (1 - activation[unit] * activation[unit])
            for input in sample.inputs {
                let index = input.index * Self.hidden + unit
                let gradient: Float = error * input.value
                let decay: Float = Self.weightDecay * inputWeights[index]
                inputWeights[index] -= rate * (gradient + decay)
            }
            hiddenBias[unit] -= rate * error
        }
    }

    private func forward(
        _ inputs: [(index: Int, value: Float)]
    ) -> (hidden: [Float], output: [Float]) {
        var activation = hiddenBias
        for input in inputs {
            for unit in 0..<Self.hidden {
                activation[unit] += inputWeights[input.index * Self.hidden + unit] * input.value
            }
        }
        for unit in 0..<Self.hidden { activation[unit] = tanh(activation[unit]) }
        var output = outputBias
        for position in outputs.indices {
            for unit in 0..<Self.hidden {
                output[position] += outputWeights[position * Self.hidden + unit] * activation[unit]
            }
        }
        return (activation, output)
    }

    private static func probabilities(
        _ sample: Sample, _ output: [Float]
    ) -> (items: [Float], rest: Float) {
        let scores = zip(sample.scores, output).map(+)
        let top = max(scores.max() ?? 0, sample.rest)
        let raw = scores.map { exp($0 - top) }
        let rest = exp(sample.rest - top)
        let total = raw.reduce(rest, +)
        return (raw.map { $0 / total }, rest / total)
    }

    private func surprise(on samples: [Sample]) -> (loss: Double, hits: Int) {
        var loss = 0.0
        var hits = 0
        for sample in samples {
            let (items, rest) = Self.probabilities(sample, forward(sample.inputs).output)
            guard let target = sample.target else {
                loss -= Double(log(max(rest, 1e-9)))
                continue
            }
            loss -= Double(log(max(items[target], 1e-9)))
            if items.count(where: { $0 > items[target] }) < HabitLearner.pickCount { hits += 1 }
        }
        return (loss / Double(max(samples.count, 1)), hits)
    }

    private static func common(_ values: [String], limit: Int) -> [String] {
        let counts: [String: Int] = values.reduce(into: [:]) { $0[$1, default: 0] += 1 }
        let ordered = counts.sorted { first, second in
            first.value == second.value ? first.key < second.key : first.value > second.value
        }
        return ordered.prefix(limit).map(\.key)
    }

    private static func indexed(_ values: [String]) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: values.enumerated().map { ($1, $0) })
    }
}

private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
