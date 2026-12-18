# Screenshots

`Search Screenshots` is a palette screen: every screenshot and screen recording in the folder macOS
saves them to, newest first, three to a row with the time each was taken. It is Edcast's own; upstream
lists a separate screenshot browser under [not-planned.md](../not-planned.md), so keep it in the fork.

## Invariants

- **The folder is macOS's, read on every open.** `ScreenshotFolder.current` reads `location` from the
  `com.apple.screencapture` domain (what ⇧⌘5 › Options › Save to sets), expands `~`, and falls back to
  the Desktop. Moving the folder in macOS takes effect the next time the screen opens.
- **A listing, never an index.** `ScreenshotFolder.list` is one directory read off the main actor; nothing
  is stored, so there is nothing to back up, sync or migrate. The last listing stays on screen while the
  next is read, so a re-open never blanks.
- **On the Desktop only capture names count.** The Desktop holds everything else too, so there a file
  must start with Screenshot, Screen Shot, Screen Recording or CleanShot. Any other folder is taken to be
  the screenshot folder, and every picture or video in it counts.
- **Search is by name.** Every typed word must appear in the file name, which macOS already writes the
  date and time into. ⌘P filters to screenshots or recordings. Text inside a picture is read on request
  (⇧⌘T, Copy Text), through the same helper as the clipboard's, not indexed.
- **↵ copies and closes.** A screenshot goes over as its pixels plus its file, so an editor takes the
  picture and Finder or Mail takes a copy; a recording goes over as its file. ⌘↵ pastes into the app the
  palette opened over.
- **Trashing asks nothing.** It goes to the Trash, which Finder can undo, as File Search's does.

## Shortcuts

| Key | Action |
| --- | --- |
| ↵ | Copy to Clipboard |
| ⌘↵ | Paste into the app behind |
| ⌘O | Open in its default app |
| ⌘F | Show in Finder |
| ⌘Y | Quick Look |
| ⇧⌘T | Copy Text (screenshots only) |
| ⇧⌘C | Copy File |
| ⌃⌘C | Copy Path |
| ⌃X | Move to Trash |

A tile can also be dragged out as a file, double-clicked to copy, and right-clicked for ⌘K.

## Files

- `Features/Screenshots/Model/Screenshot.swift`: what counts as a capture, the folder from the
  `location` default, the filter, search and the "Today at" caption. Pure, and tested in
  `ScreenshotLibraryTests`.
- `Features/Screenshots/Service/ScreenshotFolder.swift`: the directory read.
- `Features/Screenshots/Service/ScreenshotPasteboard.swift`: what a copy or paste writes.
- `Features/Screenshots/UI/`: the coordinator (actions, owned by `AppCore`), the screen and its ⌘K menu,
  and the grid.
