# Hypr Wallpaper

## Quickshell UI

Run the standalone Quickshell picker:

```sh
./launch.sh
```

The command starts the process if needed and toggles its window. It also accepts
`start`, `open`, `close`, and `status`. The implementation targets Quickshell 0.3.1
on Hyprland and reads the full `/data/Wallpapers` library.

The apply button runs `matugen image` on the selected original file, updating
the wallpaper and application themes through your existing Matugen configuration.
Only the unframed preview and the bottom thumbnail strip are visible. Surrounding
space is transparent and passes pointer input to the desktop or windows below;
the picker stays open. Keyboard focus follows clicks: click the picker to use
Esc, Ctrl+F, and arrow keys, or another window to type there. Esc dismisses settings
first, then the picker. Arrow keys browse images outside search and settings.
The bottom toolbar contains image details, navigation, favorites, apply, settings,
and close; it wraps into two rows on narrower screens. Settings open above it.
The fixed pastel theme uses translucent cream surfaces, rounded controls, and
mint, sky blue, or peach accents. Shared colors, radii, and the local Adwaita Sans
font are defined in `quickshell/services/Theme.qml`; Chinese text uses system font
fallback. Existing `mint`, `ice`, and `rose` preference values remain supported.
Clicking a thumbnail changes the preview without repositioning the strip.
Moving the pointer across the thumbnails raises nearby images in a smooth wave.
The wave follows horizontal scrolling, settles when the pointer leaves, and is
disabled by the appearance settings' animation switch. Extra space above the
images keeps the raised thumbnails visible and clickable.

Preferences, favorites, and the last selection are saved atomically to
`~/.config/hypr-wallpaper/ui.json` (or under `XDG_CONFIG_HOME`). Closing the picker
unloads its window and image objects; the process remains available through IPC.
Older preferences containing `dim` remain readable; that obsolete field is ignored.

The app uses its own config path and does not alter star-panel or Hyprland config.
For this machine's Lua config, an optional unassigned shortcut could be:

```lua
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("/data/project/hypr-wallpaper/launch.sh toggle"))
```

Existing `Super+W` is left intact. The equivalent IPC command, after startup, is:

```sh
qs -p /data/project/hypr-wallpaper/quickshell ipc call wallpaper toggle
```

### Real wallpaper backend

`wall-theme` in `~/.bashrc_person` opens this picker. The picker scans
`/data/Wallpapers` (override with `HYPR_WALLPAPER_DIR`), creates on-demand
thumbnails under `~/.cache/hypr-wallpaper`, and applies the selected original
file with `matugen image`. Matugen's configured `awww` command and post-hooks
remain the single source of truth for wallpaper and application theme updates.

Install `uv`, Python 3.11+, Quickshell, and Matugen first. The first `launch.sh`
invocation uses `uv sync --locked` to install Pillow in `.venv`.
`HYPR_WALLPAPER_PYTHON`, `HYPR_WALLPAPER_CACHE`, and
`HYPR_WALLPAPER_MATUGEN` are available for isolated tests or alternate installs.
An application task is serialized with a user-level lock and times out after two
minutes; failures remain visible in the picker and include a bounded diagnostic.
The most recent Matugen result is stored in the cache's `last-apply.json`.

JPG, JPEG, PNG, WebP, and GIF files are scanned recursively; GIF previews use the
first frame. Thumbnails and previews are generated lazily, with the visible
viewport prioritized and a loading placeholder shown while a thumbnail is being
prepared. Reopening the picker or clicking refresh rescans the library.
Favorites and the last selection use absolute paths; older numeric preferences
are migrated using the prototype's image names.

Reload the updated function in an existing terminal with `source ~/.bashrc_person`,
then run `wall-theme`. The previous shell file is backed up as
`~/.bashrc_person.bak-wall-theme-20260918` on this machine.

### Structure

- `backend/wallpaper.py`: image scanning, persistent previews, and supervised Matugen.
- `quickshell/services`: preferences, gallery, render scheduling, backend transport, and application lifecycle.
- `quickshell/ui`: transparent overlay, bounded asynchronous preview, horizontal
  thumbnail list, and appearance settings.
- `quickshell/components`: shared icon buttons, action buttons, and sliders.
- `quickshell/data`: legacy image metadata for migration and local Lucide icons.

`Picker` owns visibility and exposes `open`, `close`, `toggle`, and read-only
`status` IPC methods. `Gallery` owns filtering and selection, while
`ImageRenderService` owns bounded preview/thumbnail rendering. `FilmStrip`
submits a fresh viewport demand snapshot instead of accumulating requests from
every recycled delegate; `status` also reports the actual `Image.Ready` state
for visible cards. `ApplyService` captures the selected original path and stays
alive independently of the window.

Regenerate Quickshell fixture data and icons after updating prototype assets:

```sh
node scripts/prepare-quickshell-assets.cjs
```

Python and Pillow run the local backend. Node is only needed for asset tooling
and native interaction tests.

### Verification

Start the UI once, then run `bash scripts/check-qml.sh`. It uses Quickshell's
generated type metadata and suppresses only the known static `PanelWindow`
creation warning, which is checked at runtime.

Run backend checks with isolated temporary files:

```sh
uv run --locked python -m unittest discover -s tests -p 'backend_test.py' -v
```

Native interaction checks use a dedicated test instance and the installed
Hyprland Lua dispatcher API. Stop this picker first with
`quickshell -p quickshell kill`, then run:

```sh
node tests/run-native.cjs
node tests/run-native.cjs --broken-image
```

The tests briefly take keyboard focus and verify search, favorites, rapid
selection, concurrent apply behavior, settings controls, persistence, window
unloading, error recovery, and unchanged awww state. The runner creates a temporary
16-image library, settings, cache, and fake Matugen executable under `/tmp`; it
stops the test instance when finished and prints the artifact directory.
The passthrough check opens a temporary input probe window and verifies pointer
and keyboard routing with a Wayland virtual pointer. These checks need a C compiler,
libwayland-client, wayland-scanner, and the wlr virtual-pointer protocol XML.
Set `HYPR_WALLPAPER_POINTER_PROTOCOL` to its path if it is not in the system protocol
directory or `~/Hyprland/protocols`. Build artifacts stay under `/tmp`.
The `--broken-image` run checks corrupt-image failure and recovery.
`HYPR_WALLPAPER_OPEN=1`
opens the window immediately when running `qs` directly.

## HTML Prototype

Open `index.html` in a browser. No server or build step is required.

This is an interactive HTML/CSS/JavaScript prototype of the planned standalone
Quickshell wallpaper picker. Applying an image only changes the background
inside this page. It does not call Matugen or change the desktop wallpaper.

The thumbnail strip sits flush against the bottom and both sides of the window,
with no gaps. The central preview preserves the source image's aspect ratio
and has no frame. The toolbar supports search, favorites, and random selection.
Appearance settings and selections persist in browser local storage when available.

- Click a thumbnail to preview; use left/right arrows to move between images.
- Press Enter on the selected thumbnail to apply, or use the apply button.
- Scroll the thumbnail strip to browse horizontally.
- Move the pointer across the strip for a wave effect; disabling animations or
  requesting reduced motion keeps the thumbnails still.
- Use the heart button to toggle favorites.
- Press Escape to close; use the wallpaper button to reopen.

The 16 sample images are resized copies from `/data/Wallpapers`. To regenerate:

```sh
uv run prepare_assets.py
```

Original wallpapers are untouched. Icons are from the locally bundled Lucide
0.468.0 distribution. No network connection is needed to use the preview.
