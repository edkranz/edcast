import SwiftUI

/// Every camera beside the live picture; the highlighted one is always the one filming.
struct CameraScreen: PaletteScreen {
    let coordinator: CameraCoordinator
    let core: AppCore
    let vm: PaletteState
    let openActions: () -> Void

    private var metrics: InterfaceMetrics { core.settings.interfaceMetrics }

    var rows: [Camera] {
        if case .denied = coordinator.feed { return [] }
        let query = vm.query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return coordinator.cameras }
        return coordinator.cameras.filter { $0.name.localizedStandardContains(query) }
    }

    var landingSelection: Int { liveIndex ?? 0 }

    private var liveIndex: Int? { rows.firstIndex { $0.id == coordinator.selected?.id } }

    var primaryActionTitle: String { String(localized: "Take Photo") }

    func isPrimaryActionEnabled(at selection: Int) -> Bool { coordinator.isLive }

    func activate(at selection: Int) { coordinator.takePhoto() }

    func secondary(at selection: Int) -> Bool { false }

    func move(_ delta: Int, axis: PaletteAxis, from selection: Int) -> Int? {
        guard axis == .vertical else { return nil }
        let rows = rows
        guard !rows.isEmpty else { return nil }
        let next = min(max(selection + delta, 0), rows.count - 1)
        coordinator.select(rows[next])
        return next
    }

    func actions(at selection: Int) -> PopoverMenuContent? {
        guard let selected = coordinator.selected else { return nil }
        let mirrored = core.settings.cameraMirrored
        var items = [
            PopoverMenuItem(
                title: String(localized: "Take Photo"), systemImage: "camera", isEnabled: coordinator.isLive,
                shortcut: "↵"
            ) { coordinator.takePhoto() },
            PopoverMenuItem(
                title: String(localized: "Mirror"),
                systemImage: mirrored ? "checkmark" : "arrow.trianglehead.left.and.right.righttriangle.left.righttriangle.right"
            ) { coordinator.toggleMirrored() }
        ]
        items += coordinator.cameras.enumerated().map { index, camera in
            PopoverMenuItem(
                title: camera.name, systemImage: camera.id == selected.id ? "checkmark" : camera.symbol,
                sectionTitle: index == 0 ? String(localized: "Cameras") : nil, startsSection: index == 0
            ) { pick(camera) }
        }
        items += Self.resolutionItems(
            coordinator: coordinator, preferred: core.settings.cameraResolution, titled: true)
        return PopoverMenuContent(header: selected.name, items: items)
    }

    /// The header's menu and ⌘K's section, one list of sizes for the camera that is filming.
    static func resolutionItems(
        coordinator: CameraCoordinator, preferred: CameraResolution?, titled: Bool = false
    ) -> [PopoverMenuItem] {
        guard let camera = coordinator.selected else { return [] }
        let chosen = preferred.flatMap { _ in coordinator.resolution }
        let automatic = PopoverMenuItem(
            title: String(localized: "Automatic"), systemImage: chosen == nil ? "checkmark" : "sparkles",
            sectionTitle: titled ? String(localized: "Resolution") : nil, startsSection: titled
        ) { coordinator.select(nil as CameraResolution?) }
        return [automatic]
            + camera.resolutions.map { resolution in
                PopoverMenuItem(
                    title: resolution.title,
                    systemImage: resolution == chosen ? "checkmark" : "aspectratio"
                ) { coordinator.select(resolution) }
            }
    }

    /// A camera the typed filter hides could not be highlighted, so picking one clears it.
    private func pick(_ camera: Camera) {
        coordinator.select(camera)
        if !rows.contains(camera) { vm.query = "" }
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(
            content(scroll: scroll)
                .onChange(of: vm.query) {
                    if liveIndex == nil, let first = rows.first { coordinator.select(first) }
                }
                .onChange(of: liveIndex) { _, index in
                    if let index { vm.selection = index }
                })
    }

    @ViewBuilder
    private func content(scroll: ScrollIntent) -> some View {
        let rows = rows
        if case .denied = coordinator.feed {
            EmptyResults(
                text: String(localized: "Tinycast has no access to the camera."), systemImage: "video.slash")
        } else if coordinator.cameras.isEmpty {
            EmptyResults(text: String(localized: "No camera on this Mac."), systemImage: "video.slash")
        } else if rows.isEmpty {
            EmptyResults(text: String(localized: "No matching cameras"))
        } else {
            HStack(spacing: 0) {
                CameraList(
                    cameras: rows, selectedID: coordinator.selected?.id, scroll: scroll,
                    onSelect: coordinator.select, onActivate: coordinator.takePhoto,
                    onActions: { camera in
                        coordinator.select(camera)
                        openActions()
                    }
                )
                .frame(width: metrics.size.clipboardListWidth)
                Rectangle().fill(Theme.Colors.separator).frame(width: Theme.Size.hairline)
                CameraPreviewPane(coordinator: coordinator)
            }
        }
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
