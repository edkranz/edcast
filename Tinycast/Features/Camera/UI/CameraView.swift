import SwiftUI

/// The live picture, edge to edge behind the palette's floating controls.
struct CameraView: View {
    @Environment(AppSettings.self) private var settings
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
            .onAppear { focused = true }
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
            .onChange(of: token) {
                guard Motion.isEnabled else { return }
                opacity = 0.9
                withAnimation(.easeOut(duration: Theme.Duration.shutter)) { opacity = 0 }
            }
    }
}
