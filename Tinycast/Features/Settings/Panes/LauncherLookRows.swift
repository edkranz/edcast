import SwiftUI

/// A miniature display, so a position is picked where it will be.
struct OpeningPositionRow: View {
    @Environment(AppSettings.self) private var settings

    private static let screen = CGSize(width: 126, height: 81)
    private static let launcher = CGSize(width: 30, height: 14)

    var body: some View {
        SettingsRow(
            title: "Opening position",
            subtitle: String(localized: "Choosing one forgets where you dragged the launcher."),
            subtitleLineLimit: 2, alignment: .top, anchor: .generalAppearance
        ) {
            VStack(spacing: Theme.Spacing.xs) {
                Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                    ForEach(Self.rows, id: \.self) { row in
                        GridRow {
                            ForEach(row) { cell($0) }
                        }
                    }
                }
                .frame(width: Self.screen.width, height: Self.screen.height)
                .background(
                    Theme.Colors.controlSurface,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.barControl, style: .continuous))
                Text(settings.paletteOpeningPosition.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private static let rows: [[PaletteOpeningPosition]] = [
        [.topLeft, .top, .topRight], [.left, .center, .right], [.bottomLeft, .bottom, .bottomRight]
    ]

    private func cell(_ position: PaletteOpeningPosition) -> some View {
        let selected = settings.paletteOpeningPosition == position
        return Button {
            settings.paletteOpeningPosition = position
        } label: {
            RoundedRectangle(cornerRadius: Theme.Radius.glyph * 2, style: .continuous)
                .fill(selected ? Color.accentColor : Color.secondary.opacity(0.25))
                .frame(width: Self.launcher.width, height: Self.launcher.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(position.title)
        .accessibilityLabel(position.title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

struct CornerRadiusRow: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        LabeledContent {
            SettingsSlider(
                value: Bindable(settings).paletteCornerRadius, range: PaletteCornerRadius.range,
                standard: PaletteCornerRadius.standard, step: 1,
                label: String(localized: "\(settings.paletteCornerRadius) pt"))
        } label: {
            SettingsRowTitle(.generalAppearance, "Corner rounding")
            Text("The launcher, its menus and dialogs.")
        }
    }
}

struct LauncherAnimationRows: View {
    @Environment(AppSettings.self) private var settings
    @Environment(MainAppLink.self) private var mainApp

    var body: some View {
        @Bindable var settings = settings
        Picker(selection: $settings.paletteAppearAnimation) {
            animations
        } label: {
            SettingsRowTitle(.generalAppearance, "Launcher appears with")
        }
        .disabled(!settings.animationsEnabled)
        Picker(selection: $settings.paletteDisappearAnimation) {
            animations
        } label: {
            SettingsRowTitle(.generalAppearance, "Launcher disappears with")
        }
        .disabled(!settings.animationsEnabled)
        LabeledContent {
            HStack(spacing: Theme.Spacing.md) {
                SettingsSlider(
                    value: $settings.paletteAnimationSpeed, range: PaletteAnimationSpeed.range,
                    standard: PaletteAnimationSpeed.standard, step: 25,
                    label: (Double(settings.paletteAnimationSpeed) / 100)
                        .formatted(.percent.precision(.fractionLength(0))))
                Button("Preview") { mainApp.send(.previewLauncherAnimation) }
            }
        } label: {
            SettingsRowTitle(.generalAppearance, "Launcher animation speed")
            Text("macOS times the System animation itself.")
        }
        .disabled(!settings.animationsEnabled)
    }

    private var animations: some View {
        ForEach(PaletteAnimation.allCases) { animation in
            Text(animation.title).tag(animation)
        }
    }
}

/// Reads back what it sets; clicking the readout returns to the default.
private struct SettingsSlider: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let standard: Int
    let step: Double
    let label: String

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Slider(
                // Rounded here rather than by the slider, which would draw a tick for every step.
                value: Binding(get: { Double(value) }, set: { value = Int(($0 / step).rounded() * step) }),
                in: Double(range.lowerBound)...Double(range.upperBound)
            ) { EmptyView() }
            .labelsHidden()
            .frame(width: 150)
            Button(label) { value = standard }
                .buttonStyle(.plain)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
                .help("Reset to default")
        }
    }
}
