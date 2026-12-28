# Camera

One camera, two surfaces. `Open Camera` is a palette screen that is nothing but the live picture, edge to
edge, with every choice about it in ⌘K. Calendar's pre-meeting preview is the other, a panel of its own
that rides the same session and stage; its controller and footer stay in [calendar.md](calendar.md).

## Invariants

- **Nothing runs until the screen opens.** `CameraCoordinator` is `lazy` on `AppCore`, and
  `CameraSession.init` stores a `Purpose` and touches nothing else. Listing cameras reads no frame and
  needs no permission.
- **Both permission prompts come before the palette.** `show()` asks for the camera, then for Photos,
  because a prompt takes key and a palette that loses key closes. Neither is ever raised on launch.
- **The camera runs exactly while its screen is up.** `open()` and `close()` are idempotent and called
  from all three places that know: `onScreenOpening` for a summon, `RootPaletteView`'s mode change, and
  `PaletteWindowController.hide`. The light goes out with the palette.
- **One change at a time, and the last one wins.** `settle()` walks the session to whatever `target` says
  now, so two quick choices end on the last and a close during a warm-up still stops the camera.
- **A photo leaves the palette open.** ↵ flashes the picture, saves, and reports through the HUD; one shot
  is rarely the one you keep. The Take Photo button and the ⌘K row do the same. The flash says a shot was
  taken, so with animations off it still blinks and only its fade is dropped.
- **The screen has no rows and no search field**, so the picture itself holds the keyboard focus. Without
  a focused view SwiftUI delivers no key, and ↵ would do nothing.
- **The preview fills the window; the photo is the whole frame.** `.resizeAspectFill` crops the preview to
  the palette's shape, so a photo can hold a little more at the edges than the screen showed.
- **The preview and the photo are mirrored apart.** Mirror Preview is on by default, because a mirror is
  what people expect to see; Mirror Output is off, so text in a photo reads the right way round. Each is
  `isVideoMirrored` on its own connection: the preview layer's, and the photo output's at capture time.
- **The device stays locked until the session runs.** `activeFormat` is what sets the resolution, and
  `startRunning` puts the preset's own format back unless the configuration lock is still held.
- **A photo goes to the Photos library in the camera's own encoding.** `PhotoLibrary` asks for add-only
  access, so Edcast can file a shot and never read the library. With access refused, ↵ says so and offers
  System Settings before the shutter, so no shot is taken that has nowhere to go. The hardened runtime
  needs the `photos-library` entitlement as well as the usage string ([signing.md](../signing.md)).
- **`AVCaptureSession` is not `Sendable`, and only `CaptureBox` crosses that line.** The blocking
  calls (`startRunning`, `stopRunning`, and the begin/commit around a device swap) run in
  `Task.detached` behind that one `@unchecked Sendable` box, which is private to `CameraSession.swift`.
  There is no second actor.
- **System UI is not a click away from Calendar's panel.** `CameraPanel` reports click-away as the same
  `.cancel` as Esc. Losing key counts, unless the window under the pointer sits at the Dock's level or
  above, so reframing from Control Center keeps the feed live. No further `resignKey` follows that, so a
  mouse-down monitor waits for the next click outside, and stops once the panel is key again.

## How it is put together

| Piece                           | Holds                                                                     |
| ------------------------------- | ------------------------------------------------------------------------- |
| `Model/CameraResolution.swift`  | a picture size, a camera as a plain value, and which size it films at     |
| `Service/CameraSession.swift`   | access, start/switch/stop, the photo, and the box                         |
| `Service/PhotoLibrary.swift`    | add-only Photos access, and the save                                      |
| `UI/CameraCoordinator.swift`    | the screen's lifecycle, the chosen camera and size, taking a photo        |
| `UI/CameraScreen.swift`         | the `PaletteScreen`: ↵ and the ⌘K menu                                    |
| `UI/CameraView.swift`           | the full-window picture and the flash                                     |
| `UI/CameraStage.swift`          | the shared stage: the hosted preview layer, or why there is no video      |
| `UI/CameraPanel.swift`          | Calendar's borderless panel: ↵, Esc, click-away, cursor-screen centring   |
| `UI/CameraButton.swift`         | Calendar's footer button: `ModalActionButtonStyle` plus a key-cap tooltip |

`Purpose` is the session's one knob. `.preview` is the cheap one Calendar takes: a `.medium` preset
and no output. `.capture` raises the preset to `.photo` and adds an `AVCapturePhotoOutput`, which is
the whole cost of being able to take a photo, and it is paid only by the command that does.

## Choosing a camera and a resolution

⌘K lists both mirror switches, every camera and every size the current one offers; nothing on the screen
itself does. `AppSettings.cameraDevice`, `cameraResolution`, `cameraMirrored` (the preview) and
`cameraOutputMirrored` remember the choices, and `settings.json` carries them under `camera`. They are not in a settings backup, because a camera ID names
one Mac's hardware.

- **A missing camera falls back without being forgotten**: to the one macOS prefers, then the first in the
  list. Plugging the saved one back in switches to it, through `AVCaptureDevice`'s connection
  notifications, which are observed only while the screen is open.
- **Automatic is the largest widescreen size.** A sensor's biggest format is often a square.
- **Each camera has its own list**, so a saved size it lacks becomes its nearest one
  (`Camera.resolution(for:)`), and the preference is kept for the camera that has it.

## Where it is reachable from

The launcher, as `CommandID.openCamera`, so it takes aliases and a global shortcut like any other
command, and hides with the `Command` category. It has no Settings pane and no enable switch: every
choice is in the screen's ⌘K menu.
