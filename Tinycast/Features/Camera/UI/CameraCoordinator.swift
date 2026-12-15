import AVFoundation
import AppKit

/// Owns the camera screen's feed: the camera runs exactly while that screen is up.
@MainActor
@Observable
final class CameraCoordinator {
    private struct Target: Equatable {
        let cameraID: String?
        let resolution: CameraResolution?
    }

    private(set) var feed: CameraSession.Feed = .starting
    private(set) var cameras: [Camera] = []
    /// Changes once per shot, which is all the stage needs to flash.
    private(set) var shutterToken = UUID()

    @ObservationIgnored private let session = CameraSession(.capture)
    @ObservationIgnored private unowned let core: AppCore
    /// Nil means off. The loop below walks the camera to whichever was asked for last.
    @ObservationIgnored private var target: Target?
    @ObservationIgnored private var applied: Target?
    @ObservationIgnored private var settling = false
    @ObservationIgnored private var isShooting = false
    @ObservationIgnored private var deviceChanges: [NotificationToken] = []

    init(core: AppCore) {
        self.core = core
    }

    /// The saved camera while it is attached, then the one macOS prefers.
    var selected: Camera? {
        let wanted = [core.settings.cameraDevice, CameraSession.defaultCameraID]
        return wanted.lazy.compactMap { id in self.cameras.first { $0.id == id } }.first
            ?? cameras.first
    }

    var resolution: CameraResolution? { selected?.resolution(for: core.settings.cameraResolution) }

    var isLive: Bool {
        if case .live = feed { return true }
        return false
    }

    // MARK: - Opening

    /// Permission comes first: its prompt takes the keyboard, which would close the palette.
    func show() async {
        if Permissions.cameraAccess() == .notDetermined {
            _ = await Permissions.requestCameraAccess()
        }
        core.paletteCoordinator.togglePalette(mode: .camera)
    }

    func open() {
        guard target == nil else { return }
        feed = .starting
        refreshCameras()
        watchDevices()
        retarget()
    }

    func close() {
        guard target != nil else { return }
        target = nil
        deviceChanges = []
        feed = .starting
        settle()
    }

    /// A mode change lands a render late, by which time the palette may have gone.
    func screenDidChange(to mode: PaletteMode) {
        if mode == .camera, core.paletteCoordinator.isVisible { open() } else { close() }
    }

    // MARK: - Choosing

    func select(_ camera: Camera) {
        guard camera.id != selected?.id else { return }
        core.settings.cameraDevice = camera.id
        retarget()
    }

    /// Nil hands the choice back to the camera.
    func select(_ resolution: CameraResolution?) {
        core.settings.cameraResolution = resolution
        retarget()
    }

    func toggleMirrored() {
        core.settings.cameraMirrored.toggle()
    }

    // MARK: - Shooting

    /// The screen stays: one shot is rarely the one you keep.
    func takePhoto() {
        guard isLive, !isShooting else { return }
        isShooting = true
        shutterToken = UUID()
        Task {
            defer { isShooting = false }
            guard let png = await session.capturePhoto(mirrored: core.settings.cameraMirrored) else {
                core.showMessage(String(localized: "Couldn't take the photo"), tone: .danger)
                return
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(png, forType: .png)
            core.showMessage(String(localized: "Photo copied"))
        }
    }

    // MARK: - Private

    private func refreshCameras() {
        cameras = CameraSession.cameras
    }

    private func watchDevices() {
        let center = NotificationCenter.default
        let changes = [
            AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification
        ]
        deviceChanges = changes.map { name in
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.devicesChanged() }
            }
            return NotificationToken(token, center: center)
        }
    }

    private func devicesChanged() {
        guard target != nil else { return }
        refreshCameras()
        retarget()
    }

    private func retarget() {
        target = Target(cameraID: selected?.id, resolution: resolution)
        settle()
    }

    /// One camera change at a time, so a held arrow key ends on its last row and not a pile-up.
    private func settle() {
        guard !settling else { return }
        settling = true
        Task {
            while applied != target {
                let next = target
                if let next {
                    let result = await session.start(camera: next.cameraID, resolution: next.resolution)
                    if target == next { feed = result }
                } else {
                    await session.stop().value
                }
                applied = next
            }
            settling = false
        }
    }
}
