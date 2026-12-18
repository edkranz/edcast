import Foundation

/// Reads the folder macOS saves screenshots to; a listing, never an index, so nothing is stored.
nonisolated enum ScreenshotFolder {
    enum Listing: Sendable {
        case found([Screenshot])
        /// The folder is gone or unreadable, such as a privacy prompt the user declined.
        case unreadable(URL)
    }

    /// Read on every open, so moving the screenshot folder in macOS takes effect straight away.
    static var current: URL {
        ScreenshotLibrary.folder(
            location: UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"),
            home: FileManager.default.homeDirectoryForCurrentUser)
    }

    /// A folder of a thousand captures is one directory read, which stays off the main actor.
    @concurrent static func list(_ folder: URL) async -> Listing {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey]
        guard
            let urls = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
        else { return .unreadable(folder) }
        let namesOnly = ScreenshotLibrary.requiresCaptureName(
            in: folder, home: FileManager.default.homeDirectoryForCurrentUser)
        let shots = urls.compactMap { url -> Screenshot? in
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true
            else { return nil }
            return ScreenshotLibrary.screenshot(
                at: url, modified: values.contentModificationDate ?? .distantPast,
                requiresCaptureName: namesOnly)
        }
        return .found(ScreenshotLibrary.sorted(shots))
    }
}
