# Settings panel

`settings/` is the Settings panel: a section list, the selected section and a help card, with its own look per style.

Settings takes 80% of the screen each way: with the screen frame on it grows out of the frame as a drawer, otherwise it drops from the centre of the bar like the other popups. It holds the section list on the left, sized to its labels, the selected section in the middle and a docked panel on the right (about 1.25 times the list's width; under the rows on a portrait or small screen) that explains the selected setting in full; the section gets the rest. Open it with `SUPER + SPACE` then `S`, `SUPER + B` then `SHIFT + S`, from the Start menu, or with `qs ipc call settings open <section>` (section ids are in `features/settings/Sections.js`).

The panel (`SettingsPanel`) holds the help card on top, describing the selected (or hovered) setting and listing the keys that work on it, and a section's preview below it; a section with no preview gives the card the whole panel. A section docks a preview with `RowsSection.preview`, never among its rows. A section that sets `gallery_band` and `wanted_width` (Style) widens the panel by what its rows leave and fills `gallery_host` under a help band of that height. A section sets `description` and `description_keys` on `SettingsPane`; `RowsSection` fills them from a row's `desc`, optional `help` (a longer explanation shown after it) and optional `keys`, and a custom pane such as Bar modules does it for its own items. Bar modules is a slim launcher: an Edit bar row that closes Settings and opens the [bar editor](../bar_editor/README.md) (Settings does not reopen), a line per bar listing the modules it shows on the popup's screen (two with a top and a bottom bar), plus the Directory module's three global switches.

The section list, the pane and the help card scroll when they outgrow the popup (the list does at 1080p): by drag, by wheel once inside a pane (in the section list the wheel steps sections instead, over the whole popup), and `j`/`k` scroll the list or pane to the selected row, which stays clear of the fades. Each fades its content out at whichever end hides more, with a small caret in the gutter beside it (`ScrollCue`, `ui/scroll/ScrollCue.qml`, shared with the browse pickers), and shows nothing while everything fits. The help card has no scroll key, since `j`/`k` belong to the pane.

| Group      | Sections                                                     |
| ---------- | ------------------------------------------------------------ |
| Appearance | Style, Wallpaper, Theme options, Theme audio                 |
| Bar        | Bar modules, Date & time, Weather, Media, Mail               |
| System     | Displays, Default apps, Power, Sessions, Lock & login |
| Input      | Typing, Keyboard, Voice, Mouse & touchpad                    |

A section's rows can sit under headings (Style: Style, Colors, Screen, Workspaces; Date & time: Format, Calendar; Default apps: Apps, File types; Power: Idle, Lid & buttons, Profiles; Lock & login: Lock, Login; Media: Visualizer, Layout, Text; Theme options: Effects, Frame & bar, Skins, Fonts, a group the current style offers nothing in left out), which the cursor skips and `{`/`}` jump between. Rows take `{ heading }` in `RowsSection`. The panel's preview follows the cursor: Style's palette card shows on its Colors rows, and Lock & login's thumbnail (above its rows) shows the login screen on its Login rows. A section can also pin something over its rows with `RowsSection.pinned`, which stays in view while the rows scroll under it (Media's live preview). Each row's value starts in one column past the section's longest label, so values stay beside their labels however wide the pane is. `Ctrl+D`/`Ctrl+U` move half a page, as in vim: half a pane of rows (headings skipped, no wrap), half the section list, or half an open list's window; a pane without a row list scrolls half a page. In an open list's INSERT mode `Ctrl+U` still clears the filter, so the half page up is a NORMAL key there.

The ids of sections since merged still open the merged one where they went (`colors` opens Style at Colors, `clock` and `calendar` open Date & time at Format and Calendar, `login` opens Lock & login at Login); `Sections.aliases` lists them.

## A settings skin

A style changes how Settings looks with a file `skins/<Style>.qml` (the style name with a capital, such as `Nes.qml`). A style with no file draws with `skins/Default.qml`, and `SettingsSkins` picks the file. A skin is a `QtObject` of three `Component` slots:

- `nav_item`: one section row. It sets `need`, the width it wants (the list takes the widest), and exposes `selected`. `reveal_selected` finds the row through `selected`, so a row without it stops scroll-to-selection. The row height is the popup's pitch, not the skin's.
- `backdrop`: behind the whole body, filling it.
- `panel_art`: over the docked panel, filling it.

`SettingsPopup` loads each slot with a `ctx` property: `st`, `text_bump`, `row_extra`, `group_fg`, `portrait`, `in_pane`, `nav_index`, `body_width`, `body_height` and `help_below` (the help text sits under the pane, not beside it); `nav_item` also gets `section`, `index` and `selected`. A skin never takes focus or keys, since `SettingsPopup` owns them. Heavy art (images, shaders, animated items) goes in `styles/<name>/widgets/`, and a skin imports only `qs.theme`, `qs.ui` and that folder. The `settings-skins` and `qml-paths` checks enforce the slots, the style names, the no-focus rule, `selected` and the imports.

## Style gallery

Settings > Style shows beside its rows one large picture of a style's real bar, Weather menu and volume OSD, over a scrolling strip of small ones. On the rows it shows the applied style. On the Style row, `l` or Enter moves into the gallery, landing on the applied style. There `h`/`l` walk the strip, `Ctrl+D`/`Ctrl+U` move half a strip, `gg`/`G` go to the first and last, `/` finds a style by name and Enter applies the style under the cursor, which stays put so another takes one move and one Enter. Esc goes back to the rows, as does `h` from the first style. A click on a small picture applies it, and the wheel over the gallery walks the strip. Moving the cursor changes nothing on the shell. The band over the pictures describes the highlighted style (and holds the palette card on the Colors rows).

A picture is a still, so it does not follow your palette or Theme options. It shows the upper part of the Weather menu, always with a made-up forecast and place, and the volume OSD moved next to it. The repo ships one of each style with the default palette and options. To see your own, shoot them again with `demo/style-pictures.sh --own` from the repo root (add style names to do only some). It writes to `style-previews/` in the Quickshell data folder (`$XDG_DATA_HOME/quickshell/`, or `~/.local/share/quickshell/`), where each picture wins over the shipped one for that style and stays as it is until you run the script again. A re-shot picture shows up without a restart; the first run of all, with Settings already open, needs it closed and opened again. A style with no picture shows its name and description instead.

`StyleGallery` draws the gallery, `StylePicture` finds and watches a style's picture, `Filmstrip` is the strip it shares with Wallpaper, and `GalleryMoves.js` holds the cursor math. A new style needs a `blurb` token, a place in `Style.order` and a picture.

## Date & time settings

Settings > Date & time sets the time format and the calendar's first day of week (under Format) and connects a calendar (under Calendar, see `features/clock/README.md`). Time format is the locale's convention (the default), 12-hour or 24-hour, and every clock follows it: the bar clock in each style, the clock popup, weather hours and the Updates, Keeptabs and notification times. Lock-screen skins with a fixed game-style clock keep their own format. First day of week follows the locale (the default), or is Monday or Sunday. An old `time_format` in `weather.local.json` is carried over once and then removed. It saves to `clock.json` in the Quickshell state folder (`$XDG_STATE_HOME/quickshell/`, or `~/.local/state/quickshell/`).

## OSD edge

Settings > Style > OSD edge (under Screen) picks the edge the volume, brightness and voice OSD comes out of: opposite the bar (the default), the left edge or the right edge, the same on every monitor. On a side edge it sits centred, with the same panel as on top or bottom. It saves to `osd.json` in the Quickshell state folder.

## Flush single windows

Settings > Style > Flush single windows (under Screen) decides whether a lone window sits flush against the screen frame (off, it keeps the gaps and rounding of any other window). It is one setting for every style, saved as `flush_single` in `style.json`, and only applies while the current style's Screen frame is on; with it off the row says so and keeps its value. Hyprland gets it through `ScreenFrameSync`.

## Workspaces

Settings > Style > Workspaces sets how many persistent workspaces a monitor gets: One monitor (default 10, so every number key from 1 to 0 has one) while only one monitor is connected, and Several monitors (default 5) for each monitor while two or more are. A change applies at once, without a Hyprland reload. Workspace numbers stay the same on dock and undock, and only the monitor showing them changes; the [Hyprland README](../../../../../hypr/.config/hypr/README.md#workspaces) has the rules. A row you have not changed shows Hyprland's current value, so a count from the machine profile reads correctly. With `persistent_workspaces = false` in the profile both rows read "off" and keep their values. It saves to `hypr/workspaces.json`.

Hidden special workspaces (on by default) decides whether the bar lists a special workspace that has windows while it is hidden, in a dimmed color. Off, the bar lists it only while it is open. It applies to every monitor and saves to `bars.json` in the state dir, only while off.

## Input settings

Settings > Input > Typing picks the mode island pickers, settings lists and type-to-search popups open in: INSERT (the default) to start typing at once, or NORMAL to start on the vim keys, where `i` or `/` starts typing. Pickers docked at the bottom follow their group instead: Browse pickers (clipboard, agents) open in NORMAL by default and Search pickers (apps, directories, projects, emoji, keybinds, choices) in INSERT, and each picker can override its group. The HyprVim prompt always opens in INSERT, the clipboard's delete mode always in NORMAL, and the lock and greeter keep their own model. Remember last search refills each picker and settings list with its last query until the shell restarts. Show hint bars (on by default) decides whether the key hint bar shows on entering a submap that has one and in Edit Bar. With it off, `i` shows the bar for that visit. It does not affect which-key. These save to `typing.json` in the Quickshell state folder (older versions called it `input.json`; the installer copies it). Which-key delay sets how long a leader key waits before its overlay shows; it is HyprVim's `which_key.delay_ms`, read once at setup, so changing it reloads Hyprland.

Settings > Input > Voice sets the "Cortana" listener (on or off now, and whether it starts at login: the same `systemctl --user start`/`stop` and `enable`/`disable` of `voxcmd-wake.service` that `voxcmd wake` makes), its sensitivity (Strict, Balanced or Relaxed; Custom when `VOXCMD_WAKE_THRESHOLD` or `_FRAMES` is set in the environment the units run with), whether it pauses while media plays (default keeps listening) and while another app is recording from a microphone (default pauses) and how much of its volume music keeps while voxtype records. The choices save to `voxcmd/voice.env` in the state folder (`KEY=VALUE` lines; see the voxcmd README), outside the stow-folded `~/.config/voxcmd`, and an environment variable of the same name still wins. The section reads that environment from systemd (the user manager's `set-environment` plus the `voxcmd-wake` and `voxtype` units' `Environment=`, not `EnvironmentFile=`), since the bar's own environment sees neither. After saving, a changed sensitivity or pause switch runs `systemctl --user try-restart voxcmd-wake` and a changed ducking `try-restart voxtype`, so only a unit that is running restarts (a voxtype restart cuts off a recording in progress).

Settings > Input > Keyboard and Mouse & touchpad set the XKB layout and variant, key repeat, pointer speed, focus follows mouse, natural scrolling, tap to click and disable while typing, plus Pointer keys (HJKL, WASD or both), which picks the keys that move the pointer in the Hyprland Cursor submap and reloads Hyprland. They save to `hypr/input.json` with the which-key delay, win over the machine profile's `input` values, and apply live through `config/input` in the Hyprland config. A row you have not changed shows Hyprland's current value. A saved `caps_escape` from an older version is ignored.

Keyboard also lists the remaps keyd applies below Hyprland, such as Caps Lock and Left Ctrl as Escape on tap and Ctrl on hold, and Tab as the vim layer on hold. They are read-only rows built at runtime from `/etc/keyd/default.conf` (installed from `system/etc/keyd/default.conf`), so they follow edits to it; Enter on the Tab row lists the vim layer's keys. They show only while the `keyd` service is active and the file is readable. To change a remap, edit that file and run `sudo keyd reload`; XKB options such as `caps:escape` do nothing for keys keyd has already remapped.

## Sessions settings

Settings > Sessions (System group) manages the layouts the launcher picker lists. Save current layout opens the overview in save mode: every window, regular and special, starts marked, `Space`/`v` and `V` unmark and mark, `Tab` switches between regular and special workspaces, and `Enter` asks for a name (prefilled with `Session N`). Nothing can be moved, closed or focused there, and `Esc` or `q` closes without saving. The windows are captured by the Hyprland side (`capture.lua`), written to `sessions.json` in the Hyprland state folder through `hypr/scripts/state-write`, and Settings opens on the new session. A saved session opens to its windows: rename it (`r`), replace its windows with the current ones (`u`, the same save mode, targeting that session), delete it (`x`), or open `sessions.json` in your Default apps editor inside your terminal (`e`, which closes Settings so the editor gets focus). `r`, `u` and `x` also work on a session's row in the list, and `x` on a window row removes that window; deleting or removing asks `y`/`n` first, like forgetting a network or Bluetooth device. A window row opens its placement (monitor and workspace, or a special workspace), command, launch delay and whether its size and position are kept. A command marked guessed was read from `/proc` and may need fixing, for example a single-instance terminal reports its server process. Lua sessions from `custom/sessions.lua` are listed read-only with a Lua marker, unless a saved session of the same name shadows them. The file is watched, so a hand edit in Neovim shows up at once; a file that does not parse blocks saving from Settings until fixed. `qs ipc call overview save_session ""` starts save mode directly, and a session name there replaces that session's windows.

## Mail settings

Settings > Mail sets how often the `mail` module asks Thunderbird for unread counts (every 1, 2, 5 or 10 minutes, default 1) whether trash and junk folders count (both skipped by default) and whether the popup shows sender and subject of the newest unread mail (off by default, hidden while recording, sharing the screen or locked). It saves to `mail.json` in the Quickshell state folder. The module itself is described in [mail](../mail/README.md).

## Media settings

Settings > Media sets the media module: what shows on its right (the cava visualizer or the track position), the fallback on battery, what the wheel does, the cava line, the container (inset, border, raised or none), whether the album art and the play/pause button show, which parts of the track text show and how, and for island bar styles whether media shows as the cava under the clock island (the default), as the module alone, or both. Strip and frame styles always show the module. The cava line used to be on the Style page; its old value in `style.json` is carried over once, and `media.json` wins from then on. It saves to `media.json` in the Quickshell state folder.

The page's rows sit under Visualizer, Layout and Text headings (`j`/`k` walk every option across them, `{`/`}` jump between headings), below a live preview pinned at the top: the bar's own media module (`MediaWell`) at about twice its size on a patch of island, drawn with the current choices, so every change shows as you make it. It shows the player that is playing, or paused on a track; with none it plays a sample track (`MediaSample`: a long made-up title and artist, bundled art, a synthetic visualizer and a moving position, and no cava process). It follows the style and the power source as the bar does: on battery the right side shows the battery fallback, the split island mode and lualine show the position, and Island styles may change nothing visible in strip and frame styles. A caption under it reads "Sample track: nothing is playing" when the sample stands in, else "Now playing" and the player's name. On a pane too narrow for it the preview shrinks to the pane's width. Scroll has no preview.

## Wallpaper settings

Settings > Wallpaper drives the wallpaper rotator (`hypr/.config/hypr/extensions/wallpaper`). The top rows switch automatic rotation, the interval and the time-of-day, season and weather folders on or off, and `Enter` on Collection types a different wallpaper folder (empty goes back to the default); each connected monitor then cycles between Automatic and Pinned. `l` or `H`/`L` on a monitor row pins the image it shows now (or goes back to Automatic), `p` pins the image showing now or unpins a pinned monitor, `Enter` goes into the filmstrip of the collection: `h`/`l` move along it (the cursor cell stays in the middle), `gg`/`G` jump to the first and last image, `j`/`k` or `Tab` switch the target monitor, `Enter` pins the image on that monitor, `p` unpins it, `/` (also on a monitor row) opens the searchable list of the collection to pin any image (the list goes in the help column, a large preview of the highlighted image fills the pane and the filter box sits at its bottom), and `Esc` goes back to the rows. `r` gives the selected monitor a new image, or every automatic monitor from the top rows, and `o` closes Settings and opens the collection in the Default apps > Directories app; a terminal app such as yazi runs in your terminal. Under the rows `WallpaperHero` draws one large preview of the cursor image with its full file name and each monitor's pin state, over the filmstrip (`WallpaperStrip.js` holds the cursor moves and centring, tested by `tests/wallpaper_strip.js`); numbered badges on a thumbnail mark the monitors that pin it. It saves only what you change to `wallpaper.json` in the Hyprland state folder, pins keyed by monitor description, and reads what the rotator is actually using from its `wallpaper-status.json`. The rotator picks the file up within a few seconds; without it running the section says so.

## Saved state files

What you set here is saved as state under `~/.local/state` (or `$XDG_STATE_HOME`). State wins over the tracked defaults, so the repo stays clean while each machine keeps its own choices. Delete a file to fall back to the defaults.

| File                                      | Holds                                            |
| ----------------------------------------- | ------------------------------------------------ |
| `quickshell/style.json`                   | Current style                                    |
| `quickshell/theme_options.json`           | Per-style option overrides                       |
| `quickshell/bars.json`                    | Bar module layout, merged over the tracked `bars.json` |
| `quickshell/hot_corners.json`             | Hot corners on or off                            |
| `quickshell/attention_marks.json`         | Workspace attention mark on or off               |
| `quickshell/audio.json`                   | Theme audio choices                              |
| `quickshell/lock.json`                    | Lock skin, tint, backdrop, music                 |
| `quickshell/greeter.json`                 | Login screen choices                             |
| `quickshell/picker_usage.json`            | Picker ranking by use                            |
| `quickshell/timezones.json`               | Extra clock zones, a JSON array of IANA names    |
| `quickshell/clock.json`                   | Time format and first day of week                |
| `quickshell/media.json`                   | Media module choices, cava line                  |
| `quickshell/mail.json`                    | Mail module poll interval, skipped folders, headers |
| `quickshell/osd.json`                     | The OSD's screen edge                            |
| `quickshell/typing.json`                  | Start mode for pickers and search popups, hint bars |
| `voxcmd/voice.env`                        | Voice choices (listener sensitivity, music ducking, type-mode pause), read by voxcmd, voxcmd-wake and voxtype-duck |
| `hypr/monitors.json`                      | Display settings, read by Hyprland               |
| `hypr/wallpaper.json`                     | Wallpaper rotation settings and per-monitor pins, read by the rotator |
| `hypr/wallpaper-status.json`              | What the rotator is doing, written by the rotator |
| `hypr/apps.json`                          | Default apps, read by Hyprland                   |
| `hypr/power.json`                         | Idle and power settings, read by Hyprland        |
| `hypr/sessions.json`                      | Saved sessions for the launcher picker, written by Settings > Sessions |
| `hypr/input.json`                         | Keyboard, mouse, touchpad, which-key delay and pointer keys, read by Hyprland |
| `hypr/workspaces.json`                    | Workspaces with one monitor and per monitor with several, read by Hyprland |

## Code

`SettingsPopup` is the panel, with its row and picker widgets (`ChoiceRow`, `PickerList`), the style gallery (`StyleGallery`, `StylePicture`, `GalleryMoves.js`), `Sections.js`, `WallpaperHero` with its `WallpaperStrip.js` cursor math, the `Filmstrip` it shares with the gallery, and the `sections/`. `SettingsNav` and its IPC handler open it. `SettingsSkins` lists the skins, and `skins/Default.qml` and `skins/Reticle.qml` draw the section rows, the backdrop and the panel art. The settings services are `DefaultAppsSettings`, `WallpaperSettings`, `HotCornersSettings`, `HyprInputSettings` and `WorkspaceSettings`. The attention mark's row (Style > Workspaces) is saved by `AttentionSettings` in `features/windows/`.
