import Foundation

/// Where the launcher opens on its display, until a drag says otherwise.
enum PaletteOpeningPosition: String, CaseIterable, Identifiable, Sendable {
    case topLeft
    case top
    case topRight
    case left
    case center
    case right
    case bottomLeft
    case bottom
    case bottomRight

    enum Column { case leading, middle, trailing }
    enum Row { case top, middle, bottom }

    var id: String { rawValue }

    var column: Column {
        switch self {
        case .topLeft, .left, .bottomLeft: .leading
        case .top, .center, .bottom: .middle
        case .topRight, .right, .bottomRight: .trailing
        }
    }

    var row: Row {
        switch self {
        case .topLeft, .top, .topRight: .top
        case .left, .center, .right: .middle
        case .bottomLeft, .bottom, .bottomRight: .bottom
        }
    }

    var title: String {
        switch self {
        case .topLeft: String(localized: "Top Left")
        case .top: String(localized: "Top")
        case .topRight: String(localized: "Top Right")
        case .left: String(localized: "Left")
        case .center: String(localized: "Center")
        case .right: String(localized: "Right")
        case .bottomLeft: String(localized: "Bottom Left")
        case .bottom: String(localized: "Bottom")
        case .bottomRight: String(localized: "Bottom Right")
        }
    }
}
