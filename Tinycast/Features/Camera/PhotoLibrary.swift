import AppKit
import Photos

/// Add-only: Tinycast files its own shots and can never read the library.
enum PhotoLibrary {
    static var access: CameraAccess {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    static func requestAccess() async {
        _ = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
    }

    static func save(_ photo: Data) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: photo, options: nil)
        }
    }

    @MainActor
    static func openSettings() {
        guard
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")
        else { return }
        NSWorkspace.shared.open(url)
    }
}
