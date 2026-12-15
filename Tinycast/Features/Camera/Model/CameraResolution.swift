import CoreGraphics
import Foundation

/// One picture size a camera offers; the raw value is what preferences and settings.json store.
struct CameraResolution: RawRepresentable, Hashable, Sendable {
    let width: Int
    let height: Int

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    init?(rawValue: String) {
        let sides = rawValue.split(separator: "x", omittingEmptySubsequences: false).map { Int($0) }
        guard sides.count == 2, let width = sides[0], let height = sides[1], width > 0, height > 0
        else { return nil }
        self.init(width: width, height: height)
    }

    var rawValue: String { "\(width)x\(height)" }

    var title: String { "\(width) × \(height)" }

    var pixels: Int { width * height }

    var aspectRatio: CGFloat { CGFloat(width) / CGFloat(height) }
}

/// A camera as the screen lists it, free of any capture object.
struct Camera: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case builtIn, phone, external }

    let id: String
    let name: String
    let kind: Kind
    /// Unique and largest first.
    let resolutions: [CameraResolution]

    init(id: String, name: String, kind: Kind, resolutions: [CameraResolution]) {
        self.id = id
        self.name = name
        self.kind = kind
        self.resolutions = Set(resolutions).sorted {
            ($0.pixels, $0.width) > ($1.pixels, $1.width)
        }
    }

    /// The largest widescreen size: a sensor's biggest is often a square few people want.
    var automaticResolution: CameraResolution? {
        resolutions.first { $0.aspectRatio > 1.7 } ?? resolutions.first
    }

    /// The saved choice, or this camera's nearest to it: each camera has its own list of sizes.
    func resolution(for preferred: CameraResolution?) -> CameraResolution? {
        guard let preferred else { return automaticResolution }
        if resolutions.contains(preferred) { return preferred }
        return resolutions.min { distance($0, preferred) < distance($1, preferred) }
    }

    private func distance(_ a: CameraResolution, _ b: CameraResolution) -> Int {
        abs(a.width - b.width) + abs(a.height - b.height)
    }
}
