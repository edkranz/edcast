import CoreGraphics
import Foundation

/// Where each point of the launcher sits partway through an animation, in top-left coordinates.
struct PaletteWarp {
    let animation: PaletteAnimation
    let frame: CGRect
    let screen: CGRect

    /// `u` and `v` run 0–1 from the window's top left; `progress` runs from hidden to in place.
    func point(u: Double, v: Double, progress: Double) -> CGPoint {
        let t = min(max(progress, 0), 1)
        guard t < 1 else { return rest(u, v) }
        switch animation {
        case .system, .none, .fade, .surprise: return rest(u, v)
        case .pop: return scaled(u, v, 0.7 + 0.3 * settle(t, decay: 5, frequency: 10))
        case .genie: return genie(u, v, t)
        case .swirl: return swirl(u, v, t)
        case .jelly: return jelly(u, v, t)
        case .bounce: return bounce(u, v, t)
        case .unfold: return unfold(u, v, t)
        case .twist: return twist(u, v, t)
        case .wave: return wave(u, v, t)
        case .television: return television(u, v, t)
        }
    }

    func opacity(progress: Double) -> Double {
        let t = min(max(progress, 0), 1)
        switch animation {
        case .system, .none, .surprise: return 1
        case .fade: return easeOut(t)
        case .genie: return min(1, t * 8)
        case .television: return min(1, t * 12)
        case .pop, .swirl, .jelly, .bounce, .unfold, .twist, .wave: return min(1, t * 4)
        }
    }

    // MARK: - Shapes

    /// Rows nearest the bottom of the display pinch and go first, so the window pours out of it.
    private func genie(_ u: Double, _ v: Double, _ t: Double) -> CGPoint {
        let away = 1 - smooth(t)
        let pinch = smooth(away / 0.5)
        let slide = smooth((away - 0.15) / 0.85)
        let bottom = screen.maxY
        let travel = max(bottom - frame.minY, 1)
        let y = min(frame.minY + v * frame.height + slide * travel, bottom)
        let neck = pinch * smooth((y - frame.minY) / travel)
        let spout = screen.midX + (u - 0.5) * 24
        return CGPoint(x: mix(frame.minX + u * frame.width, spout, neck), y: y)
    }

    /// The middle turns further than the edges, so it winds up rather than simply rotating.
    private func swirl(_ u: Double, _ v: Double, _ t: Double) -> CGPoint {
        let eased = easeOut(t)
        let x = (u - 0.5) * frame.width
        let y = (v - 0.5) * frame.height
        let reach = hypot(x, y) / hypot(frame.width / 2, frame.height / 2)
        let angle = (1 - eased) * 2 * .pi * (1.35 - reach)
        return CGPoint(
            x: frame.midX + (x * cos(angle) - y * sin(angle)) * eased,
            y: frame.midY + (x * sin(angle) + y * cos(angle)) * eased)
    }

    /// Width and height spring out of step and the sides bulge, as if the window were soft.
    private func jelly(_ u: Double, _ v: Double, _ t: Double) -> CGPoint {
        let wide = 0.2 + 0.8 * settle(t, decay: 4, frequency: 17)
        let tall = 0.2 + 0.8 * settle(t, decay: 4, frequency: 13)
        let wobble = (1 - t) * exp(-2.5 * t)
        let bulge = wobble * sin(21 * t) * 0.1
        let sway = wobble * sin(2 * .pi * v + 19 * t) * 0.03
        let x = (u - 0.5) * (wide + bulge * sin(.pi * v)) + sway
        let y = (v - 0.5) * (tall - bulge * sin(.pi * u))
        return CGPoint(x: frame.midX + x * frame.width, y: frame.midY + y * frame.height)
    }

    /// Falls from above the display and squashes against its resting place at each landing.
    private func bounce(_ u: Double, _ v: Double, _ t: Double) -> CGPoint {
        let drop = (1 - bounced(t)) * (frame.maxY - screen.minY)
        let landings = [(0.364, 0.2), (0.727, 0.09), (0.909, 0.04)]
        let squash =
            (1 - t)
            * landings.reduce(0) { $0 + $1.1 * exp(-pow((t - $1.0) / 0.05, 2)) }
        return CGPoint(
            x: frame.midX + (u - 0.5) * frame.width * (1 + squash * 0.6),
            y: frame.maxY - (1 - v) * frame.height * (1 - squash) - drop)
    }

    /// Opens downward from the top edge in creased panels, like a map.
    private func unfold(_ u: Double, _ v: Double, _ t: Double) -> CGPoint {
        let open = settle(t, decay: 6, frequency: 7)
        let crease = abs((v * 2).truncatingRemainder(dividingBy: 1) - 0.5) * 2
        let depth = (1 - open) * 0.16 * (1 - crease)
        return CGPoint(
            x: frame.midX + (u - 0.5) * frame.width * (1 - depth),
            y: frame.minY + v * frame.height * open)
    }

    /// Top and bottom turn opposite ways, like wringing a cloth, then spring straight.
    private func twist(_ u: Double, _ v: Double, _ t: Double) -> CGPoint {
        let size = 0.55 + 0.45 * easeOut(t / 0.6)
        // Any steeper and a row's end crosses the one beside it, which tears the window.
        let steepest = 1.7 * frame.height / frame.width
        let angle = (settle(t, decay: 3, frequency: 11) - 1) * steepest * (v - 0.5)
        let x = (u - 0.5) * frame.width * size
        return CGPoint(
            x: frame.midX + x * cos(angle),
            y: frame.midY + (v - 0.5) * frame.height * size + x * sin(angle))
    }

    private func wave(_ u: Double, _ v: Double, _ t: Double) -> CGPoint {
        let away = pow(1 - t, 2)
        let ripple = sin(3 * .pi * u - 11 * t) * 60
        return CGPoint(
            x: frame.minX + u * frame.width + away * sin(2 * .pi * v + 9 * t) * 18,
            y: frame.minY + v * frame.height + away * (ripple + 90))
    }

    /// A bright line first, then the picture opens out of it.
    private func television(_ u: Double, _ v: Double, _ t: Double) -> CGPoint {
        let line = 0.008
        let wide = easeOut(t / 0.4)
        let tall = line + (1 - line) * settle((t - 0.35) / 0.65, decay: 6, frequency: 8)
        return CGPoint(
            x: frame.midX + (u - 0.5) * frame.width * wide,
            y: frame.midY + (v - 0.5) * frame.height * max(tall, line))
    }

    // MARK: - Curves

    private func rest(_ u: Double, _ v: Double) -> CGPoint {
        CGPoint(x: frame.minX + u * frame.width, y: frame.minY + v * frame.height)
    }

    private func scaled(_ u: Double, _ v: Double, _ scale: Double) -> CGPoint {
        CGPoint(
            x: frame.midX + (u - 0.5) * frame.width * scale,
            y: frame.midY + (v - 0.5) * frame.height * scale)
    }

    /// A spring that lands exactly on 1, so the last frame needs no correction.
    private func settle(_ t: Double, decay: Double, frequency: Double) -> Double {
        let t = min(max(t, 0), 1)
        return 1 - (1 - t) * exp(-decay * t) * cos(frequency * t)
    }

    private func bounced(_ t: Double) -> Double {
        let n = 7.5625
        switch t {
        case ..<(1 / 2.75): return n * t * t
        case ..<(2 / 2.75): return n * pow(t - 1.5 / 2.75, 2) + 0.75
        case ..<(2.5 / 2.75): return n * pow(t - 2.25 / 2.75, 2) + 0.9375
        default: return n * pow(t - 2.625 / 2.75, 2) + 0.984375
        }
    }

    private func easeOut(_ t: Double) -> Double { 1 - pow(1 - min(max(t, 0), 1), 3) }

    private func smooth(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        return t * t * (3 - 2 * t)
    }

    private func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
}
