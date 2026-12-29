import Foundation

/// The log on disk: one JSON record a line, one file a month, all of them kept until cleared.
struct HabitLogRepository: Sendable {
    /// Older months weigh almost nothing by now, so they stay on disk unread.
    static let monthsRead = 5

    let directory: URL

    init(
        directory: URL = AppPaths.applicationSupport()
            .appending(path: "habits", directoryHint: .isDirectory)
    ) {
        self.directory = directory
    }

    var isEmpty: Bool { files().isEmpty }

    func append(_ record: HabitRecord, at date: Date) throws {
        let manager = FileManager.default
        // Readable by this user only: it says what was open, and when.
        try manager.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var line = try JSONEncoder().encode(record)
        line.append(0x0A)
        let file = directory.appending(path: Self.name(for: date))
        if !manager.fileExists(atPath: file.path) {
            guard
                manager.createFile(
                    atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
            else { throw CocoaError(.fileWriteUnknown) }
        }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        // A line cut short by a crash would swallow the next one too, so it is ended first.
        if try handle.seekToEnd() > 0, try !Self.endsWithNewline(file) {
            line.insert(0x0A, at: 0)
        }
        try handle.write(contentsOf: line)
    }

    /// Oldest first. A damaged line costs itself, never the rest of the file.
    func recent() -> [HabitRecord] {
        let decoder = JSONDecoder()
        var records: [HabitRecord] = []
        for file in files().suffix(Self.monthsRead) {
            guard !Task.isCancelled else { return [] }
            guard let data = try? Data(contentsOf: file) else { continue }
            for line in data.split(separator: 0x0A) {
                if let record = try? decoder.decode(HabitRecord.self, from: line) { records.append(record) }
            }
        }
        return records
    }

    func removeAll() throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        try FileManager.default.removeItem(at: directory)
    }

    /// Named so that sorting by name is sorting by time.
    private func files() -> [URL] {
        let found =
            (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil))
            ?? []
        return found.filter { $0.pathExtension == "jsonl" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Gregorian whatever the region's calendar, so the names keep sorting.
    private static func name(for date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d.jsonl", parts.year ?? 0, parts.month ?? 0)
    }

    private static func endsWithNewline(_ file: URL) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let end = try handle.seekToEnd()
        guard end > 0 else { return true }
        try handle.seek(toOffset: end - 1)
        return try handle.read(upToCount: 1) == Data([0x0A])
    }
}
