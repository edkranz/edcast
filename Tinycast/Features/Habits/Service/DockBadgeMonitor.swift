import Foundation

/// Keeps the badged apps ready. The Dock doesn't say when a badge changes, so it is asked now and then.
@MainActor
final class DockBadgeMonitor {
    private static let interval: Duration = .seconds(60)

    private(set) var apps: [String]?
    private var polling: Task<Void, Never>?
    private var reading: Task<Void, Never>?

    func start() {
        guard polling == nil else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                self?.refresh()
                try? await Task.sleep(for: Self.interval, tolerance: .seconds(20))
            }
        }
    }

    func stop() {
        polling?.cancel()
        reading?.cancel()
        polling = nil
        reading = nil
        apps = nil
    }

    func refresh() {
        guard polling != nil, reading == nil else { return }
        reading = Task { [weak self] in
            let apps = await Task.detached(priority: .utility) { DockBadgeReader.badgedApps() }.value
            guard !Task.isCancelled, let self else { return }
            self.apps = apps
            reading = nil
        }
    }
}
