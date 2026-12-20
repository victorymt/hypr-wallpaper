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
The preview sits above a translucent dark toolbar and thumbnail strip. Surrounding
space is transparent and passes pointer input to the desktop or windows below.
The picker stays open while browsing; successful application closes it only if
the selection and window session have not changed. Keyboard focus follows clicks: click the picker to use
Esc, Ctrl+F, and arrow keys, or another window to type there. Esc dismisses settings
first, then the picker. Arrow keys browse images outside search and settings.
The bottom toolbar contains image details, navigation, favorites, apply, settings,
and close; it wraps into two rows on narrower screens. Settings open above it.
Settings offer three fixed accents (`mint`, `ice`, `rose`) and an automatic
option (自动, `wallpaper`) that follows the selected image's primary color.
Existing preferences are preserved. Shared colors, radii, and the local Adwaita
Sans font are defined in `quickshell/services/Theme.qml`.

When space permits, the toolbar previews the selected image's primary, secondary,
tertiary, background and text colors. Hover over the dots for hex values.
These match the local Matugen star-panel template. In star-panel choose 跟随壁纸
to receive the new theme when the wallpaper is applied.

Hovering a thumbnail temporarily crossfades to a preview at its own aspect ratio.
Moving to the toolbar or pressing Enter once during hover restores the selection.
Clicking a thumbnail selects it without repositioning the strip. Hover alone
never samples colors or changes the wallpaper.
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
thumbnails under `/data/cache/hypr-wallpaper` by default, and applies the selected original
file with `matugen image`. Matugen's configured `awww` command and post-hooks
remain the single source of truth for wallpaper and application theme updates.

Install `uv`, Python 3.11+, Quickshell, and Matugen first. The first `launch.sh`
invocation uses `uv sync --locked` to install Pillow in `.venv`.
`HYPR_WALLPAPER_PYTHON`, `HYPR_WALLPAPER_CACHE`, and
`HYPR_WALLPAPER_MATUGEN` are available for isolated tests or alternate installs.
After the selected preview loads, a 160 ms debounce precedes
`matugen --dry-run -j hex image` on the original file. GNU `timeout` limits
sampling to eight seconds. A failed preview leaves Apply available. Refreshing
or reopening clears the in-memory palette cache. Setting `HYPR_WALLPAPER_MATUGEN`
disables sampling unless `HYPR_WALLPAPER_PREVIEW_MATUGEN` explicitly points to a
Matugen executable with dry-run support.

An application task is serialized with a user-level lock and times out after two
minutes; failures remain visible in the picker and include a bounded diagnostic.
The most recent Matugen result is stored in the cache's `last-apply.json`.

The image backend has a 10-second startup deadline, a 120-second scan deadline,
and a 30-second render deadline. Request deadlines start when requests are sent.
If it exits, times out, or returns an invalid protocol response, pending requests
finish with an error and rendering pauses. Click refresh, retry, or close and
reopen the picker to start a fresh session. Scrolling and changing selection do
not restart a failed backend. Old session responses cannot overwrite new results.
A corrupt image is a per-image error and does not stop the backend. Image backend
failures do not interrupt a separate Matugen application task.

JPG, JPEG, PNG, WebP, and GIF files are scanned recursively; GIF previews use the
first frame. Thumbnails and previews are generated lazily, with the visible
viewport prioritized and a loading placeholder shown while a thumbnail is being
prepared. Reopening the picker or clicking refresh rescans the library.
Favorites and the last selection use absolute paths; older numeric preferences
are migrated using the prototype's image names.

Preview border, border width and corner radius update the displayed image
immediately and persist with the other appearance settings. Radius remains active
when the border is disabled. The settings heading stays fixed while the controls
scroll; Tab and Shift+Tab keep the focused control visible.

F5 refreshes the library, including while the search field has focus. Errors have
a **问题详情** (problem details) button with the complete available diagnostic,
selectable text and a copy action. Library and preview errors can be retried there.
Home/End and Page Up/Page Down scroll the diagnostic text from the keyboard.
Apply errors are retried with the main apply button after closing details. A failed
settings write offers **重试保存**; a failed read displays its cause and suspends
saving for that process session, so defaults cannot replace unread settings.
Fix the file and restart the picker process to resume persistence. Escape
closes details first, then settings, then the picker, restoring the originating
control's focus when possible.

Reload the updated function in an existing terminal with `source ~/.bashrc_person`,
then run `wall-theme`. The previous shell file is backed up as
`~/.bashrc_person.bak-wall-theme-20260918` on this machine.

### Structure

- `backend/wallpaper.py`: image scanning, persistent previews, Matugen application policy, and the JSON/CLI entry point.
- `backend/process_runner.py`: process-group termination, timeouts, bounded output, and signal cleanup.
- `quickshell/services`: preferences, gallery, render scheduling, backend transport, and application lifecycle. `RequestState.js` and `RenderQueue.js` contain the production lifecycle/queue logic without Qt or process dependencies.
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

`FilmStrip` combines `GalleryToolbar` and `ThumbnailCarousel`. The carousel owns
scrolling and visual indexes, submits viewport demand snapshots, and renders
`ThumbnailCard` components. Cards receive presentation data and emit interaction
and decode signals; they do not select images or request backend work themselves.
IPC `status` retains its existing fields and also reports `backendState`,
`backendError`, and `pendingRequestCount`. Visible thumbnail snapshots include
their `x` position relative to the list viewport and `width` for diagnostics.
The additive `ui` snapshot reports panel state, focus, control bounds, preview
geometry/style and current errors. It contains plain data and is cleared when
the window unloads.

Regenerate Quickshell fixture data and icons after updating prototype assets:

```sh
node scripts/prepare-quickshell-assets.cjs
```

Python and Pillow run the local backend. Node is only needed for asset tooling
and tests.

### Verification

Start the UI once, then run `bash scripts/check-qml.sh`. An optional argument
selects the generated type metadata directory: `bash scripts/check-qml.sh /path/to/vfs`.
Missing metadata is reported as checks not run, with a nonzero exit code.
The check suppresses the known static `PanelWindow` creation warning; two local
annotations account for the installed metadata's missing `QProcess::ExitStatus`.
Window creation and process exit handling are exercised by native tests.

Run backend checks with isolated temporary files:

```sh
UV_CACHE_DIR=.uv-cache uv run --locked python -m unittest discover -s tests -p '*_test.py' -v
node --test tests/*_test.cjs
```

The Node tests load the production JavaScript modules and inject a deterministic
clock/transport, covering deadlines, stale replies, recovery, priority, generation
isolation, and concurrency limits without a desktop session.

Native interaction checks use a dedicated test instance and the installed
Hyprland Lua dispatcher API. If this picker is already running, stop it with
`quickshell -p quickshell kill` first. The runner refuses to stop an existing
instance itself. Run these commands sequentially:

```sh
node tests/run-native.cjs
node tests/run-native.cjs --palette
node tests/run-native.cjs --broken-image
node tests/run-native.cjs --backend-failure
node tests/run-native.cjs --ui
node tests/run-native.cjs --ui-read-error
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
The `--palette` run uses separate preview and application fixtures to check
late responses, refresh and reopen, missing colors, and keyboard accent selection.
The `--broken-image` run checks corrupt-image failure and recovery. The
`--backend-failure` run injects scan/render exits, malformed replies, and a real
30-second render timeout, then checks manual recovery without restart loops.
The `--ui` run checks actual preview styling, settings focus visibility, F5,
long diagnostics, clipboard copying and settings write recovery; `--ui-read-error`
checks read diagnostics without a save action. UI screenshots are saved in the
printed artifact directory. Clipboard checks require `wl-copy` and `wl-paste`
and restore the previous clipboard representation after copying. Visual checks
target the current 2560×1600 display at 133.33% scale (1920×1200 logical pixels).
For focused reruns, `--ui-details` checks diagnostic scrolling/copying/recovery,
and `--ui-save-error` checks settings write recovery with both existing and missing
configuration files.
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
