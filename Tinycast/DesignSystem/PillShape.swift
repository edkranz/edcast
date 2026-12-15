import SwiftUI

/// A capsule that squares off with the launcher's corner setting; at the default it is a capsule.
struct PillShape: Shape {
    var rounding: CGFloat

    func path(in rect: CGRect) -> Path {
        guard rounding < 1 else { return Capsule(style: .continuous).path(in: rect) }
        return Path(
            roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2 * rounding,
            style: .continuous)
    }
}

extension InterfaceMetrics {
    var pill: PillShape { PillShape(rounding: rounding) }
}
