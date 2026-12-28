import SwiftUI

/// The live picture, edge to edge behind the palette's floating controls.
struct CameraView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PaletteState.self) private var palette
    let coordinator: CameraCoordinator
    /// No field has the keyboard here, and SwiftUI delivers no key to a window without focus.
    @FocusState private var focused: Bool

    var body: some View {
        CameraStage(feed: coordinator.feed, mirrored: settings.cameraMirrored)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { ShutterFlash(token: coordinator.shutterToken) }
            .ignoresSafeArea()
            .focusable(interactions: .edit)
            .focusEffectDisabled()
            .focused($focused)
            .task(id: palette.focusToken) {
                // Next turn, past the search field giving up the focus this takes.
                await Task.yield()
                focused = true
            }
    }
}

private struct ShutterFlash: View {
    let token: UUID
    @State private var opacity = 0.0

    var body: some View {
        Color.white
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: token) { opacity = 0.9 }
            .task(id: token) {
                guard opacity > 0 else { return }
                // Held, so it still blinks where animations are off and the fade lands at once.
                try? await Task.sleep(for: .seconds(Theme.Duration.shutterHold))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: Theme.Duration.shutter)) { opacity = 0 }
            }
    }
}
