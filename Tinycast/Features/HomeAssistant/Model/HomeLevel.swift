import Foundation

/// The one number of an entity that ← and → turn: brightness, a target temperature, a volume.
struct HomeLevel: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case brightness, position, speed, volume, temperature, humidity, number
    }

    let kind: Kind
    /// Nil while the entity is off and so reports none.
    let value: Double?
    let range: ClosedRange<Double>
    let step: Double

    var isPercentage: Bool {
        switch kind {
        case .brightness, .position, .speed, .volume, .humidity: true
        case .temperature, .number: false
        }
    }

    /// One press of an arrow, kept on the entity's own steps and inside its range.
    func stepped(_ direction: Int) -> Double {
        let start = value ?? range.lowerBound
        let next = ((start / step).rounded(.toNearestOrAwayFromZero) + Double(direction)) * step
        return clamped(next)
    }

    func clamped(_ value: Double) -> Double { min(max(value, range.lowerBound), range.upperBound) }

    init(kind: Kind, value: Double?, range: ClosedRange<Double>, step: Double) {
        self.kind = kind
        self.value = value
        self.range = range
        self.step = step
    }

    init?(_ entity: HomeEntity) {
        guard entity.isAvailable else { return nil }
        let attributes = entity.attributes
        func number(_ key: String) -> Double? { attributes[key]?.doubleValue }
        let isOn = entity.state != "off"
        switch entity.kind {
        case .light:
            guard entity.isDimmable else { return nil }
            let value = isOn ? number("brightness").map { ($0 / 255 * 100).rounded() } : 0
            self.init(kind: .brightness, value: value, range: 0...100, step: 10)
        case .cover, .valve:
            guard let position = number("current_position"), entity.supports(4) else { return nil }
            self.init(kind: .position, value: position, range: 0...100, step: 10)
        case .fan:
            guard entity.supports(1) else { return nil }
            let step = number("percentage_step").map { max($0, 1) } ?? 10
            self.init(kind: .speed, value: isOn ? number("percentage") : 0, range: 0...100, step: step)
        case .mediaPlayer:
            guard let volume = number("volume_level"), entity.supports(4) else { return nil }
            self.init(kind: .volume, value: (volume * 100).rounded(), range: 0...100, step: 5)
        case .climate, .waterHeater:
            // A range of two targets has no single number to turn.
            guard let target = number("temperature") else { return nil }
            let low = number("min_temp") ?? 7
            let high = number("max_temp") ?? 35
            guard low < high else { return nil }
            let step = number("target_temp_step") ?? 0.5
            self.init(kind: .temperature, value: target, range: low...high, step: step > 0 ? step : 0.5)
        case .humidifier:
            guard let target = number("humidity") else { return nil }
            let low = number("min_humidity") ?? 0
            let high = number("max_humidity") ?? 100
            guard low < high else { return nil }
            self.init(kind: .humidity, value: target, range: low...high, step: 5)
        case .number, .inputNumber:
            guard let low = number("min"), let high = number("max"), low < high else { return nil }
            let step = number("step") ?? 1
            self.init(
                kind: .number, value: Double(entity.state), range: low...high, step: step > 0 ? step : 1)
        default:
            return nil
        }
    }
}

extension HomeEntity {
    /// A bit of `supported_features`, whose meaning each domain defines for itself.
    func supports(_ feature: Int) -> Bool {
        (attributes["supported_features"]?.intValue ?? 0) & feature != 0
    }

    private var colorModes: Set<String> {
        Set((attributes["supported_color_modes"]?.arrayValue ?? []).compactMap(\.stringValue))
    }

    var isDimmable: Bool { !colorModes.subtracting(["onoff", "unknown"]).isEmpty }
    var takesWhites: Bool { colorModes.contains("color_temp") }
    var takesColors: Bool { !colorModes.isDisjoint(with: ["hs", "xy", "rgb", "rgbw", "rgbww"]) }

    /// What it can be set to: a thermostat's modes, or a dropdown's choices.
    var options: [String] {
        let key =
            switch kind {
            case .climate: "hvac_modes"
            case .select, .inputSelect: "options"
            default: ""
            }
        return (attributes[key]?.arrayValue ?? []).compactMap(\.stringValue)
    }
}
