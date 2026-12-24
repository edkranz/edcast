import SwiftUI

struct QuitAppsList: View {
    @Environment(\.metrics) private var metrics
    let apps: [QuittableApp]
    let ticked: Set<pid_t>
    let selectedID: QuittableApp.ID?
    let summary: String
    let scroll: ScrollIntent
    let onToggle: (QuittableApp) -> Void
    let onActions: (QuittableApp) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    SectionHeader(title: summary, isFirst: true)
                    ForEach(apps) { app in
                        QuitAppRow(
                            app: app, ticked: ticked.contains(app.pid), selected: app.id == selectedID
                        )
                        .selectionFrame(app.id == selectedID)
                        .contentShape(Rectangle())
                        .onTapGesture { onToggle(app) }
                        .onRightClick { onActions(app) }
                    }
                }
                .padding(.horizontal, metrics.spacing.md)
                .padding(.top, metrics.spacing.xs)
                .padding(.bottom, metrics.spacing.md)
                .hideNativeScrollers()
                .scrollOriginAnchor()
            }
            .edgeDissolve()
            .thinScrollbar()
            .scrollFollowsSelection(
                scroll, row: selectedID, atOrigin: selectedID == apps.first?.id, proxy: proxy)
        }
    }
}

private struct QuitAppRow: View {
    @Environment(\.metrics) private var metrics
    let app: QuittableApp
    let ticked: Bool
    let selected: Bool
    @State private var hovered = false

    private var fill: Color {
        if selected { return Theme.Colors.selection }
        return hovered ? Theme.Colors.rowHover : .clear
    }

    var body: some View {
        HStack(spacing: metrics.spacing.lg) {
            SymbolImage(name: ticked ? "checkmark.square.fill" : "square", size: metrics.size.checkbox)
                .frame(width: metrics.size.resultRowIcon, height: metrics.size.resultRowIcon)
            Group {
                if let url = app.url {
                    EntryIconView(source: .file(stamp: FileIconStamp.value(for: url)), fileURL: url)
                } else {
                    EntryIconView(source: .symbol("macwindow"))
                }
            }
            .frame(width: metrics.size.resultRowIcon, height: metrics.size.resultRowIcon)
            Text(app.name)
                .font(metrics.typography.rowTitle)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, metrics.spacing.md)
        .padding(.vertical, metrics.spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: metrics.radius.row, style: .continuous).fill(fill)
        )
        .armedHover($hovered)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(app.name)
        .accessibilityValue(ticked ? String(localized: "Selected") : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
