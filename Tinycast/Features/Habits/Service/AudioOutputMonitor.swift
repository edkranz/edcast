import CoreAudio
import Foundation

/// Keeps the name of the sound output ready, so summoning the launcher never waits for Core Audio.
@MainActor
final class AudioOutputMonitor {
    private(set) var name: String?
    private var listener: AudioObjectPropertyListenerBlock?
    private var reading: Task<Void, Never>?

    func start() {
        guard listener == nil else { return }
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        self.listener = listener
        var address = Self.address
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
        refresh()
    }

    func stop() {
        if let listener {
            var address = Self.address
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
        }
        listener = nil
        reading?.cancel()
        reading = nil
        name = nil
    }

    private func refresh() {
        // The newest answer wins: headphones can connect while the last one is still being read.
        reading?.cancel()
        reading = Task { [weak self] in
            let name = await Task.detached(priority: .utility) {
                try? AudioHardwareSystem.shared.defaultOutputDevice?.name
            }.value
            guard !Task.isCancelled else { return }
            self?.name = name
        }
    }

    private static var address: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
}
