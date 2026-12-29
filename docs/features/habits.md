# Smart Suggestions

Two rows above Favorites holding what you are likely to open next. They are learned from the
moment: the time, the app in front, what was opened and copied last, how long the Mac has been awake,
the displays, the sound output, meetings and, if you allow it, the open website and the Dock's badges.
Nothing says what any of these mean: that is learned from what gets opened.

## Invariants

- **Rows never move while the launcher is up.** `PaletteCoordinator.onSummon` runs only as the
  palette goes from hidden to shown, and `HabitManager.prepare` is the only place that sets `picks`.
  Nothing learned, forgotten or read while it is open changes them.
- **Nothing is waited for.** The website, the badges and the sound output are read ahead of time, off
  the main actor. A summon uses whatever is ready, and learning runs in a task after ↵.
- **No built-in guesses.** No signal comes with an idea of what it leads to. A new one adds a fact to
  `HabitMoment`, never a rule about an app.
- **Facts are logged, never content.** Of a copy only its kind is kept, of a badge only that there is
  one, and of a page only its host, without the path or query. No text is read from any window.
- **Looking at other apps is off by default and is consent.** `predictionsReadOtherApps` covers the
  website and the badges, and is kept out of backups and `settings.json`. So is
  `predictionsExcludedApps`, which narrows it.
- **Only browsers are asked for a website.** A window whose title says it is private is skipped,
  which is best effort: a browser that doesn't say so can't be told apart.
- **Predictions earn their rows.** Every launch is predicted before it is learned from. The section
  shows once `HabitLearner` has graded 40 launches and its top two beat the launcher's own ranking by
  5%. It leaves again below 90% of that ranking.
- **The log stays on this Mac**, out of settings backups and iCloud, in a folder only this user can
  read. Only the main app writes it, so it needs no `SharedDomain`: Settings reads
  `MainAppStatus.habits` and sends `clearHabits`.

## Layout

- `Model/HabitMoment.swift` holds a moment and the log's records.
- `Model/HabitModel.swift` counts what follows what. `HabitLearner.swift` adds the report card and
  chooses the rows. `HabitNetwork.swift` is the challenger.
- `Service/HabitManager.swift` owns the lifetime, `HabitLogRepository.swift` the files,
  `HabitMomentMonitor.swift` the circumstances. `WebsiteMonitor.swift`, `DockBadgeMonitor.swift` and
  `AudioOutputMonitor.swift` keep the slower ones ready.
- The rows themselves are the launcher's.
- `Settings/PredictionsSettingsSection.swift` is Settings › General › Smart Suggestions.

## The model

Each signal has a **lift**: how much more often an item is opened in this circumstance than usual.
Log lifts are added to the item's usual share, each scaled by a **trust** learned from every launch.
Four signals are combinations, such as weekday with time, and they count only what their two parts
don't already predict. Counts are smoothed, so one coincidence says little, and halve every 30 days.

An app that comes forward and stays two seconds also counts, at 0.3 of a launch, because a
notification can do that too. The switch a launch itself causes is ignored.

Running and badged are facts about each item rather than the moment. What a badge does in general is
the starting guess for an app that never had one. A copy counts for five minutes, a finished meeting
and the last launch for fifteen. Rows without a confident prediction hold the usual favorites, so the
section is always two rows tall.

## The network

`HabitNetwork` is a small neural network that only corrects the model's scores. It is trained from
1,500 launches on, in the background, at most once a day. It is kept only if it predicts the last
fifth of the launches, which it never saw, better than the model alone. Each day's trial starts
over, so one that stops helping is dropped.

## The log

`Application Support/<bundle id>/habits/YYYY-MM.jsonl`, one JSON record a line. Every month is kept
until **Clear…**, and the last five are replayed at launch, because older ones weigh almost nothing.
The first record is a seed from the launcher's ranking. A damaged line is skipped. Resetting an
item's ranking also adds a record that forgets it here.

Turning predictions off stops the recording and keeps the log.

## What it may offer

`AppIndex.predictable` leaves out meetings, AI commands, Edcast itself, Quit, commands that need
typed text, and system actions that ask first. The app in front is never offered. A favorite can
appear in Smart Suggestions as well, and keeps its own row.

The two rows take ⌘1 and ⌘2, and the favorites count on from ⌘3. In the compact launcher the rows are out
of sight, so ⌘1 stays with the first favorite.
