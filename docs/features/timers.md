# Timers, stopwatches and alarms

Typed in the launcher in plain words, or on the `Timers & Alarms` screen. It is Edcast's own; upstream
lists a timer under [not-planned.md](../not-planned.md), so keep it in the fork.

## Invariants

- **The launcher needs the word.** `TimerPhrase.request` answers only a query that names a timer, a
  stopwatch, an alarm, a reminder or waking up. `5 min` alone stays a conversion, and an app called
  Stopwatch Pro stays an app. The Timers screen has no such rivals, so `looseRequest` accepts `5` or `7am`.
- **What cannot be kept is not offered.** `every day`, `7:75` and two lengths at once get no card,
  because a near miss is worse than none.
- **An item stores dates, never a count.** `TimerItem` keeps when it ends, or when it started, so a
  sleep, a relaunch or a slow tick costs nothing. `TimerStore.ringDue` runs again on wake and on a clock
  change.
- **Late is said, not rung.** What came due while the Mac slept or the app was closed still shows its
  alert, but makes no sound.
- **The alert never takes the keyboard.** It is a HUD with buttons, and it waits for an answer. The
  sound stops by itself after two minutes; the alert does not.
- **Nothing ticks unseen.** The one-second tick runs only while the screen is up or the menu bar item
  counts. Ringing has its own single wait.

## Phrases

`TimerPhrase` reads tokens rather than patterns: `5 min timer`, `timer for an hour and a half`,
`90s timer`, `10 min tea timer`, `remind me in 20 minutes to call Mum`, `alarm 7am`, `wake me at 6:45`,
`alarm quarter to 8 tomorrow`. Small typing slips are forgiven (`timmer`, `minuts`). What is left over
becomes the name. `TimerPhraseTests` lists what must and must not be read.

- A bare number after `timer` is minutes, and `1:30` is a minute and a half.
- An alarm with no am or pm is the next time that hour comes. `Wake me at 7` is the morning.
- The words are English in every interface language.

## Limits

- An alarm cannot wake a sleeping Mac, and rings only while Edcast runs.
- No repeating alarms, and no laps.

## Shortcuts

| Key | Action on the Timers screen |
| --- | --- |
| ↵ | Start what is typed; otherwise pause, resume, or stop what rings |
| ⌘R | Restart, or repeat one that rang |
| ⌥⌘C | Copy the time |
| ⌃X, ⌃⇧X | Delete it, or all of them |

⌘K also adds one or five minutes to a timer, and snoozes for five.

## Files

- `Model/`: the phrase reader, its vocabulary, the item and its arithmetic. Pure, with the clock and
  calendar passed in.
- `Service/TimerStore.swift`: the items, kept in `timers.json` under Application Support, and the ringing.
- `Service/TimerChime.swift`: macOS's own timer and alarm sounds, with a system sound behind them.
- `UI/`: the coordinator (owned by `AppCore`), the launcher card, the screen, the alert and the menu bar
  item, which `AppSettings.timersShowInMenuBar` turns off.
