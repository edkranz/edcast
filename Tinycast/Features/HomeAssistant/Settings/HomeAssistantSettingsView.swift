import SwiftUI

struct HomeAssistantSettingsView: View {
    var body: some View {
        Form {
            HomeServersSection()
            HomeLauncherSection()
            FeatureCommandsSection(owner: .homeAssistant, anchor: .homeAssistantCommands)
        }
        .formStyle(.grouped)
        .settingsScrollTarget(.homeAssistant)
    }
}
