# Home Assistant

`Home Assistant` lists the rooms of every Home Assistant server you add; ↵ opens one, and ↵ on a device
switches it. Rooms, and the devices you choose, are also found straight from the launcher. It is Edcast's
own.

## Invariants

- **Nothing is contacted until it is set up.** With no saved token there is no connection, and ↵ on the
  empty screen opens Settings.
- **Each home is one Keychain item.** `HomeServer` holds its name, address and token together, under its own
  ID, and none of them is a preference.
  A setting, a backup, iCloud or `settings.json` that could change only the address could send the token to
  a stranger's server.
- **The token never crosses the internet in the clear.** Settings refuses plain `http` to anything but a
  home address (`HomeAddress.isExposed`). `Info.plist` excuses the same addresses, and no others, from App
  Transport Security, so the two lists change together.
- **Settings saves only what has worked.** It signs in first, so the launcher never holds a bad token
  that was typed.
- **Opening the house up asks first.** Unlocking, and opening a garage, a gate or a door, go through the
  dialog (`HomeEntity.needsConfirmation`), from ↵, ⌘K and the arrows and the launcher alike. Locking and closing do not.
- **A row answers the key, and then the home.** `HomeStore.perform` shows the expected state at once and
  puts back the last reported one if the call fails, or if no event confirms it within six seconds.
- **An ID means nothing without its home.** Two homes both have a `light.kitchen`, so every row, launcher
  entry and command carries a `HomeItemID`: the home and the ID in it.
- **Homes fail alone.** Each has its own `HomeStore` and socket. One that is away shows its own row, and the
  others work.
- **Connections live with the palette.** They open with the screen, or when a room or device appears among
  the launcher's results, and close two minutes after the palette does. ↵ on a launcher row connects only
  that row's home.
- **A launcher row needs no connection.** It is built from `home-rooms.json`, which holds the names of
  rooms and devices and no states. Only chosen devices are listed.

## The connection

One WebSocket at `/api/websocket`, on a private ephemeral session. The server asks for the token, then
`HomeStore` subscribes to `state_changed` **before** it asks for the registries and states, so no change
falls between them. Message numbers must rise, so `HomeConnection` sends one message at a time. A first
answer can be megabytes, so parsing runs off the main actor and the message limit is raised from
`URLSession`'s 1 MB.

The first connection to a home address makes macOS ask about the local network. Until that is allowed the
connection waits and then fails, so Settings gives it 45 seconds.

## In the launcher

`HomeLauncherItems` turns `HomeOutlineStore` into two launcher sections. Every load rewrites a home's
outline, and Settings refreshes them all when its pane opens, so a renamed room is renamed here too.

- **Home Rooms** are listed until **Show rooms in launcher** is off (`homeRoomsShowInLauncher`). One room is
  hidden like any other launcher item, through `VisibilityStore`.
- **Home Devices** are the ones chosen in Settings, or with ⌘K › **Show in Root Search**
  (`homeLauncherDevices`). `kitchen lamp` finds a lamp called `Lamp` in the kitchen.
- ↵ on a device leaves the launcher, switches it and says what became of it. A device with nothing to
  switch, such as a thermometer, opens its room. ⌘K is the menu it has in its room.
- The chosen devices stay on this Mac, out of iCloud and backups: they name homes by Keychain item.

Removing a home in Settings deletes its token, its outline and its chosen devices.

## Rooms and devices

- An entity is in its own area, or else its device's. Scenes, scripts and automations with no area share
  one group, and other controls with no area share another. Sensors with no area are left out.
- Hidden entities, and those Home Assistant marks as configuration or diagnostics, are left out.
- A search from the rooms reads room and name together, so `kit light` finds the kitchen's lights. It
  covers every home, and names the home when there are several.

## Shortcuts

| Key | Action |
| --- | --- |
| ↵ | Open the room, or do the obvious thing: switch, play or pause, open or close, lock or unlock |
| ← → | Dim, turn the temperature, the volume, the speed or the position, while the search field is empty |
| ⌘O | Open Home Assistant in the browser |

⌘K adds set levels, whites and colours, thermostat modes, a dropdown's choices, and on a room, all of
its lights on or off.

## Files

- `Model/`: addresses, homes, entities, commands, rooms, outlines and the wire messages. Pure, and tested.
- `Service/`: the Keychain items, the socket, the conversation, one `HomeStore` per home and
  `HomeServerManager` over them all. The suites put a `ScriptedHome` behind `HomeSocket`.
- `UI/`: the coordinator (owned by `AppCore`), the screen, the list, the launcher's entries, the ⌘K items
  they share and all wording.
- `Settings/`: the pane, which runs in Settings' own process. The launcher reads the Keychain again each
  time it connects, and the outlines are a `SharedDomain`.
