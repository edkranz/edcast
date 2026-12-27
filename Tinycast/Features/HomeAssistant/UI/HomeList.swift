import SwiftUI

struct HomeList: View {
    @Environment(\.metrics) private var metrics
    let groups: [HomeScreen.Group]
    let selectedID: String?
    let scroll: ScrollIntent
    let onActivate: (String) -> Void
    let onActions: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(groups) { group in
                        SectionHeader(title: group.title, isFirst: group.id == groups.first?.id)
                        ForEach(group.rows) { row in
                            rowView(row, selected: row.id == selectedID)
                                .selectionFrame(row.id == selectedID)
                                .contentShape(Rectangle())
                                .onTapGesture { onActivate(row.id) }
                                .onRightClick { onActions(row.id) }
                        }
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
                scroll, row: selectedID, atOrigin: selectedID == groups.first?.rows.first?.id, proxy: proxy)
        }
    }

    @ViewBuilder
    private func rowView(_ row: HomeScreen.Row, selected: Bool) -> some View {
        switch row {
        case .room(let room, _, let home):
            HomeRow(
                symbol: HomeWording.symbol(room), tint: .cyan, name: HomeWording.name(room), detail: home,
                state: HomeWording.detail(room), opens: true, selected: selected)
        case .entity(let entity, _, let place):
            HomeRow(
                symbol: HomeWording.symbol(entity), tint: entity.isActive ? .yellow : .gray,
                name: entity.name, detail: place, state: HomeWording.state(entity),
                opens: false, selected: selected
            )
            .opacity(entity.isAvailable ? 1 : 0.5)
        case .home(_, let name, let phase):
            HomeRow(
                symbol: phase == .connecting ? "house.fill" : "wifi.exclamationmark", tint: .gray, name: name,
                detail: nil, state: HomeWording.phase(phase), opens: false, selected: selected)
        }
    }
}

private struct HomeRow: View {
    @Environment(\.metrics) private var metrics
    let symbol: String
    let tint: IconTint
    let name: String
    let detail: String?
    let state: String
    let opens: Bool
    let selected: Bool
    @State private var hovered = false

    private var fill: Color {
        if selected { return Theme.Colors.selection }
        return hovered ? Theme.Colors.rowHover : .clear
    }

    var body: some View {
        HStack(spacing: metrics.spacing.lg) {
            IconTile(symbol: symbol, tint: tint)
                .frame(width: metrics.size.resultRowIcon, height: metrics.size.resultRowIcon)
            Text(name)
                .font(metrics.typography.rowTitle)
                .lineLimit(1)
            if let detail {
                Text(detail)
                    .font(metrics.typography.rowTrailing)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: metrics.spacing.md)
            Text(state)
                .font(metrics.typography.rowTrailing)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if opens {
                Image(systemName: "chevron.right")
                    .font(metrics.typography.rowTrailing)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, metrics.spacing.md)
        .padding(.vertical, metrics.spacing.sm)
        .background(RoundedRectangle(cornerRadius: metrics.radius.row, style: .continuous).fill(fill))
        .armedHover($hovered)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
