import Foundation

/// How the launcher arrives or leaves. `PaletteWarp` draws every case but the first three.
enum PaletteAnimation: String, CaseIterable, Identifiable, Sendable {
    case system
    case none
    case fade
    case pop
    case genie
    case swirl
    case jelly
    case bounce
    case unfold
    case twist
    case wave
    case television
    case surprise

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .none: String(localized: "None")
        case .fade: String(localized: "Fade")
        case .pop: String(localized: "Pop")
        case .genie: String(localized: "Genie")
        case .swirl: String(localized: "Swirl")
        case .jelly: String(localized: "Jelly")
        case .bounce: String(localized: "Bounce")
        case .unfold: String(localized: "Unfold")
        case .twist: String(localized: "Twist")
        case .wave: String(localized: "Wave")
        case .television: String(localized: "Old TV")
        case .surprise: String(localized: "Surprise Me")
        }
    }

    /// At 100% speed. Elastic ones run longer, since most of their time is spent settling.
    var duration: TimeInterval {
        switch self {
        case .system, .none, .surprise: 0
        case .fade: 0.2
        case .pop: 0.38
        case .genie: 0.5
        case .swirl: 0.55
        case .jelly: 0.85
        case .bounce: 0.75
        case .unfold: 0.5
        case .twist: 0.65
        case .wave: 0.6
        case .television: 0.45
        }
    }

    /// The ones a surprise picks from, and the ones Reduce Motion turns into a fade.
    var bendsTheWindow: Bool {
        switch self {
        case .system, .none, .fade, .surprise: false
        case .pop, .genie, .swirl, .jelly, .bounce, .unfold, .twist, .wave, .television: true
        }
    }

    /// Springs sit almost still for their last stretch, which is where leaving would begin.
    private var settlesSlowly: Bool {
        switch self {
        case .pop, .jelly, .bounce, .unfold, .twist, .television: true
        case .system, .none, .fade, .genie, .swirl, .wave, .surprise: false
        }
    }

    /// How far from hidden the launcher is, `elapsed` being the share of its exit already played.
    func progress(leavingAt elapsed: Double) -> Double {
        let left = 1 - min(max(elapsed, 0), 1)
        return settlesSlowly ? left * left : left
    }

    /// The inverse, so an exit that interrupts an arrival picks up where that had got to.
    func elapsed(leavingFrom progress: Double) -> Double {
        let left = min(max(progress, 0), 1)
        return 1 - (settlesSlowly ? left.squareRoot() : left)
    }

    static let bending = allCases.filter(\.bendsTheWindow)

    /// What actually runs this time; `pick` is injected so a suite can choose.
    func resolved(
        reduceMotion: Bool, pick: ([PaletteAnimation]) -> PaletteAnimation?
    ) -> PaletteAnimation {
        let animation = self == .surprise ? pick(Self.bending) ?? .pop : self
        return reduceMotion && animation.bendsTheWindow ? .fade : animation
    }
}

enum PaletteAnimationSpeed {
    static let standard = 100
    static let range = 25...300

    static func clamp(_ percent: Int?) -> Int {
        guard let percent else { return standard }
        return min(max(percent, range.lowerBound), range.upperBound)
    }

    static func duration(of animation: PaletteAnimation, at percent: Int) -> TimeInterval {
        animation.duration * Double(standard) / Double(clamp(percent))
    }
}
