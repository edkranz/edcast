import Foundation

/// One screenshot or screen recording in the folder macOS saves them to.
struct Screenshot: Identifiable, Hashable, Sendable {
    let url: URL
    let date: Date
    let isRecording: Bool

    var id: URL { url }
    var name: String { url.lastPathComponent }
}

enum ScreenshotFilter: CaseIterable, Sendable {
    case all
    case screenshots
    case recordings

    var title: String {
        switch self {
        case .all: return String(localized: "All Captures")
        case .screenshots: return String(localized: "Screenshots Only")
        case .recordings: return String(localized: "Recordings Only")
        }
    }

    /// Also the header button's glyph, so it states the active filter without opening the menu.
    var systemImage: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .screenshots: return "photo"
        case .recordings: return "video"
        }
    }

    var sectionTitle: String {
        switch self {
        case .all: return String(localized: "Screenshots & Recordings")
        case .screenshots: return String(localized: "Screenshots")
        case .recordings: return String(localized: "Recordings")
        }
    }

    var emptyMessage: String {
        switch self {
        case .all: return String(localized: "No screenshots yet")
        case .screenshots: return String(localized: "No screenshots yet")
        case .recordings: return String(localized: "No screen recordings yet")
        }
    }

    func matches(_ shot: Screenshot) -> Bool {
        switch self {
        case .all: return true
        case .screenshots: return !shot.isRecording
        case .recordings: return shot.isRecording
        }
    }
}

enum ScreenshotLibrary {
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "gif"]
    static let recordingExtensions: Set<String> = ["mov", "mp4"]
    /// macOS's own names plus CleanShot's, which share the folder when pointed at it.
    static let capturePrefixes = ["screenshot", "screen shot", "screen recording", "cleanshot"]

    /// The `location` macOS's `com.apple.screencapture` domain holds, or the Desktop it defaults to.
    static func folder(location: String?, home: URL) -> URL {
        guard let location = location?.trimmingCharacters(in: .whitespaces), !location.isEmpty
        else { return home.appending(path: "Desktop", directoryHint: .isDirectory) }
        if location == "~" { return home }
        if location.hasPrefix("~/") {
            return home.appending(path: String(location.dropFirst(2)), directoryHint: .isDirectory)
        }
        return URL(filePath: location, directoryHint: .isDirectory)
    }

    /// The Desktop holds everything else too, so there only capture-named files count.
    static func requiresCaptureName(in folder: URL, home: URL) -> Bool {
        directory(folder) == directory(home.appending(path: "Desktop"))
    }

    private static func directory(_ url: URL) -> URL {
        URL(filePath: url.path(percentEncoded: false), directoryHint: .isDirectory).standardizedFileURL
    }

    /// Nil for anything that isn't a capture: other media, hidden files, or the wrong name.
    static func screenshot(at url: URL, modified: Date, requiresCaptureName: Bool) -> Screenshot? {
        let name = url.lastPathComponent.lowercased()
        guard !name.hasPrefix(".") else { return nil }
        let ext = url.pathExtension.lowercased()
        let isRecording = recordingExtensions.contains(ext)
        guard isRecording || imageExtensions.contains(ext) else { return nil }
        if requiresCaptureName, !capturePrefixes.contains(where: name.hasPrefix) { return nil }
        return Screenshot(url: url, date: modified, isRecording: isRecording)
    }

    /// Newest first; every typed word must appear in the name, which already carries the date.
    static func visible(_ shots: [Screenshot], query: String, filter: ScreenshotFilter) -> [Screenshot] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return shots.filter { shot in
            filter.matches(shot) && words.allSatisfy { shot.name.localizedStandardContains($0) }
        }
    }

    static func sorted(_ shots: [Screenshot]) -> [Screenshot] {
        shots.sorted { $0.date == $1.date ? $0.name > $1.name : $0.date > $1.date }
    }

    /// "Today at 10:10 AM", "Yesterday at 4:35 PM", then the date itself: the tile's caption.
    static func caption(for date: Date, now: Date, calendar: Calendar, locale: Locale) -> String {
        let time = date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar,
                timeZone: calendar.timeZone))
        if calendar.isDate(date, inSameDayAs: now) { return String(localized: "Today at \(time)") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
            calendar.isDate(date, inSameDayAs: yesterday)
        {
            return String(localized: "Yesterday at \(time)")
        }
        return date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, calendar: calendar,
                timeZone: calendar.timeZone))
    }
}
