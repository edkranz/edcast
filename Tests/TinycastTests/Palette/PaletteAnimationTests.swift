import CoreGraphics
import Testing

@testable import Tinycast

struct PaletteAnimationTests {
    private static let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private static let frame = CGRect(x: 381, y: 180, width: 750, height: 475)
    private static let steps = stride(from: 0.0, through: 1, by: 0.005).map { $0 }

    private static func warp(_ animation: PaletteAnimation) -> PaletteWarp {
        PaletteWarp(animation: animation, frame: frame, screen: screen)
    }

    // MARK: Choosing

    @Test func aSurpriseIsAlwaysOneThatBends() {
        var offered: [PaletteAnimation] = []
        let picked = PaletteAnimation.surprise.resolved(reduceMotion: false) { choices in
            offered = choices
            return choices.last
        }
        #expect(offered == PaletteAnimation.bending)
        #expect(picked == PaletteAnimation.bending.last)
    }

    @Test(arguments: PaletteAnimation.bending + [.surprise])
    func reduceMotionTurnsEveryMovementIntoAFade(_ animation: PaletteAnimation) {
        #expect(animation.resolved(reduceMotion: true, pick: \.first) == .fade)
    }

    @Test func reduceMotionLeavesTheStillOnesAlone() {
        for animation in [PaletteAnimation.system, .none, .fade] {
            #expect(animation.resolved(reduceMotion: true, pick: \.first) == animation)
        }
    }

    // MARK: Speed

    @Test func speedScalesTheDuration() {
        let standard = PaletteAnimation.jelly.duration
        #expect(PaletteAnimationSpeed.duration(of: .jelly, at: 100) == standard)
        #expect(PaletteAnimationSpeed.duration(of: .jelly, at: 200) == standard / 2)
        #expect(PaletteAnimationSpeed.duration(of: .jelly, at: 50) == standard * 2)
    }

    @Test func aSpeedOutsideTheRangeIsHeldAtItsEdge() {
        #expect(PaletteAnimationSpeed.clamp(nil) == PaletteAnimationSpeed.standard)
        #expect(PaletteAnimationSpeed.clamp(0) == PaletteAnimationSpeed.range.lowerBound)
        #expect(PaletteAnimationSpeed.clamp(9000) == PaletteAnimationSpeed.range.upperBound)
    }

    // MARK: Shapes

    @Test(arguments: PaletteAnimation.allCases)
    func everyAnimationEndsExactlyInPlace(_ animation: PaletteAnimation) {
        let warp = Self.warp(animation)
        #expect(warp.point(u: 0, v: 0, progress: 1) == Self.frame.origin)
        #expect(
            warp.point(u: 1, v: 1, progress: 1) == CGPoint(x: Self.frame.maxX, y: Self.frame.maxY))
        #expect(warp.opacity(progress: 1) == 1)
    }

    /// A jump reads as a dropped frame, which no duration or speed can hide.
    @Test(arguments: PaletteAnimation.bending)
    func noCornerEverJumps(_ animation: PaletteAnimation) {
        let warp = Self.warp(animation)
        for (u, v) in [(0.0, 0.0), (1, 0), (0, 1), (1, 1), (0.5, 0.5)] {
            let path = Self.steps.map { warp.point(u: u, v: v, progress: $0) }
            for (a, b) in zip(path, path.dropFirst()) {
                #expect(b.x.isFinite && b.y.isFinite)
                #expect(hypot(b.x - a.x, b.y - a.y) < 70)
            }
        }
    }

    @Test(arguments: PaletteAnimation.bending)
    func everyBendingAnimationStartsSomewhereElse(_ animation: PaletteAnimation) {
        let warp = Self.warp(animation)
        let start = warp.point(u: 0, v: 1, progress: 0)
        #expect(hypot(start.x - Self.frame.minX, start.y - Self.frame.maxY) > 10)
    }

    @Test(arguments: PaletteAnimation.allCases, [0, 0.3, 0.77, 1])
    func leavingPicksUpWhereAnArrivalStopped(_ animation: PaletteAnimation, _ reached: Double) {
        let elapsed = animation.elapsed(leavingFrom: reached)
        #expect(abs(animation.progress(leavingAt: elapsed) - reached) < 0.0001)
        #expect(animation.progress(leavingAt: 1) == 0)
    }

    // MARK: Corners

    @Test func cornersScaleFromTheStandardRadius() {
        #expect(PaletteCornerRadius.rounding(for: PaletteCornerRadius.standard) == 1)
        #expect(PaletteCornerRadius.rounding(for: 0) == 0)
        #expect(PaletteCornerRadius.clamp(nil) == PaletteCornerRadius.standard)
        #expect(PaletteCornerRadius.clamp(500) == PaletteCornerRadius.range.upperBound)
    }
}
