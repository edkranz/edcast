import CoreGraphics

/// The launcher's corner setting, in points at the standard interface size.
enum PaletteCornerRadius {
    static let standard = Int(Theme.Radius.panel)
    /// Any rounder and the corner cuts into the footer's own controls.
    static let range = 0...42

    static func clamp(_ value: Int?) -> Int {
        guard let value else { return standard }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    /// What every other corner is multiplied by, so a row stays rounder than a chip inside it.
    static func rounding(for radius: Int) -> CGFloat {
        CGFloat(clamp(radius)) / CGFloat(standard)
    }
}
