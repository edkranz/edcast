import AppKit
// `@preconcurrency` downgrades AX diagnostics: the notification names are constant C globals.
@preconcurrency import ApplicationServices

/// Keeps the open website ready, so summoning the launcher never waits for the browser.
@MainActor
final class WebsiteMonitor {
    /// Long enough for a page to settle after the focus moves.
    private static let settle: Duration = .seconds(1)
    /// A window that never stops changing its title is still read only this often.
    private static let spacing: Duration = .seconds(3)
    private static let changes = [kAXFocusedWindowChangedNotification, kAXTitleChangedNotification]

    /// Nil until the current window has been read, and for anything but a page.
    private(set) var site: String?
    /// The only apps ever read; looked up once, because asking on every switch would be slow.
    var browsers: Set<String> = []
    private var app: NSRunningApplication?
    private var observer: AXObserver?
    private var task: Task<Void, Never>?
    private var lastRead: ContinuousClock.Instant?

    func follow(_ next: NSRunningApplication?) {
        guard next?.processIdentifier != app?.processIdentifier else { return }
        stop()
        guard let next, let bundleID = next.bundleIdentifier, browsers.contains(bundleID) else { return }
        app = next
        observe()
        schedule()
    }

    func stop() {
        task?.cancel()
        task = nil
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        app = nil
        site = nil
    }

    // MARK: - Watching

    private func observe() {
        guard observer == nil, let app, Permissions.canControl(app) else { return }
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, _, context in
            guard let context else { return }
            // The source runs on the main run loop, and `stop` removes it before this can dangle.
            nonisolated(unsafe) let monitor = context
            MainActor.assumeIsolated {
                Unmanaged<WebsiteMonitor>.fromOpaque(monitor).takeUnretainedValue().changed()
            }
        }
        guard AXObserverCreate(app.processIdentifier, callback, &created) == .success, let created
        else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, WebsiteReader.messagingTimeout)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let added = Self.changes.filter {
            AXObserverAddNotification(created, element, $0 as CFString, context) == .success
        }
        // An app still launching refuses them; the next read tries again.
        guard !added.isEmpty else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        observer = created
    }

    private func changed() {
        // Another window or page, which can be another site.
        site = nil
        schedule()
    }

    private func schedule() {
        task?.cancel()
        task = Task { [weak self] in
            let sinceLast = self?.lastRead.map { ContinuousClock.now - $0 } ?? Self.spacing
            try? await Task.sleep(for: max(Self.settle, Self.spacing - sinceLast))
            guard !Task.isCancelled else { return }
            await self?.read()
        }
    }

    private func read() async {
        guard let app, !app.isTerminated, Permissions.canControl(app) else { return site = nil }
        observe()
        lastRead = .now
        let pid = app.processIdentifier
        let result = await Task.detached(priority: .utility) { WebsiteReader.site(pid: pid) }.value
        // Cancelled means the window or the app changed meanwhile.
        guard !Task.isCancelled else { return }
        site = result
    }
}
