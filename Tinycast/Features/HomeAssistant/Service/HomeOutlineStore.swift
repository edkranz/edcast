import Foundation

/// Every home's rooms and device names, kept so the launcher can find them unconnected.
@MainActor
@Observable
final class HomeOutlineStore {
    private(set) var outlines: [UUID: HomeOutline]
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
        outlines = Self.read(fileURL)
    }

    /// Adopts what another process stored, without writing it back.
    func reload() {
        let stored = Self.read(fileURL)
        guard stored != outlines else { return }
        outlines = stored
        onChange?()
    }

    func set(_ outline: HomeOutline?, for server: UUID) {
        guard outlines[server] != outline else { return }
        outlines[server] = outline
        save()
        onChange?()
    }

    private static func read(_ url: URL) -> [UUID: HomeOutline] {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([UUID: HomeOutline].self, from: $0) }
            ?? [:]
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(outlines) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
