import AppKit

/// Owns every running timer, stopwatch and alarm, and says when one is due.
@MainActor
@Observable
final class TimerStore {
    private(set) var items: [TimerItem]
    /// Rung and not yet answered, oldest first.
    private(set) var ringing: [TimerItem] = []
    /// The clock a view counts against; it moves only while something asks for it.
    private(set) var now: Date

    /// `onTime` is false for one that came due while the Mac slept or the app was closed.
    @ObservationIgnored var onRing: ((_ item: TimerItem, _ onTime: Bool) -> Void)?

    /// Later than this it is news rather than an alarm, so it stays quiet.
    private static let lateness: TimeInterval = 5 * 60

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private var wait: Task<Void, Never>?
    @ObservationIgnored private var tick: Task<Void, Never>?
    @ObservationIgnored private var tokens: [NotificationToken] = []

    init(fileURL: URL, clock: @escaping () -> Date = Date.init) {
        self.fileURL = fileURL
        self.clock = clock
        now = clock()
        items =
            (try? Data(contentsOf: fileURL))
            .flatMap { try? JSONDecoder().decode([TimerItem].self, from: $0) } ?? []
    }

    isolated deinit {
        wait?.cancel()
        tick?.cancel()
    }

    /// Separate from `init`, so nothing rings before its listener is in place.
    func start() {
        let changes: [(NotificationCenter, Notification.Name)] = [
            (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
            (.default, .NSSystemClockDidChange)
        ]
        tokens = changes.map { center, name in
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.ringDue() }
            }
            return NotificationToken(token, center: center)
        }
        ringDue()
    }

    // MARK: - Items

    @discardableResult
    func add(_ request: TimerRequest) -> TimerItem {
        let item = TimerItem(request, now: clock())
        items.append(item)
        changed()
        return item
    }

    func togglePause(_ id: TimerItem.ID) { update(id) { $0.togglePause(at: clock()) } }

    func restart(_ id: TimerItem.ID) { update(id) { $0.restart(at: clock()) } }

    func extend(_ id: TimerItem.ID, by seconds: TimeInterval) { update(id) { $0.extend(by: seconds) } }

    func remove(_ id: TimerItem.ID) {
        items.removeAll { $0.id == id }
        changed()
    }

    func removeAll() {
        items = []
        changed()
    }

    // MARK: - Ringing

    func silence(_ id: TimerItem.ID) {
        ringing.removeAll { $0.id == id }
    }

    func snooze(_ id: TimerItem.ID, for seconds: TimeInterval) {
        guard let item = ringing.first(where: { $0.id == id }) else { return }
        silence(id)
        items.append(item.snoozed(for: seconds, from: clock()))
        changed()
    }

    func repeatTimer(_ id: TimerItem.ID) {
        guard var item = ringing.first(where: { $0.id == id }) else { return }
        silence(id)
        item.restart(at: clock())
        items.append(item)
        changed()
    }

    // MARK: - Ticking

    /// Once a second while on; a hidden clock costs nothing.
    func setTicking(_ ticking: Bool) {
        guard ticking != (tick != nil) else { return }
        tick?.cancel()
        tick = nil
        now = clock()
        guard ticking else { return }
        tick = Task { [weak self] in
            while !Task.isCancelled {
                guard let delay = self?.secondsToNextTick else { return }
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let self else { return }
                self.now = self.clock()
            }
        }
    }

    /// Just past the whole second of the first moving item, so its face never skips one.
    private var secondsToNextTick: TimeInterval {
        guard let item = items.first(where: { !$0.isPaused && $0.kind != .alarm }) else { return 1 }
        let part = item.reading(at: clock()).truncatingRemainder(dividingBy: 1)
        let delay = item.kind == .stopwatch ? 1 - part : part
        return delay < 0.05 ? delay + 1.01 : delay + 0.01
    }

    // MARK: - Private

    private func update(_ id: TimerItem.ID, _ change: (inout TimerItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
        changed()
    }

    private func changed() {
        now = clock()
        if let data = try? JSONEncoder().encode(items) { try? data.write(to: fileURL, options: .atomic) }
        schedule()
    }

    private func schedule() {
        wait?.cancel()
        wait = nil
        guard let next = items.compactMap(\.ringsAt).min() else { return }
        let delay = max(next.timeIntervalSince(clock()), 0)
        wait = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay), tolerance: .milliseconds(50))
            guard !Task.isCancelled else { return }
            self?.ringDue()
        }
    }

    /// Asked again on wake and on a clock change, since an alarm belongs to the wall clock.
    func ringDue() {
        let now = clock()
        let due = items.filter { ($0.ringsAt ?? .distantFuture) <= now }
        guard !due.isEmpty else { return schedule() }
        items.removeAll { item in due.contains { $0.id == item.id } }
        ringing += due
        changed()
        for item in due { onRing?(item, now.timeIntervalSince(item.date) < Self.lateness) }
    }
}
