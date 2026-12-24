import SwiftUI

/// Nothing but the picture: every choice about it is a ⌘K row.
struct CameraScreen: PaletteScreen {
    let coordinator: CameraCoordinator
    let core: AppCore

    let hidesSearchField = true
    let actsWithoutRows = true
    let submitsWithCommand = false

    var rows: [Camera] { [] }

    var primaryActionTitle: String { String(localized: "Take Photo") }

    func isPrimaryActionEnabled(at selection: Int) -> Bool { coordinator.isLive }

    func hasActions(at selection: Int) -> Bool { coordinator.selected != nil }

    func activate(at selection: Int) { coordinator.takePhoto() }

    func secondary(at selection: Int) -> Bool { false }

    func actions(at selection: Int) -> PopoverMenuContent? {
        guard let selected = coordinator.selected else { return nil }
        let settings = core.settings
        let items =
            [
                PopoverMenuItem(
                    title: String(localized: "Take Photo"), systemImage: "camera",
                    isEnabled: coordinator.isLive, shortcut: "↵"
                ) { coordinator.takePhoto() },
                PopoverMenuItem(
                    title: String(localized: "Mirror Preview"),
                    systemImage: settings.cameraMirrored ? "checkmark" : Self.mirrorSymbol,
                    startsSection: true
                ) { settings.cameraMirrored.toggle() },
                PopoverMenuItem(
                    title: String(localized: "Mirror Output"),
                    systemImage: settings.cameraOutputMirrored ? "checkmark" : Self.mirrorSymbol
                ) { settings.cameraOutputMirrored.toggle() }
            ] + cameraItems(selected: selected)
            + resolutionItems(for: selected, preferred: settings.cameraResolution)
        return PopoverMenuContent(header: selected.name, items: items)
    }

    private static let mirrorSymbol =
        "arrow.trianglehead.left.and.right.righttriangle.left.righttriangle.right"

    private func cameraItems(selected: Camera) -> [PopoverMenuItem] {
        coordinator.cameras.enumerated().map { index, camera in
            PopoverMenuItem(
                title: camera.name, systemImage: camera.id == selected.id ? "checkmark" : camera.symbol,
                sectionTitle: index == 0 ? String(localized: "Cameras") : nil, startsSection: index == 0
            ) { coordinator.select(camera) }
        }
    }

    private func resolutionItems(
        for camera: Camera, preferred: CameraResolution?
    ) -> [PopoverMenuItem] {
        let chosen = preferred.flatMap { _ in coordinator.resolution }
        let automatic = PopoverMenuItem(
            title: String(localized: "Automatic"), systemImage: chosen == nil ? "checkmark" : "sparkles",
            sectionTitle: String(localized: "Resolution"), startsSection: true
        ) { coordinator.select(nil as CameraResolution?) }
        return [automatic]
            + camera.resolutions.map { resolution in
                PopoverMenuItem(
                    title: resolution.title,
                    systemImage: resolution == chosen ? "checkmark" : "aspectratio"
                ) { coordinator.select(resolution) }
            }
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(CameraView(coordinator: coordinator))
    }
}

extension Camera {
    var symbol: String {
        switch kind {
        case .builtIn: "laptopcomputer"
        case .phone: "iphone"
        case .external: "web.camera"
        }
    }
}
