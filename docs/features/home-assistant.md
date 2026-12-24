# Home Assistant

`Home Assistant` lists the rooms of a Home Assistant server; ↵ opens one, and ↵ on a device switches it.
It is Edcast's own.

## Invariants

- **Nothing is contacted until it is set up.** With no saved token there is no connection, and ↵ on the
  empty screen opens Settings.
- **Address and token are one Keychain item.** `HomeCredentials` holds both, and neither is a preference.
  A setting, a backup, iCloud or `settings.json` that could change only the address could send the token to
  a stranger's server.
- **The token never crosses the internet in the clear.** Settings refuses plain `http` to anything but a
  home address (`HomeAddress.isExposed`). `Info.plist` excuses the same addresses, and no others, from App
  Transport Security, so the two lists change together.
- **Settings saves only what has worked.** It signs in first, so the launcher never holds a bad token
  that was typed.
- **Opening the house up asks first.** Unlocking, and opening a garage, a gate or a door, go through the
  dialog (`HomeEntity.needsConfirmation`), from ↵, ⌘K and the arrows alike. Locking and closing do not.
- **A row answers the key, and then the home.** `HomeStore.perform` shows the expected state at once and
  puts back the last reported one if the call fails, or if no event confirms it within six seconds.
- **The connection lives with the screen.** It opens when the screen does and closes two minutes after.

## The connection

One WebSocket at `/api/websocket`, on a private ephemeral session. The server asks for the token, then
`HomeStore` subscribes to `state_changed` **before** it asks for the registries and states, so no change
falls between them. Message numbers must rise, so `HomeConnection` sends one message at a time. A first
answer can be megabytes, so parsing runs off the main actor and the message limit is raised from
`URLSession`'s 1 MB.

The first connection to a home address makes macOS ask about the local network. Until that is allowed the
connection waits and then fails, so Settings gives it 45 seconds.

## Rooms and devices

- An entity is in its own area, or else its device's. Scenes, scripts and automations with no area share
  one group, and other controls with no area share another. Sensors with no area are left out.
- Hidden entities, and those Home Assistant marks as configuration or diagnostics, are left out.
- A search from the rooms reads room and name together, so `kit light` finds the kitchen's lights.

## Shortcuts

| Key | Action |
| --- | --- |
| ↵ | Open the room, or do the obvious thing: switch, play or pause, open or close, lock or unlock |
| ← → | Dim, turn the temperature, the volume, the speed or the position, while the search field is empty |
| ⌘O | Open Home Assistant in the browser |

⌘K adds set levels, whites and colours, thermostat modes, a dropdown's choices, and on a room, all of
its lights on or off.

## Files

- `Model/`: addresses, entities, commands, rooms and the wire messages. Pure, and tested.
- `Service/`: the Keychain item, the socket, the conversation and the store. `HomeStoreTests` puts a
  scripted home behind `HomeSocket`.
- `UI/`: the coordinator (owned by `AppCore`), the screen, the list and all wording.
- `Settings/HomeAssistantSettingsView.swift`: the pane, which runs in Settings' own process. The launcher
  reads the Keychain again each time its screen opens.
