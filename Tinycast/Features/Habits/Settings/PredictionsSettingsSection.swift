import SwiftUI

/// General's Right Now section: the predictions, what they may read, and what they have learned.
struct PredictionsSettingsSection: View {
    @Environment(AppSettings.self) private var settings
    @Environment(MainAppLink.self) private var mainApp
    @State private var confirmingClear = false
    @State private var isTrusted = Permissions.isAccessibilityTrusted()

    var body: some View {
        @Bindable var settings = settings
        Section {
            Toggle(isOn: $settings.launcherShowsPredictions) {
                SettingsRowTitle(.generalPredictions, "Predict what you'll open")
                Text("Learns from when and where you open things. Everything stays on this Mac.")
            }
            Toggle(isOn: $settings.predictionsReadOtherApps) {
                SettingsRowTitle(.generalPredictions, "Use websites and badges")
                Text(
                    """
                    Notices which website is open and which apps have a badge in the Dock. \
                    Nothing else is read.
                    """)
            }
            .settingsEnabled(settings.launcherShowsPredictions)
            if settings.launcherShowsPredictions, settings.predictionsReadOtherApps {
                if !isTrusted {
                    LabeledContent {
                        Button("Open System Settings") { Permissions.openAccessibilitySettings() }
                    } label: {
                        Text(Permissions.appControlRequired).foregroundStyle(.orange)
                        Text("Needed to see websites and badges.")
                    }
                }
                SettingsRow(
                    title: "Excluded Applications",
                    subtitle: String(localized: "The website open in these is never read."),
                    anchor: .generalPredictions
                ) {
                    EmptyView()
                }
                DisabledApplicationsList(bundleIDs: $settings.predictionsExcludedApps)
            }
            LabeledContent {
                Button("Clear…", role: .destructive) { confirmingClear = true }
                    .disabled(mainApp.status.habits.isEmpty)
            } label: {
                SettingsRowTitle(.generalPredictions, "Learned habits")
                Text(progress)
            }
        } header: {
            SettingsSectionHeader(.generalPredictions)
        }
        .confirmationDialog(
            "Clear everything Right Now has learned?", isPresented: $confirmingClear,
            titleVisibility: .visible
        ) {
            Button("Clear Learned Habits", role: .destructive) { mainApp.send(.clearHabits) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes the record of what you opened and when. The learned ranking stays.")
        }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
            isTrusted = Permissions.isAccessibilityTrusted()
        }
    }

    private var progress: String {
        let habits = mainApp.status.habits
        guard settings.launcherShowsPredictions else {
            return String(localized: "Nothing is recorded while predictions are off.")
        }
        guard let predicted = habits.predictedPercent, let usual = habits.usualPercent else {
            return String(localized: "Still learning. Launches so far: \(habits.launches).")
        }
        guard habits.isProven else {
            return String(
                localized: """
                    Not showing yet: right \(predicted)% of the time, against \(usual)% for your \
                    most-used items.
                    """)
        }
        return String(
            localized: """
                Right \(predicted)% of the time over \(habits.launches) launches, against \(usual)% for \
                your most-used items.
                """)
    }
}
