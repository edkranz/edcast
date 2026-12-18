import SwiftUI

/// Three captures to a row, each a 16:10 thumbnail over the time it was taken.
struct ScreenshotGridView: View {
    static let columns = 3

    @Environment(\.metrics) private var metrics
    let title: String
    let shots: [Screenshot]
    let selection: Int
    let scroll: ScrollIntent
    let onSelect: (Int) -> Void
    let onActivate: () -> Void
    let onActions: (Int) -> Void

    private var rowCount: Int { (shots.count + Self.columns - 1) / Self.columns }

    private func rowID(_ row: Int) -> String { "screenshot-row-\(row)" }

    var body: some View {
        let now = Date.now
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: metrics.spacing.xl) {
                    ScreenshotSectionHeader(title: title, count: shots.count)
                    ForEach(0..<rowCount, id: \.self) { row in
                        HStack(alignment: .top, spacing: metrics.spacing.xl) {
                            ForEach(0..<Self.columns, id: \.self) { column in
                                let index = row * Self.columns + column
                                if index < shots.count {
                                    // Keyed by file, so a filtered grid never shows the last tile's picture.
                                    ScreenshotTile(
                                        shot: shots[index], now: now, selected: index == selection
                                    )
                                    .id(shots[index].id)
                                    .onRowClick(
                                        select: { onSelect(index) },
                                        activate: {
                                            onSelect(index)
                                            onActivate()
                                        },
                                        drag: shots[index].rowDrag)
                                    .onRightClick { onActions(index) }
                                } else {
                                    // Keeps a partial last row on the same columns as the full ones.
                                    Color.clear.frame(maxWidth: .infinity)
                                }
                            }
                        }
                        .id(rowID(row))
                        .selectionFrame(row == selection / Self.columns)
                    }
                }
                .padding(.horizontal, metrics.spacing.xxl)
                .padding(.top, metrics.spacing.xs)
                .padding(.bottom, metrics.spacing.xl)
                .hideNativeScrollers()
                .scrollOriginAnchor()
            }
            .edgeDissolve()
            .thinScrollbar()
            .scrollFollowsSelection(
                scroll, row: rowID(selection / Self.columns), atOrigin: selection < Self.columns,
                proxy: proxy)
        }
        .onDisappear { FilePreviewThumbnail.purgePreviews() }
    }
}

extension Screenshot {
    fileprivate var rowDrag: RowDrag {
        RowDrag(
            item: { .file(url, image: FilePreviewThumbnail.cached(url, maxPixel: ScreenshotTile.pixel)) },
            dropped: {})
    }
}

private struct ScreenshotSectionHeader: View {
    @Environment(\.metrics) private var metrics
    let title: String
    let count: Int

    var body: some View {
        HStack(spacing: metrics.spacing.sm) {
            Text(title)
                .foregroundStyle(Theme.Colors.textSecondary)
            Text(count, format: .number)
                .foregroundStyle(Theme.Colors.textTertiary)
                .monospacedDigit()
        }
        .font(metrics.typography.sectionHeader)
        .padding(.top, metrics.spacing.xs)
    }
}

private struct ScreenshotTile: View {
    /// Big enough for a sharp 16:10 tile at 2x, small enough that a thousand stay cheap.
    nonisolated static let pixel: CGFloat = 480

    @Environment(\.metrics) private var metrics
    @Environment(PaletteState.self) private var palette
    let shot: Screenshot
    let now: Date
    let selected: Bool
    @State private var image: NSImage?
    @State private var hovered = false

    init(shot: Screenshot, now: Date, selected: Bool) {
        self.shot = shot
        self.now = now
        self.selected = selected
        _image = State(initialValue: FilePreviewThumbnail.cached(shot.url, maxPixel: Self.pixel))
    }

    private var border: Color {
        if selected { return Theme.Colors.emojiSelectionBorder }
        if hovered { return Theme.Colors.emojiHoverBorder }
        return .clear
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.radius.card, style: .continuous)
        VStack(alignment: .leading, spacing: metrics.spacing.sm) {
            Color.clear
                .aspectRatio(16 / 10, contentMode: .fit)
                .overlay {
                    if let image {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                    }
                }
                .background(Theme.Colors.emojiCell)
                .clipShape(shape)
                .overlay(alignment: .bottomLeading) {
                    if shot.isRecording {
                        Image(systemName: "play.fill")
                            .font(metrics.typography.keyCap)
                            .foregroundStyle(.white)
                            .padding(metrics.spacing.sm)
                            .background(.black.opacity(0.55), in: Circle())
                            .padding(metrics.spacing.sm)
                    }
                }
                .overlay { shape.strokeBorder(border, lineWidth: 2) }
            Text(ScreenshotLibrary.caption(for: shot.date, now: now, calendar: .current, locale: .current))
                .font(metrics.typography.rowTrailing)
                .foregroundStyle(selected ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, metrics.spacing.xxs)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onHover { hovered = $0 && palette.hoverHighlightArmed }
        .onChange(of: palette.hoverDisarmToken) { hovered = false }
        .animation(.easeOut(duration: Theme.Duration.hover), value: hovered)
        .task(id: shot.url) {
            guard image == nil else { return }
            image = await FilePreviewThumbnail.loadAsync(shot.url, maxPixel: Self.pixel)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
