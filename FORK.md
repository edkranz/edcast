# Edcast fork

Edcast is a fork of [Tinycast](https://github.com/abue-ammar/tinycast). It ships under its own name,
bundle ID, update feed and signing identity, and keeps upstream's source tree as it is, so that
merging upstream stays cheap. The docs under `docs/` describe upstream. Where they disagree with this
file, this file is correct for Edcast.

## What the fork changes

The shipped identity, and the features listed further down. The `Tinycast/` folder, the `Tinycast`
module and the type names stay as upstream has them.

| Fact                 | Edcast                                       | Where                                         |
| -------------------- | -------------------------------------------- | --------------------------------------------- |
| App name             | `Edcast.app` (`Edcast Beta.app` for beta)    | `project.pbxproj`, `edcast-release.yml`       |
| Bundle ID            | `au.kranz.edcast`, `.beta`, `.dev`           | `project.pbxproj`, `ReleaseChannel.swift`     |
| URL scheme           | `edcast://` (`edcast-dev://` for Debug)      | `TINYCAST_URL_SCHEME` in `project.pbxproj`    |
| Settings file        | `~/.config/edcast/settings.json`             | `Platform/Files/AppPaths.swift`               |
| Update feed          | releases of `edkranz/edcast`                 | `ReleaseFeed.swift`                           |
| Update key           | Edcast's own Ed25519 key                     | `TinycastUpdatePublicKey` in `Info.plist`     |
| Signing              | `Developer ID Application: Edward Kranz (G7M3U84J7A)` | `edcast-release.yml`, `edcast-install.sh` |
| Text in the UI       | "Edcast"                                     | `Scripts/apply-brand.swift` (build phase)     |

**The UI text is renamed at build time, not in the source.** Around 900 strings in
`Localizable.xcstrings` say "Tinycast", and upstream edits that file all the time. The **Apply brand**
build phase runs `Scripts/apply-brand.swift` on the built app before Xcode signs it. The script
replaces `Tinycast` with `TINYCAST_BRAND_NAME` in `Info.plist` and in every compiled string table.
It also adds English entries for keys that contain the name. So the menus, the dialogs and the
permission prompts say "Edcast" in all nine languages, and the catalog differs from upstream only by the
strings of the fork's own features.
Lowercase identifiers, such as the `com.tinycast.backup` type and the `.tinycast` backup extension,
are not changed.

**Features that upstream does not have:**

| Feature                                              | Mostly in                                                     | Doc                                      |
| ---------------------------------------------------- | ------------------------------------------------------------- | ---------------------------------------- |
| `>` opens a command in a terminal you choose         | `CustomCommands/Model/ShellTerminal.swift`, `FallbackCoordinator.swift` | [launcher.md](docs/features/launcher.md) |
| Open Camera as a full-window palette screen, saving to Photos | `Features/Camera/`                                   | [camera.md](docs/features/camera.md)     |
| Quit Multiple Applications, and Quit All Apps Except Frontmost | `Features/QuitApps/`, `SystemActions/`              | [quit-apps.md](docs/features/quit-apps.md) |
| Timers, stopwatches and alarms, typed in plain words | `Features/Timers/`                                            | [timers.md](docs/features/timers.md)     |
| Home Assistant: several homes, in the launcher too   | `Features/HomeAssistant/`                                     | [home-assistant.md](docs/features/home-assistant.md) |
| ⌘1…⌘0 open typed results, with a faint hint per row  | `LauncherScreen.swift`, `LauncherList.swift`, `Palette/SlotChordReveal.swift` | [launcher.md](docs/features/launcher.md) |
| Search Screenshots, a grid of the screenshot folder  | `Features/Screenshots/`                                       | [screenshots.md](docs/features/screenshots.md) |
| Launcher animations, their speed, opening position   | `Palette/PaletteAnimation.swift`, `PaletteWarp.swift`, `PaletteTransition.swift`, `PaletteOpeningPosition.swift` | [palette.md](docs/features/palette.md) |
| Corner rounding                                      | `Palette/PaletteCornerRadius.swift`, `DesignSystem/PillShape.swift` | [ui.md](docs/ui.md)                |
| Smart Suggestions: predict what you open next        | `Features/Habits/`, `LauncherScreen.swift`, `LauncherList.swift` | [habits.md](docs/features/habits.md) |

**The app does not contact Tinycast's servers on its own.** The update check asks GitHub for the releases of
`edkranz/edcast`. Exchange rates come straight from the public daily table
(`latest.currency-api.pages.dev`, then jsDelivr) and not through `tinycast.dev`. The Changelog menu item
opens Edcast's releases page.

The one exception is upstream's Flight Tracker widget, which asks `tinycast.dev` for a flight's status. It is
off until you add the widget and type a flight number, it sends only that number, and its settings pane
says so.

The Debug app keeps the name `Tinycast Dev`, so the VS Code tasks and the test host stay as upstream
has them.

## Syncing with upstream

```sh
git fetch upstream
git merge upstream/main
```

Use a merge, not a rebase. Do not use GitHub's **Discard commits** button: it removes the fork's
changes. GitHub's **Sync fork → Update branch** button is safe when there are no conflicts.

The fork edits a small number of lines, so conflicts are rare. They can occur only in these places:

- **`Tinycast.xcodeproj/project.pbxproj`**: take upstream's file, then put back the fork's part: the
  bundle IDs, `TINYCAST_PRODUCT_NAME`, `TINYCAST_URL_SCHEME` and `TINYCAST_BRAND_NAME` in the app's Debug
  and Release settings, the helpers' bundle IDs, and the **Apply brand** build phase after **Embed
  Dependencies**. Leave the `EndToEnd` configuration as upstream has it. Source files are found by folder,
  so a file that either side adds needs no change here.
- **The Swift lines in the table above**: keep the Edcast value.
- **`Localizable.xcstrings`**: keep both sides' strings, then run `./Scripts/sync-strings.sh`. Put back a
  string that upstream deleted if the fork still uses it. If both sides added the same English text
  with different meanings, give the fork's one its own key, as `home-sensor-clear` has.
- **`CurrencyFeed.swift` and `CurrencyRateStore.swift`**: keep upstream's store, with the fork's two
  endpoints and its decoder for the public table. The feed is in `Packages/CalculatorEngine`.
- **The camera feature and `PaletteWindowController.swift`**: keep the fork's version, then apply
  upstream's fixes by hand.
- **New "Tinycast" identifiers from upstream**: after a merge, run
  `git diff ORIG_HEAD -- Tinycast | grep -n 'abueammar\|abue-ammar'`. If upstream added a new
  hard-coded bundle ID or repository that has an effect on behavior, point it at Edcast. The
  `?? "com.abueammar.tinycast"` fallbacks are never used, so leave them. Leave the
  `com.abueammar.tinycast.ext.` prefix too: it names extensions that upstream signs.
- **Files that merge without a conflict**: git can't see that upstream renamed something the fork calls.
  Build the app and the tests before you commit.

Upstream's `.github/workflows/release.yml` is not changed in the fork, and the fork does not use it.
The website and GitLab-mirror workflows check that the repository is upstream's, so they do nothing
here.

## Releasing

To release, go to **Actions → Edcast Release → Run workflow**, then choose the channel and the base
version. The workflow runs on GitHub's `xcode-27` runner, which is free for a public repository. It
builds the app, signs it with the Developer ID, notarizes and staples it, and publishes
`Edcast-<version>.dmg`. It also publishes `Tinycast-<version>.zip` and the `.sig` file that the in-app
updater reads. The zip keeps upstream's name because `ReleaseFeed` looks for that exact asset. Installed
copies update themselves from these releases.

The software factory runs this workflow by itself after it merges an issue's change. See
[The software factory](.software-factory/README.md).

### One-time setup

1. **Developer ID `.p12`**: open Keychain Access, then go to the **My Certificates** tab, not the
   **Certificates** tab. Select only `Developer ID Application: Edward Kranz (G7M3U84J7A)`, which has a
   private key under its disclosure arrow, then choose **File → Export Items…**. Save the file with a
   password. If you export from the **Certificates** tab, the file holds no private key, and the
   script refuses it.
2. **Notary API key**: go to App Store Connect, then **Users and Access → Integrations → Team Keys**.
   Create a key with **Developer** access, download `AuthKey_<id>.p8`, and note the issuer ID.
3. Run the script. It creates the `release` environment, which deploys from `main` only, and sets the
   six secrets. The update key comes from your login Keychain. To replace only the Developer ID, pass
   just the `.p12`:

   ```sh
   ./Scripts/edcast-release-secrets.sh ~/Desktop/DeveloperID.p12 ~/Downloads/AuthKey_ABC123.p8 <issuer-id>
   ```

4. Delete the `.p12` and the `.p8` from disk.

**The update key** is a generic password in your login Keychain called **Edcast update signing key**.
Its public half is in `Info.plist`. Back it up, for example in a password manager. If you lose it,
the next release can still install, because the Developer ID team matches. But never change both
the key and the team in the same release ([signing.md](docs/signing.md#update-trust)).

### Not carried over from upstream

- **iCloud Sync**: it needs a CloudKit container and Developer ID provisioning profiles on Edcast's
  team. Release builds use the base entitlements, and the iCloud pane says that sync is unavailable.
  `Scripts/edcast-verify-signature.sh` runs upstream's signature check and lets only its iCloud lines fail.
- **Homebrew cask, website, Discord announcement**.

## Installing a local build

```sh
./Scripts/edcast-install.sh          # version of the latest Edcast release
./Scripts/edcast-install.sh 0.3.0    # a specific version
```

The script needs Xcode 27. It builds a Release app signed with the Developer ID, checks the signature
with `edcast-verify-signature.sh`, replaces `/Applications/Edcast.app`, and opens it. Because the identity
stays the same across builds, Accessibility and the other permissions are granted once. The local
build is not notarized. A build that you make and run on the same Mac does not need notarization.

To bring your setup across from Tinycast, export a backup in Tinycast's Settings and import it in
Edcast. The two apps have separate bundle IDs, so neither one reads the other's data.
