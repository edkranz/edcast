import AppKit

/// The tone behind an alert: it repeats until answered, and gives up on an empty room.
@MainActor
final class TimerChime {
    private static let ringtones = URL(
        filePath: "/System/Library/PrivateFrameworks/ToneLibrary.framework/Resources/Ringtones",
        directoryHint: .isDirectory)
    private static let patience: Duration = .seconds(120)

    private var sound: NSSound?
    private var silence: Task<Void, Never>?

    func play(for kind: TimerItem.Kind) {
        stop()
        let tone = Self.ringtones.appending(path: kind == .alarm ? "Alarm.m4r" : "Radar.m4r")
        guard let sound = NSSound(contentsOf: tone, byReference: true) ?? NSSound(named: "Glass") else { return }
        sound.loops = true
        sound.play()
        self.sound = sound
        silence = Task { [weak self] in
            try? await Task.sleep(for: Self.patience)
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    func stop() {
        silence?.cancel()
        silence = nil
        sound?.stop()
        sound = nil
    }

    isolated deinit {
        silence?.cancel()
        sound?.stop()
    }
}
