import AppKit
import os

/// Owns the predictions: what the launcher offers right now, and everything learned from the reply.
/// Main app only: Settings reads `summary` and asks for changes, so nothing else writes the log.
@MainActor
@Observable
final class HabitManager {
    /// A launch brings its app forward, and that must not count as a second, separate choice.
    private static let launchEcho: TimeInterval = 30
    private static let commandEcho: TimeInterval = 3
    private static let pairing: TimeInterval = 15 * 60
    private static let trainingInterval: TimeInterval = 86_400

    /// Decided as the launcher opens and fixed until the next time: rows never move while it is up.
    private(set) var picks: [HabitLearner.Pick] = []
    private(set) var summary = HabitSummary()

    @ObservationIgnored private let repository: HabitLogRepository
    @ObservationIgnored private let monitor: HabitMomentMonitor?
    /// Usage from before the log, scored as today's ranking scores it.
    @ObservationIgnored private let usage: () -> [String: Double]
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var learner = HabitLearner()
    @ObservationIgnored private(set) var isRunning = false
    @ObservationIgnored private var isLoaded = false
    /// What happened while the log was still being read, learned once it has been.
    @ObservationIgnored private var waiting: [HabitRecord] = []
    /// The moment `picks` answers, and the one the next launch is learned from.
    @ObservationIgnored private(set) var summoned: HabitMoment?
    @ObservationIgnored private var lastLaunch: (item: String, date: Date)?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var learning: Task<Void, Never>?
    @ObservationIgnored private var training: Task<Void, Never>?
    @ObservationIgnored private var trainedAt: Date?
    /// Chained, so records land in the order they happened.
    @ObservationIgnored private var writeTask: Task<Void, Never>?
    private nonisolated static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Tinycast", category: "Habits")

    init(
        repository: HabitLogRepository, monitor: HabitMomentMonitor?,
        usage: @escaping () -> [String: Double], now: @escaping () -> Date = Date.init
    ) {
        self.repository = repository
        self.monitor = monitor
        self.usage = usage
        self.now = now
        monitor?.onSwitch = { [weak self] in self?.switched(to: $0, in: $1, at: $2) }
    }

    // MARK: - Lifecycle

    func apply(enabled: Bool, readsOtherApps: Bool) {
        guard enabled else { return stop() }
        monitor?.start()
        monitor?.setReadsOtherApps(readsOtherApps)
        guard !isRunning else { return }
        isRunning = true
        load()
    }

    func refreshExclusions() { monitor?.refreshExclusions() }

    func stop() {
        // Off still leaves a log on disk, and Settings has to offer clearing it.
        defer { summary = HabitSummary(isEmpty: repository.isEmpty) }
        guard isRunning else { return }
        isRunning = false
        monitor?.stop()
        loading?.cancel()
        training?.cancel()
        loading = nil
        training = nil
        trainedAt = nil
        isLoaded = false
        waiting = []
        summoned = nil
        picks = []
        // The log stays, so turning it back on starts from what it knew.
        learner = HabitLearner()
    }

    /// Awaits everything queued. The launcher never needs it; reading the file back does.
    func flush() async {
        await loading?.value
        await learning?.value
        await writeTask?.value
    }

    private func load() {
        let repository = repository
        let seed = HabitRecord.seed(usage(), at: now())
        let date = now()
        let previous = writeTask
        loading = Task { [weak self] in
            let work = Task.detached(priority: .utility) { () -> HabitLearner? in
                await previous?.value
                if repository.isEmpty {
                    do { try repository.append(seed, at: date) } catch { Self.report(error) }
                }
                var learner = HabitLearner()
                for record in repository.recent() {
                    guard !Task.isCancelled else { return nil }
                    learner.apply(record)
                }
                return learner
            }
            let loaded = await withTaskCancellationHandler {
                await work.value
            } onCancel: {
                work.cancel()
            }
            guard !Task.isCancelled, let self, let loaded else { return }
            learner = loaded
            isLoaded = true
            loading = nil
            let waiting = waiting
            self.waiting = []
            waiting.forEach(record)
            refreshSummary()
            trainIfDue()
        }
    }

    // MARK: - Predicting

    /// Before the launcher shows. `eligible` holds the entries it may offer, by preference key.
    func prepare(from eligible: @autoclosure () -> [String], front: String?) {
        guard isRunning else { return }
        let date = now()
        var moment =
            monitor?.moment(at: date, front: front)
            ?? HabitMoment(at: date, calendar: .current, front: front)
        moment.lastLaunch = recentLaunch(at: date)
        summoned = moment
        guard isLoaded else { return picks = [] }
        picks = Signposts.interval("Habits.prepare") {
            learner.picks(from: eligible(), in: moment, at: date)
        }
    }

    // MARK: - Learning

    func launched(_ item: String) {
        guard isRunning else { return }
        let date = now()
        let example = HabitExample(
            at: date, source: .launch, item: item,
            moment: summoned ?? HabitMoment(at: date, calendar: .current),
            offered: picks.isEmpty ? nil : picks.map(\.item))
        lastLaunch = (item, date)
        // After the launch itself: learning must never sit between ↵ and the app.
        learning = Task { [weak self] in
            self?.record(.opened(example))
            self?.trainIfDue()
        }
    }

    /// Learned from as weaker evidence than a launch, because a notification can bring an app forward.
    func switched(to item: String, in moment: HabitMoment, at date: Date) {
        guard isRunning else { return }
        if let lastLaunch {
            let elapsed = date.timeIntervalSince(lastLaunch.date)
            if elapsed < Self.commandEcho || (lastLaunch.item == item && elapsed < Self.launchEcho) { return }
        }
        var moment = moment
        moment.lastLaunch = recentLaunch(at: date)
        record(.opened(HabitExample(at: date, source: .appSwitch, item: item, moment: moment)))
    }

    /// Two things opened a while apart are not a pair.
    private func recentLaunch(at date: Date) -> String? {
        lastLaunch.flatMap { date.timeIntervalSince($0.date) <= Self.pairing ? $0.item : nil }
    }

    func forget(_ item: String) {
        guard isRunning else { return }
        record(.forgot(item))
    }

    /// Deletes the log, then starts again from the ranking the launcher still keeps.
    func clear() {
        let wasRunning = isRunning
        let repository = repository
        let previous = writeTask
        loading?.cancel()
        training?.cancel()
        writeTask = Task.detached(priority: .userInitiated) {
            await previous?.value
            do { try repository.removeAll() } catch { Self.report(error) }
        }
        learner = HabitLearner()
        waiting = []
        picks = []
        isLoaded = false
        trainedAt = nil
        refreshSummary()
        if wasRunning { load() }
    }

    private func record(_ record: HabitRecord) {
        guard isRunning else { return }
        guard isLoaded else { return waiting.append(record) }
        learner.apply(record)
        refreshSummary()
        let repository = repository
        let previous = writeTask
        let date = now()
        writeTask = Task.detached(priority: .utility) {
            await previous?.value
            do { try repository.append(record, at: date) } catch { Self.report(error) }
        }
    }

    private func refreshSummary() {
        let tally = learner.tally
        let isGraded = tally.launches >= HabitLearner.minimumLaunches
        let next = HabitSummary(
            launches: learner.launchCount,
            predictedPercent: isGraded ? Int((tally.modelRate * 100).rounded()) : nil,
            usualPercent: isGraded ? Int((tally.usualRate * 100).rounded()) : nil,
            isProven: learner.isProven, usesNetwork: learner.network != nil,
            isEmpty: learner.launchCount == 0 && !learner.hasSwitches)
        if next != summary { summary = next }
    }

    // MARK: - The network

    /// Daily, on launches it has not seen: a network that stops helping is dropped the same way.
    private func trainIfDue() {
        guard training == nil, learner.launchCount >= HabitNetwork.minimumLaunches,
            !ProcessInfo.processInfo.isLowPowerModeEnabled,
            trainedAt.map({ now().timeIntervalSince($0) >= Self.trainingInterval }) ?? true
        else { return }
        trainedAt = now()
        let repository = repository
        let previous = writeTask
        training = Task { [weak self] in
            let work = Task.detached(priority: .background) { () -> HabitNetwork? in
                await previous?.value
                return HabitNetwork.trained(on: repository.recent())
            }
            let network = await withTaskCancellationHandler {
                await work.value
            } onCancel: {
                work.cancel()
            }
            guard !Task.isCancelled, let self else { return }
            learner.network = network
            training = nil
            refreshSummary()
        }
    }

    private nonisolated static func report(_ error: any Error) {
        logger.error("Habit log failed: \(String(describing: error), privacy: .private)")
    }
}
