import AppKit

/// Watches the circumstances a habit can hang on, and says what is true of the Mac right now.
@MainActor
final class HabitMomentMonitor {
    /// An app passed over on the way to another was not opened for its own sake.
    private static let dwell: Duration = .seconds(2)
    /// A pause this long starts the day again; a shorter one is only a coffee.
    private static let restLength: TimeInterval = 30 * 60
    private static let recentLimit = 4
    private static let meetingSoon: TimeInterval = 10 * 60
    private static let meetingEnded: TimeInterval = 15 * 60
    private static let copyFresh: TimeInterval = 5 * 60

    /// An app that came forward and stayed, with the moment as it was before.
    var onSwitch: ((_ item: String, _ moment: HabitMoment, _ date: Date) -> Void)?

    private let meetings: () -> [MeetingEvent]?
    private let newestCopy: () -> ClipboardItem?
    private let browsers: () -> Set<String>
    private let websites = WebsiteMonitor()
    private let badges = DockBadgeMonitor()
    private let audio = AudioOutputMonitor()
    private var tokens: [NotificationToken] = []
    private var readsOtherApps = false
    /// Newest first: the apps that stayed in front.
    private var history: [String] = []
    private var settling: Task<Void, Never>?
    private var restedAt: Date?
    private var wokeAt: Date?

    /// `meetings` is nil while Calendar is off, and `newestCopy` while Clipboard History is.
    init(
        meetings: @escaping () -> [MeetingEvent]?, newestCopy: @escaping () -> ClipboardItem?,
        browsers: @escaping () -> Set<String>
    ) {
        self.meetings = meetings
        self.newestCopy = newestCopy
        self.browsers = browsers
    }

    func start() {
        guard tokens.isEmpty else { return }
        // Launched at login: the Mac came up moments ago, and no wake was there to see.
        let uptime = ProcessInfo.processInfo.systemUptime
        if uptime < Self.restLength / 3 { wokeAt = Date(timeIntervalSinceNow: -uptime) }
        if let front = NSWorkspace.shared.frontmostApplication.flatMap(Self.trackable) { history = [front] }
        observe(NSWorkspace.didActivateApplicationNotification) { monitor, app in
            if let app { monitor.activated(app) }
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
            observe(name) { monitor, _ in monitor.restedAt = monitor.restedAt ?? Date() }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            observe(name) { monitor, _ in monitor.woke() }
        }
        audio.start()
    }

    func stop() {
        tokens = []
        settling?.cancel()
        settling = nil
        history = []
        restedAt = nil
        wokeAt = nil
        audio.stop()
        setReadsOtherApps(false)
    }

    /// The website in front and the Dock's badges, which both take Accessibility.
    func setReadsOtherApps(_ reads: Bool) {
        guard reads != readsOtherApps else { return }
        readsOtherApps = reads
        if reads {
            websites.browsers = browsers()
            websites.follow(NSWorkspace.shared.frontmostApplication)
            badges.start()
        } else {
            websites.stop()
            badges.stop()
        }
    }

    /// Re-reads who may be read, after the excluded apps changed.
    func refreshExclusions() {
        guard readsOtherApps else { return }
        websites.stop()
        websites.browsers = browsers()
        websites.follow(NSWorkspace.shared.frontmostApplication)
    }

    func moment(at date: Date, front: String?) -> HabitMoment {
        var moment = HabitMoment(at: date, calendar: .current, front: front)
        moment.recent = Array(history.filter { $0 != front }.prefix(Self.recentLimit - 1))
        moment.minutesSinceWake = wokeAt.map { max(0, Int(date.timeIntervalSince($0) / 60)) }
        moment.displays = NSScreen.screens.map(\.localizedName).sorted().joined(separator: " + ")
        moment.meeting = meetings().map { Self.meeting(in: $0, at: date) }
        moment.open = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }.compactMap(\.bundleIdentifier).sorted()
        moment.copied = newestCopy().map { Self.copied($0, at: date) }
        moment.audio = audio.name
        moment.unread = badges.apps
        moment.site = websites.site
        // For the next moment: this one never waits.
        badges.refresh()
        return moment
    }

    static func copied(_ item: ClipboardItem, at date: Date) -> HabitMoment.Copied {
        guard date.timeIntervalSince(item.createdAt) <= copyFresh else { return .none }
        switch item.kind {
        case .image: return .image
        case .file: return .file
        case .text:
            switch item.textForm {
            case .link: return .link
            case .email: return .email
            case .color: return .color
            case .plain, nil: return .text
            }
        }
    }

    static func meeting(in events: [MeetingEvent], at date: Date) -> HabitMoment.Meeting {
        let events = events.filter { !$0.isAllDay && !$0.isDeclined }
        // One about to start is what the next few minutes are for, even during another.
        if events.contains(where: { $0.start > date && $0.start.timeIntervalSince(date) <= meetingSoon }) {
            return .soon
        }
        if events.contains(where: { $0.isInProgress(now: date) }) { return .underway }
        return events.contains { $0.end <= date && date.timeIntervalSince($0.end) <= meetingEnded }
            ? .ended : .none
    }

    // MARK: - Events

    private func activated(_ app: NSRunningApplication) {
        settling?.cancel()
        settling = nil
        guard let item = Self.trackable(app) else { return }
        guard item != history.first else {
            if readsOtherApps { websites.follow(app) }
            return
        }
        let date = Date()
        // Taken before the new app is followed, while the site is still the one being left.
        var before = moment(at: date, front: history.first)
        before.open = nil
        if readsOtherApps { websites.follow(app) }
        settling = Task { [weak self] in
            try? await Task.sleep(for: Self.dwell)
            guard !Task.isCancelled, let self else { return }
            history = Array(([item] + history.filter { $0 != item }).prefix(Self.recentLimit))
            onSwitch?(item, before, date)
        }
    }

    private func woke() {
        let now = Date()
        if let restedAt, now.timeIntervalSince(restedAt) >= Self.restLength { wokeAt = now }
        restedAt = nil
    }

    /// Apps with a Dock icon, other than this one.
    private static func trackable(_ app: NSRunningApplication) -> String? {
        guard app.activationPolicy == .regular, let bundleID = app.bundleIdentifier,
            !bundleID.hasPrefix(AppIndex.ownBundlePrefix)
        else { return nil }
        return bundleID
    }

    private func observe(
        _ name: Notification.Name,
        perform: @escaping @MainActor (HabitMomentMonitor, NSRunningApplication?) -> Void
    ) {
        let center = NSWorkspace.shared.notificationCenter
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                if let self { perform(self, app) }
            }
        }
        tokens.append(NotificationToken(token, center: center))
    }
}
