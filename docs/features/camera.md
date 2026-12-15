# Camera

One camera, two surfaces. `Open Camera` is a palette screen: the Mac's cameras on the left, the live
picture and what it is on the right, like Clipboard History. Calendar's pre-meeting preview is the other,
a panel of its own that rides the same session and stage; its controller and footer stay in
[calendar.md](calendar.md).

## Invariants

- **Nothing runs until the screen opens.** `CameraCoordinator` is `lazy` on `AppCore`, and
  `CameraSession.init` stores a `Purpose` and touches nothing else. Listing cameras reads no frame and
  needs no permission.
- **The permission prompt comes before the palette.** `show()` raises it first, because the prompt takes
  key and a palette that loses key closes. It is never raised on launch.
- **The camera runs exactly while its screen is up.** `open()` and `close()` are idempotent and called
  from all three places that know: `onScreenOpening` for a summon, `RootPaletteView`'s mode change, and
  `PaletteWindowController.hide`. The light goes out with the palette.
- **One change at a time, and the last one wins.** `settle()` walks the session to whatever `target` says
  now, so holding an arrow key ends on its last row and a close during a warm-up still stops the camera.
- **A photo leaves the palette open.** ↵ flashes the stage, copies, and reports through the HUD; one shot
  is rarely the one you keep. The flash is skipped when animations are off.
- **The highlighted row is the live camera.** Moving the selection switches cameras, so no row can be
  highlighted while another one films. Filtering the live camera out switches to the first match.
- **The preview and the photo are mirrored together.** Mirroring is `isVideoMirrored` on a connection
  (the preview layer's, and the photo output's at capture time), never a `scaleEffect` on the view,
  which would hand back a photo that is not what the user framed.
- **The device stays locked until the session runs.** `activeFormat` is what sets the resolution, and
  `startRunning` puts the preset's own format back unless the configuration lock is still held.
- **A photo reaches the clipboard as PNG.** The camera's own encoding is decoded and re-encoded off
  main, because `ClipboardManager` records `.png` and `.tiff` and nothing else.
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
| `UI/CameraCoordinator.swift`    | the screen's lifecycle, the chosen camera and size, the clipboard write   |
| `UI/CameraScreen.swift`         | the `PaletteScreen`: rows, ⌘K, and the resolution menu both places share  |
| `UI/CameraListView.swift`       | the list, the preview pane, its Information rows and the flash            |
| `UI/CameraStage.swift`          | the shared stage: the hosted preview layer, or why there is no video      |
| `UI/CameraPanel.swift`          | Calendar's borderless panel: ↵, Esc, click-away, cursor-screen centring   |
| `UI/CameraButton.swift`         | Calendar's footer button: `ModalActionButtonStyle` plus a key-cap tooltip |

`Purpose` is the session's one knob. `.preview` is the cheap one Calendar takes: a `.medium` preset
and no output. `.capture` raises the preset to `.photo` and adds an `AVCapturePhotoOutput`, which is
the whole cost of being able to take a photo, and it is paid only by the command that does.

## Choosing a camera and a resolution

⌘K lists every camera and every size the current one offers; ⌘P, or the header button, opens the sizes
alone. `AppSettings.cameraDevice`, `cameraResolution` and `cameraMirrored` remember the choices, and
`settings.json` carries them under `camera`. They are not in a settings backup, because a camera ID names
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
choice is on the screen itself.
