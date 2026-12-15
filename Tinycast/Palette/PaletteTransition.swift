import AppKit
import QuartzCore

/// Plays the chosen animation over the launcher, which is live and typing from the first frame.
@MainActor
final class PaletteTransition: NSObject {
    private enum Direction { case appearing, disappearing }

    private struct Run {
        let window: NSWindow
        let animation: PaletteAnimation
        let direction: Direction
        let duration: TimeInterval
        /// Where an interrupted arrival had got to, so leaving starts from there.
        let start: Double
        var began: CFTimeInterval?
        var progress: Double
    }

    private let settings: AppSettings
    private var run: Run?
    private var displayLink: CADisplayLink?
    private var ghost: NSPanel?

    init(settings: AppSettings) {
        self.settings = settings
    }

    /// `order` puts the panel on screen and gives it the keyboard, whatever is drawn meanwhile.
    func appear(_ panel: NSPanel & AnimatedPanel, order: () -> Void) {
        cancel()
        let animation = resolved(settings.paletteAppearAnimation)
        guard let duration = customDuration(of: animation) else {
            follow(animation, on: panel)
            order()
            return
        }
        panel.animationBehavior = .none
        // Invisible until it is bent into its first frame, or the resting window would flash.
        panel.alphaValue = 0
        order()
        begin(
            Run(
                window: panel, animation: animation, direction: .appearing, duration: duration,
                start: 0, progress: 0))
    }

    /// A still of the panel leaves in its place, so focus and state move on at once.
    func disappear(_ panel: NSPanel & AnimatedPanel) {
        let reached = run.flatMap { $0.direction == .appearing ? $0.progress : nil } ?? 1
        cancel()
        let animation = resolved(settings.paletteDisappearAnimation)
        guard panel.isVisible, let duration = customDuration(of: animation),
            let ghost = Self.ghost(of: panel)
        else {
            follow(animation, on: panel)
            panel.orderOut(nil)
            return
        }
        ghost.orderFrontRegardless()
        panel.animationBehavior = .none
        panel.orderOut(nil)
        self.ghost = ghost
        begin(
            Run(
                window: ghost, animation: animation, direction: .disappearing, duration: duration,
                start: animation.elapsed(leavingFrom: reached), progress: reached))
    }

    // MARK: - Choosing

    private func resolved(_ animation: PaletteAnimation) -> PaletteAnimation {
        guard Motion.isEnabled else { return .none }
        let animation = animation.resolved(
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        ) { $0.randomElement() }
        return animation.bendsTheWindow && !WindowWarp.isAvailable ? .fade : animation
    }

    /// Nil for the two AppKit handles itself.
    private func customDuration(of animation: PaletteAnimation) -> TimeInterval? {
        let duration = PaletteAnimationSpeed.duration(
            of: animation, at: settings.paletteAnimationSpeed)
        return duration > 0 ? duration : nil
    }

    private func follow(_ animation: PaletteAnimation, on panel: NSPanel & AnimatedPanel) {
        if animation == .system { panel.followMotion() } else { panel.animationBehavior = .none }
    }

    // MARK: - Playing

    private func begin(_ run: Run) {
        self.run = run
        if run.direction == .appearing {
            draw(run)
        } else {
            // Unbent until its first tick: bent any sooner, a new window lands at twice its offset.
            run.window.alphaValue = run.progress < 1 ? 0 : 1
        }
        let link = run.window.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard var run else { return }
        // Timed from the first frame shown, so a slow first layout costs no part of the motion.
        guard let began = run.began else {
            self.run?.began = link.targetTimestamp
            return
        }
        let elapsed = min(run.start + (link.targetTimestamp - began) / run.duration, 1)
        run.progress = run.direction == .appearing ? elapsed : run.animation.progress(leavingAt: elapsed)
        self.run = run
        guard elapsed < 1 else { return cancel() }
        draw(run)
    }

    private func draw(_ run: Run) {
        let window = run.window
        // Read each frame: typing can grow the launcher while it is still arriving.
        let screen = window.screen ?? NSScreen.primary
        let warp = PaletteWarp(
            animation: run.animation, frame: WindowWarp.flipped(window.frame),
            screen: WindowWarp.flipped(screen?.frame ?? window.frame))
        if run.animation.bendsTheWindow {
            WindowWarp.apply(to: window) { warp.point(u: $0, v: $1, progress: run.progress) }
        }
        window.alphaValue = warp.opacity(progress: run.progress)
    }

    /// Leaves the panel exactly at rest, whether it finished or was interrupted.
    private func cancel() {
        displayLink?.invalidate()
        displayLink = nil
        if let run, run.direction == .appearing {
            WindowWarp.reset(run.window)
            run.window.alphaValue = 1
        }
        run = nil
        ghost?.orderOut(nil)
        ghost = nil
    }

    // MARK: - The still

    private typealias Capture =
        @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

    /// Gone from the SDK but not the system; a window may always picture itself without a grant.
    private static let capture: Capture? = dlsym(
        dlopen(nil, RTLD_LAZY), "CGWindowListCreateImage"
    ).map { unsafeBitCast($0, to: Capture.self) }

    private static func ghost(of panel: NSPanel) -> NSPanel? {
        let options = CGWindowImageOption([.boundsIgnoreFraming, .bestResolution]).rawValue
        guard panel.windowNumber > 0,
            let image = capture?(
                .null, CGWindowListOption.optionIncludingWindow.rawValue,
                UInt32(panel.windowNumber), options)?.takeRetainedValue()
        else { return nil }
        let ghost = NSPanel(
            contentRect: panel.frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        ghost.isReleasedWhenClosed = false
        ghost.isOpaque = false
        ghost.backgroundColor = .clear
        ghost.hasShadow = panel.hasShadow
        ghost.level = panel.level
        ghost.collectionBehavior = panel.collectionBehavior
        ghost.animationBehavior = .none
        ghost.ignoresMouseEvents = true
        let view = NSView(frame: CGRect(origin: .zero, size: panel.frame.size))
        view.wantsLayer = true
        view.layer?.contents = image
        view.layer?.contentsGravity = .resize
        ghost.contentView = view
        return ghost
    }
}
