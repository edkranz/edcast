# Quit apps

`Quit Multiple Applications` is a palette screen: every running app with a tick box. It is Edcast's own;
upstream lists quitting several apps under [not-planned.md](../not-planned.md), so keep it in the fork. Its
one-shot siblings, Quit All Applications and Quit All Apps Except Frontmost, are system actions
([launcher.md](launcher.md)).

## Invariants

- **One policy decides what can be quit.** The list is `AppLauncher.quitAllTargets()`, the same as Quit
  All's: every app with a Dock icon, less Finder, which only relaunches, and Edcast itself.
- **A tick belongs to a process and goes with it.** `QuitSelection` keys on the pid and drops a tick when
  its app leaves, so a relaunched app is never quit by an old tick.
- **Every summon starts unticked.** Nothing chosen earlier, and out of sight since, can be quit.
- **The list is live while the screen is up.** `NSWorkspace.runningApplications` is observed only then. A
  row leaves when its app has exited, not when it was asked to, so an app that refuses stays listed.
- **Filtering never unticks.** The header counts every tick, including those the query hides.
- **Quit Selected leaves the screen, a single quit does not.** The palette hides first, so a save sheet
  opens in front, and focus is not handed back to an app that is on its way out.
- **Ticking is the consent.** Neither quit asks again. Quit is graceful, so unsaved work still gets its
  save sheet; Force Quit gives the app no chance to save, as everywhere else.

## Shortcuts

| Key | Action |
| --- | --- |
| ↵ or click | Select or unselect the row |
| ⌘↵ | Quit Selected |
| ⌃⌘↵ | Force Quit Selected |
| ⌃⇧Q | Quit the highlighted app |
| ⌃⌥⇧Q | Force quit the highlighted app |

⌘K opens on Quit Selected. With nothing ticked there is nothing for it to act on, so the menu starts at
the highlighted app's own Quit.

## Files

- `Features/QuitApps/Model/QuitSelection.swift`: the order, the filter and the ticks. Pure, and tested in
  `QuitSelectionTests`.
- `Features/QuitApps/UI/`: the coordinator (owned by `AppCore`), the screen with its ⌘K menu, and the list.
