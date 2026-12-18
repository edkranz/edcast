import AppKit

enum ScreenshotPasteboard {
    /// Pixels and the file together: an editor takes the picture, Finder and Mail take a copy.
    @MainActor
    static func write(_ shot: Screenshot, to pasteboard: NSPasteboard = .general) -> Bool {
        guard FileManager.default.fileExists(atPath: shot.url.path(percentEncoded: false)) else {
            return false
        }
        guard !shot.isRecording else {
            PasteboardFiles.write(shot.url, to: pasteboard)
            return true
        }
        guard let image = imageData(shot.url) else { return false }
        pasteboard.clearContents()
        pasteboard.declareTypes([image.type, .fileURL], owner: nil)
        pasteboard.setData(image.data, forType: image.type)
        pasteboard.setData(shot.url.dataRepresentation, forType: .fileURL)
        return true
    }

    /// PNG and TIFF go over as they are; anything else as TIFF, which every Mac app reads.
    private static func imageData(_ url: URL) -> (data: Data, type: NSPasteboard.PasteboardType)? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        switch url.pathExtension.lowercased() {
        case "png": return (data, .png)
        case "tiff": return (data, .tiff)
        default: return NSImage(data: data)?.tiffRepresentation.map { ($0, .tiff) }
        }
    }
}
