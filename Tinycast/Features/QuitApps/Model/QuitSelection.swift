import Foundation

/// A running app as the screen lists it, free of any AppKit object.
struct QuittableApp: Identifiable, Hashable, Sendable {
    /// The process, not the bundle: two copies of one app quit apart.
    let pid: pid_t
    let name: String
    let url: URL?

    var id: String { String(pid) }
}

/// The listed apps and which are ticked; a tick goes with its app.
struct QuitSelection: Equatable, Sendable {
    private(set) var apps: [QuittableApp] = []
    private(set) var ticked: Set<pid_t> = []

    mutating func list(_ running: [QuittableApp]) {
        apps = running.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.pid < $1.pid : order == .orderedAscending
        }
        ticked.formIntersection(apps.map(\.pid))
    }

    mutating func toggle(_ app: QuittableApp) {
        guard apps.contains(app) else { return }
        ticked.formSymmetricDifference([app.pid])
    }

    func isTicked(_ app: QuittableApp) -> Bool { ticked.contains(app.pid) }

    func matching(_ query: String) -> [QuittableApp] {
        let query = query.trimmingCharacters(in: .whitespaces)
        return query.isEmpty ? apps : apps.filter { $0.name.localizedStandardContains(query) }
    }
}
