import AVFoundation
import AppKit

/// `AVCaptureSession` is not `Sendable`, so the blocking calls go off main behind a box.
@MainActor
final class CameraSession {
    /// What the session is built for; taking a photo costs a larger preset and an extra output.
    enum Purpose {
        case preview
        case capture
    }

    enum Feed {
        case starting
        case live(AVCaptureSession)
        case denied
        case noCamera
    }

    /// Every camera the Mac offers right now, which reads no frame and needs no permission.
    static var cameras: [Camera] { devices.map(Camera.init) }

    static var defaultCameraID: String? { AVCaptureDevice.default(for: .video)?.uniqueID }

    private static var devices: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video, position: .unspecified
        ).devices
    }

    private let purpose: Purpose
    private var capture: AVCaptureSession?
    private var photoOutput: AVCapturePhotoOutput?
    private var pendingPhoto: PhotoCapture?

    init(_ purpose: Purpose = .preview) {
        self.purpose = purpose
    }

    /// Returns once frames flow, so a caller that waits never shows black. Running, it switches.
    func start(camera id: String? = nil, resolution: CameraResolution? = nil) async -> Feed {
        var access = Permissions.cameraAccess()
        if access == .notDetermined {
            _ = await Permissions.requestCameraAccess()
            access = Permissions.cameraAccess()
        }
        guard access == .granted else { return .denied }
        let chosen = id.flatMap { id in Self.devices.first { $0.uniqueID == id } }
        guard let device = chosen ?? AVCaptureDevice.default(for: .video) else { return .noCamera }
        let capture = capture ?? makeCapture()
        self.capture = capture
        let box = CaptureBox(
            session: capture, device: device, format: resolution.flatMap(device.format(for:)))
        guard await Task.detached(operation: { box.run() }).value else { return .noCamera }
        return .live(capture)
    }

    /// The camera light must go out with the surface, so this is never left to deallocation.
    @discardableResult
    func stop() -> Task<Void, Never> {
        guard let capture else { return Task {} }
        // A reused session without an output of its own feeds a new preview layer no frames.
        self.capture = nil
        photoOutput = nil
        let box = CaptureBox(session: capture)
        return Task.detached { if box.session.isRunning { box.session.stopRunning() } }
    }

    /// PNG rather than the camera's own encoding, so the clipboard history records it as an image.
    func capturePhoto(mirrored: Bool) async -> Data? {
        guard pendingPhoto == nil, let photoOutput, capture?.isRunning == true,
            // Raised, not returned, by AVFoundation when the input is mid-switch.
            let connection = photoOutput.connection(with: .video), connection.isActive
        else { return nil }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrored
        }
        let photo = PhotoCapture()
        pendingPhoto = photo
        defer { pendingPhoto = nil }
        guard let encoded = await photo.take(from: photoOutput) else { return nil }
        return await Task.detached {
            NSBitmapImageRep(data: encoded)?.representation(using: .png, properties: [:])
        }.value
    }

    private func makeCapture() -> AVCaptureSession {
        let capture = AVCaptureSession()
        capture.sessionPreset = purpose == .capture ? .photo : .medium
        guard purpose == .capture else { return capture }
        let output = AVCapturePhotoOutput()
        guard capture.canAddOutput(output) else { return capture }
        capture.addOutput(output)
        photoOutput = output
        return capture
    }
}

/// Confined to this file: those calls are all that touch capture objects off main.
private struct CaptureBox: @unchecked Sendable {
    let session: AVCaptureSession
    var device: AVCaptureDevice?
    var format: AVCaptureDevice.Format?

    /// Blocking on `startRunning` is the point: the first frame is video, not black.
    func run() -> Bool {
        guard let device else { return false }
        let current = session.inputs.compactMap { $0 as? AVCaptureDeviceInput }
        session.beginConfiguration()
        if current.map(\.device) != [device] {
            current.forEach(session.removeInput)
            guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input)
            else {
                session.commitConfiguration()
                return false
            }
            session.addInput(input)
        }
        // Locked until the session runs, or its preset puts the format back.
        let locked = format != nil && (try? device.lockForConfiguration()) != nil
        if locked, let format, device.activeFormat != format { device.activeFormat = format }
        session.commitConfiguration()
        if !session.isRunning { session.startRunning() }
        if locked { device.unlockForConfiguration() }
        return session.isRunning
    }
}

extension AVCaptureDevice {
    /// The smoothest format at that size; a camera repeats one size at several frame rates.
    fileprivate func format(for resolution: CameraResolution) -> Format? {
        formats.filter { $0.resolution == resolution }.max { $0.topFrameRate < $1.topFrameRate }
    }
}

extension AVCaptureDevice.Format {
    fileprivate var resolution: CameraResolution {
        let size = CMVideoFormatDescriptionGetDimensions(formatDescription)
        return CameraResolution(width: Int(size.width), height: Int(size.height))
    }

    fileprivate var topFrameRate: Double {
        videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
    }
}

extension Camera {
    fileprivate init(_ device: AVCaptureDevice) {
        let kind: Kind =
            switch device.deviceType {
            case .builtInWideAngleCamera: .builtIn
            case .continuityCamera: .phone
            default: .external
            }
        self.init(
            id: device.uniqueID, name: device.localizedName, kind: kind,
            resolutions: device.formats.map(\.resolution))
    }
}

/// Unchecked because the continuation is written on main and read once on AVFoundation's queue.
private final class PhotoCapture: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private var continuation: CheckedContinuation<Data?, Never>?

    @MainActor
    func take(from output: AVCapturePhotoOutput) async -> Data? {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        finish(with: error == nil ? photo.fileDataRepresentation() : nil)
    }

    /// A session stopped mid-shot skips the photo and calls only this.
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?
    ) {
        finish(with: nil)
    }

    private func finish(with data: Data?) {
        continuation?.resume(returning: data)
        continuation = nil
    }
}
