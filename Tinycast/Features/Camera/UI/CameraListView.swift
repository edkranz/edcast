import SwiftUI

struct CameraList: View {
    @Environment(\.metrics) private var metrics
    let cameras: [Camera]
    let selectedID: Camera.ID?
    let scroll: ScrollIntent
    let onSelect: (Camera) -> Void
    let onActivate: () -> Void
    let onActions: (Camera) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    SectionHeader(title: String(localized: "Cameras"), isFirst: true)
                    ForEach(cameras) { camera in
                        CameraRow(camera: camera, selected: camera.id == selectedID)
                            .selectionFrame(camera.id == selectedID)
                            .contentShape(Rectangle())
                            .onTapGesture { onSelect(camera) }
                            .simultaneousGesture(TapGesture(count: 2).onEnded(onActivate))
                            .onRightClick { onActions(camera) }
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
                scroll, row: selectedID, atOrigin: selectedID == cameras.first?.id, proxy: proxy)
        }
    }
}

private struct CameraRow: View {
    @Environment(\.metrics) private var metrics
    let camera: Camera
    let selected: Bool
    @State private var hovered = false

    private var fill: Color {
        if selected { return Theme.Colors.selection }
        return hovered ? Theme.Colors.rowHover : .clear
    }

    var body: some View {
        HStack(spacing: metrics.spacing.lg) {
            IconTile(symbol: camera.symbol, tint: .gray, extent: IconCache.appIconBody)
                .frame(width: metrics.size.resultRowIcon, height: metrics.size.resultRowIcon)
            Text(camera.name)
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
    }
}

/// The picture at its own shape above what it is, the way a clipboard image is shown.
struct CameraPreviewPane: View {
    @Environment(\.metrics) private var metrics
    @Environment(AppSettings.self) private var settings
    let coordinator: CameraCoordinator

    var body: some View {
        VStack(spacing: 0) {
            CameraStage(feed: coordinator.feed, mirrored: settings.cameraMirrored)
                .overlay { ShutterFlash(token: coordinator.shutterToken) }
                .background(Theme.Colors.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: metrics.radius.card, style: .continuous))
                .aspectRatio(coordinator.resolution?.aspectRatio ?? 16 / 9, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            information
        }
        .padding(.horizontal, metrics.spacing.xl)
        .padding(.vertical, metrics.spacing.md)
    }

    private var information: some View {
        VStack(alignment: .leading, spacing: metrics.spacing.sm) {
            Text("Information")
                .font(metrics.typography.sectionHeader)
                .foregroundStyle(.secondary)
            VStack(spacing: 0) {
                row(String(localized: "Camera"), coordinator.selected?.name ?? "")
                Divider()
                row(String(localized: "Resolution"), coordinator.resolution?.title ?? "")
                Divider()
                row(
                    String(localized: "Mirror"),
                    settings.cameraMirrored ? String(localized: "On") : String(localized: "Off"))
            }
        }
        .padding(.top, metrics.spacing.xl)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(spacing: metrics.spacing.sm) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: metrics.spacing.lg)
            Text(value).lineLimit(1).truncationMode(.middle)
        }
        .font(.callout)
        .padding(.vertical, metrics.spacing.sm)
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
