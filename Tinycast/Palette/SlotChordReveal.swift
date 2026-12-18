import SwiftUI

/// A row's trailing label and a faint ⌘-digit hint, traded for key caps while ⌘ is held.
struct SlotChordReveal<Label: View>: View {
    let slot: Character?
    @ViewBuilder let label: Label
    /// Read here, not in the row, so a ⌘ press re-renders only this trailing slot.
    @Environment(PaletteState.self) private var palette
    @Environment(\.metrics) private var metrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let revealed = slot != nil && palette.commandHeld
        ZStack(alignment: .trailing) {
            if revealed, let slot {
                HStack(spacing: metrics.spacing.xxs) {
                    KeyCapChip(text: "⌘", style: .outline)
                    KeyCapChip(text: String(slot), style: .outline)
                }
                .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            } else {
                HStack(spacing: metrics.spacing.md) {
                    label
                    // Always there and barely visible, so the chord is learnt without holding ⌘.
                    if let slot {
                        Text(verbatim: "⌘\(slot)")
                            .font(metrics.typography.rowTrailing)
                            .foregroundStyle(Theme.Colors.textTertiary)
                            .opacity(0.7)
                            .monospacedDigit()
                    }
                }
                .transition(.opacity)
            }
        }
        // Only the reveal animates: a release or a chord clears the chords at once.
        .animation(revealed ? Theme.SlotChordMotion.reveal : nil, value: revealed)
    }
}

extension SlotChordReveal where Label == EmptyView {
    init(slot: Character?) {
        self.init(slot: slot) { EmptyView() }
    }
}
