import SwiftUI

/// A launcher row's live state, which connects the homes as it first appears.
struct HomeEntryState: View {
    @Environment(HomeCoordinator.self) private var coordinator
    @Environment(PaletteState.self) private var palette
    let app: AppEntry

    private var text: String {
        guard app.kind == .homeDevice, let id = HomeItemID(entryID: app.id),
            let entity = coordinator.liveEntity(id)
        else { return app.kindLabel }
        let state = HomeWording.state(entity)
        return state.isEmpty ? app.kindLabel : state
    }

    var body: some View {
        Text(text)
            .monospacedDigit()
            // The palette hides with its rows still in place, so appearing once is not enough.
            .task(id: palette.isVisible) { coordinator.launcherRowDidAppear() }
    }
}
