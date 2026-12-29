import AppKit

/// Owns the Screenshots screen: the folder is listed again each time it opens.
@MainActor
@Observable
final class ScreenshotCoordinator {
    enum State: Equatable {
        case loading
        case loaded
        case unreadable(URL)
    }

    private(set) var shots: [Screenshot] = []
    private(set) var state: State = .loading

    @ObservationIgnored private let paletteCoordinator: PaletteCoordinator
    @ObservationIgnored private let windowController: PaletteWindowController
    @ObservationIgnored private unowned let core: AppCore
    @ObservationIgnored private var listing: Task<Void, Never>?
    @ObservationIgnored private var textTask: Task<Void, Never>?

    init(
        paletteCoordinator: PaletteCoordinator, windowController: PaletteWindowController, core: AppCore
    ) {
        self.paletteCoordinator = paletteCoordinator
        self.windowController = windowController
        self.core = core
    }

    func show() {
        paletteCoordinator.togglePalette(mode: .screenshots)
    }

    /// A mode change lands a render late; a summon straight onto the screen loads through `load`.
    func screenDidChange(to mode: PaletteMode) {
        guard mode == .screenshots else {
            listing?.cancel()
            listing = nil
            return
        }
        load()
    }

    /// Keeps the last listing on screen while the new one is read, so a re-open never blanks.
    func load() {
        listing?.cancel()
        let folder = ScreenshotFolder.current
        listing = Task {
            let result = await ScreenshotFolder.list(folder)
            guard !Task.isCancelled else { return }
            switch result {
            case .found(let found):
                shots = found
                state = .loaded
            case .unreadable(let folder):
                shots = []
                state = .unreadable(folder)
            }
        }
    }

    // MARK: - Actions

    func copy(_ shot: Screenshot) {
        paletteCoordinator.hidePalette(restoreFocus: false)
        guard ScreenshotPasteboard.write(shot) else { return reportMissing(shot) }
        core.showMessage(
            shot.isRecording ? String(localized: "Copied recording") : String(localized: "Copied screenshot"))
    }

    /// Into whichever app the palette was summoned over, which is what the row's title names.
    func paste(_ shot: Screenshot) {
        let previous = windowController.previousTarget
        paletteCoordinator.hidePalette(restoreFocus: false)
        guard ScreenshotPasteboard.write(shot) else { return reportMissing(shot) }
        Paster.pasteContents(into: previous)
    }

    func open(_ shot: Screenshot) {
        paletteCoordinator.hidePalette(restoreFocus: false)
        Task {
            do {
                _ = try await NSWorkspace.shared.open(shot.url, configuration: NSWorkspace.OpenConfiguration())
            } catch {
                await core.showNotice(
                    title: String(localized: "Couldn’t Open \(shot.name)"),
                    message: error.localizedDescription, symbol: "photo", tone: .danger)
            }
        }
    }

    func showInFinder(_ shot: Screenshot) {
        paletteCoordinator.hidePalette(restoreFocus: false)
        AppLauncher.showInFinder(shot.url)
    }

    func toggleQuickLook(_ shot: Screenshot) {
        windowController.quickLook.toggle(shot.url)
    }

    func copyFile(_ shot: Screenshot) {
        PasteboardFiles.write(shot.url, to: .general)
        core.showMessage(String(localized: "Copied file"))
    }

    func copyPath(_ shot: Screenshot) {
        Paster.copyPlainText(shot.url.path(percentEncoded: false))
        core.showMessage(String(localized: "Copied path"))
    }

    /// The same Vision pass the clipboard's Copy Text runs, in its own helper process.
    func copyText(_ shot: Screenshot) {
        guard !shot.isRecording else { return }
        paletteCoordinator.hidePalette(restoreFocus: false)
        core.showProgress(String(localized: "Reading text…"))
        let changeCount = NSPasteboard.general.changeCount
        textTask?.cancel()
        textTask = Task {
            do {
                let text = try await ClipboardTextWorker.extract(
                    at: shot.url, isPDF: false, executable: HelperExecutable.clipboard)
                guard !text.isEmpty else {
                    return core.showMessage(String(localized: "No text found"), tone: .neutral)
                }
                guard NSPasteboard.general.changeCount == changeCount else {
                    return core.showMessage(
                        String(localized: "Clipboard changed, text not copied"), tone: .neutral)
                }
                Paster.copyPlainText(text)
                core.showMessage(String(localized: "Copied text"))
            } catch is CancellationError {
            } catch {
                core.showMessage(String(localized: "Couldn’t read the text"), tone: .danger)
            }
        }
    }

    /// Trashing is undoable from Finder, so it asks nothing first, as File Search's does.
    func trash(_ shot: Screenshot) {
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try FileManager.default.trashItem(at: shot.url, resultingItemURL: nil)
                }.value
                shots.removeAll { $0.id == shot.id }
                core.showMessage(String(localized: "Moved to Trash"))
            } catch {
                await core.showNotice(
                    title: String(localized: "Couldn’t Move \(shot.name) to Trash"),
                    message: error.localizedDescription, symbol: "trash", tone: .danger)
            }
        }
    }

    private func reportMissing(_ shot: Screenshot) {
        shots.removeAll { $0.id == shot.id }
        core.showMessage(String(localized: "That file is no longer there."), tone: .danger)
    }
}
