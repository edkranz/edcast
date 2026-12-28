import Testing

@testable import Tinycast

struct CameraResolutionTests {
    private static let hd = CameraResolution(width: 1920, height: 1080)
    private static let square = CameraResolution(width: 1552, height: 1552)
    private static let small = CameraResolution(width: 640, height: 480)

    private static func camera(_ resolutions: [CameraResolution]) -> Camera {
        Camera(id: "camera", name: "Camera", kind: .external, resolutions: resolutions)
    }

    @Test func aStoredSizeReadsBack() {
        #expect(CameraResolution(rawValue: "1920x1080") == Self.hd)
        #expect(Self.hd.rawValue == "1920x1080")
    }

    @Test(arguments: ["", "1920", "1920x", "x1080", "1920x1080x3", "0x480", "-640x480", "widexhigh"])
    func aMalformedSizeIsRefused(_ raw: String) {
        #expect(CameraResolution(rawValue: raw) == nil)
    }

    @Test func formatsCollapseToOneSizeEachLargestFirst() {
        let camera = Self.camera([Self.small, Self.hd, Self.hd, Self.square])
        #expect(camera.resolutions == [Self.square, Self.hd, Self.small])
    }

    @Test func automaticPrefersTheLargestWidescreenSize() {
        #expect(Self.camera([Self.square, Self.small, Self.hd]).automaticResolution == Self.hd)
        #expect(Self.camera([Self.small, Self.square]).automaticResolution == Self.square)
        #expect(Self.camera([]).automaticResolution == nil)
    }

    @Test func aCameraWithoutTheSavedSizeUsesItsNearest() {
        let camera = Self.camera([Self.hd, Self.small])
        #expect(camera.resolution(for: Self.small) == Self.small)
        #expect(camera.resolution(for: CameraResolution(width: 1920, height: 1440)) == Self.hd)
        #expect(camera.resolution(for: nil) == Self.hd)
        #expect(Self.camera([]).resolution(for: Self.hd) == nil)
    }

    @MainActor
    @Test func onlyThePreviewStartsMirrored() throws {
        let preferences = try ScratchDefaults("camera-mirrors")
        let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
        #expect(settings.cameraMirrored)
        #expect(!settings.cameraOutputMirrored)
    }

    @MainActor
    @Test func theTwoMirrorsAreRememberedApart() throws {
        let preferences = try ScratchDefaults("camera-mirrors")
        let settings = AppSettings(defaults: preferences.defaults, domain: preferences.name)
        settings.cameraMirrored = false
        settings.cameraOutputMirrored = true
        let reopened = AppSettings(defaults: preferences.defaults, domain: preferences.name)
        #expect(!reopened.cameraMirrored)
        #expect(reopened.cameraOutputMirrored)
    }
}
