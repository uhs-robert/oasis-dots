# Popups

`popups/` holds the popup framework: `Popups` (which popup is open) and its IPC handler, the `Popup` base window with its title, keys, decor, key help, footer, title strip, style frames, `PopupWarm` (the early map of a window), `Slider`, `ReticleSystemBody` (the column body of a Reticle system popup) and `ReticleSectionLabel` (its ruled section label) in `frames/`, `Tooltip` and `TooltipShelf`, `Confirm`, its IPC handler and `ConfirmPopup`, `LazyPopup`, `PopupScrim` and the `WhichKey` overlay.

## Frame drawers

With the screen frame on (`features/bar/README.md`, "Drawers"), a bar-hung popup is a drawer instead of a hung panel: `Popup.qml` places its window against the frame's seam (ignoring the exclusive zones), draws it with `DrawerShape` in the frame's material, and slides the body out of the seam with the content riding along. A centre popup has a fillet at each end; a left or right island's popup has a pocket against that side band. The accent line, drop shadow and the style's own panel fill and border give way; the title, LCD and other inner decor stay, and the panel's own dither and scanlines are off: `DrawerShape` draws the frame's instead (`features/bar/README.md`, "Drawers"). With translucent islands the drawer takes their opacity too: it fills only the hole, and the frame and the bar's strip leave their rim and inset line out under the drawer's window (`ScreenFrames.drawer_windows`, drawn round it by `GapClip`) so the join is one fill, not two stacked. A drawer in a style with the handheld shell keeps its rim and inset line only along the mouth and fillets, not round the body. The gameboy handheld shell inside a drawer is interim: it still covers the rim and its rounded top corners leave notches at the mouth, until the gameboy drawer look is decided from screenshots. Clicks outside the visible body, fillet corners included, pass through. `settled` and `closing` keep their meaning: the slide is the same `drop_progress` run, and the accent-line step takes no time. A docked popup (`dock_bottom`: the picker opened without an island, and the hyprvim prompt) is a drawer on the bottom edge: it hangs from the bottom bar's strip seam, or the bottom band without one, with a pocket at both ends and the whole hole as its width. Passive tooltips are not drawers yet, and with the frame off nothing changes.

The which-key HUD (`WhichKey.qml`) is a drawer too, from the edge its payload `position` names: `top-*` hangs from the top seam (the bar strip under a top bar), `bottom-*` from the bottom one; `*-left` and `*-right` pocket against that side band and fillet at the other end, `*-center` fillets at both. A plain `center` names no edge and hangs from the bottom like `bottom-center`; a monitor without the frame keeps the floating placement for every position. It grows out on show (190 ms) and folds back on hide (120 ms), starting from the payload's load so the previous payload never flashes; a show during a hide reverses from where it is, and a change of screen or position restarts from closed. `hide_now` is instant only without the frame. Placement, end kinds and the translucent window publish are shared with `Popup.qml` through `ui/frames/DrawerGeometry.js` (`place`, `window_rect`, `end_kinds`) and `DrawerWindowPublisher.qml`; the HUD and the OSD take them through `ui/frames/TransientDrawer.qml`. In the goldeneye style it keeps its panel corner decor as a drawer, like a bar popup.

The volume, brightness and voxtype OSD (`features/osd/Osd.qml`) is a plain-centre drawer on the edge opposite the bar (bottom with a top bar, top with a bottom bar), flush on the seam with no gap. Settings > Style > OSD edge (`OsdSettings`, `osd.json`) can pin it to the left or right edge for every monitor: it then sits centred down that edge with the same horizontal panel (`TransientDrawer`'s `edge`; the body runs panel-height along the edge and grows panel-width out), and the floating pill follows the edge too, resting 72 px plus its 10 px slide in from that side (as it does from the top and bottom). It grows out over 190 ms and folds back over 120 ms, with no fade (the frame would show through); a trigger during the fold reverses it from where it is, and a voxtype OSD holds the drawer open until recording and transcribing end. Its content (volume, brightness, voxtype) sets the drawer's width, so the window resizes when the content switches mid-show. It stacks above a centre which-key on the same slot, and with translucent islands the which-key shows through. A monitor without the frame keeps the floating pill, its 72 px gap and 140 ms fade. `settled` and `closing` keep their meaning.

The submap hint bar (`features/submap_hints/SubmapHintBar.qml`) is a plain-centre drawer on the edge opposite the bar, like the OSD, through `TransientDrawer`, in the window it shares with the Edit Bar hints (`features/bar/HintDrawer.qml`); it stays hidden while the which-key HUD is open, and while `i` has hidden it (until the submap changes). It grows and folds with the shared 190 ms and 120 ms animations and stays mapped until the fold ends, holding the last hint so the plate keeps its content. A change of the bar edge or of the frame restarts it from closed. A monitor without the frame keeps the floating plate (`HintPlate`) and its 24 px gap. A monitor with a top and a bottom bar has no free edge, so the hint bar sits just above the bottom bar: a drawer out of its strip, or the floating plate 24 px above it.

The notification toasts (`features/notifications/NotificationToasts.qml`) are one drawer for the whole stack, pocketed against the right band at the top. Unlike the OSD and which-key, whose windows take no input, its body takes clicks and hover, and the rest of the window (fillet corners, the depth not yet grown) passes them through. Its depth eases to the stack's height, so adds and removals never restart it; see the notifications README, "Toasts".

## Visor views

Under a style whose `popup_views` token is `"visor"` (Metroid), a popup menu that has a visor view draws it in the brow visor: an arched brow by the bar, sides leaning in, a notched chin, 352 px wide. The other menus keep their layout. The outline is straight-sided beside a left or right bar, mirrored over a bottom bar, and gives way to the plain drawer when the screen frame is on.

A menu declares its view on its `Popup` and draws it, in place of its other layouts, while `visor` is true:

| Property | What the menu sets or reads |
| --- | --- |
| `has_visor_view` | Set true. The popup then takes the outline, a fixed width (no island minimum) and its own heading in place of the title and footer |
| `visor` | Read it: true while the view should be drawn |
| `visor_left`, `visor_right` | The side meters, `{ label, from, to, hot }` with every field optional, or null. `from` to `to` is the lit run, 0 at the bottom; `Visor.list_window(first, shown, total)` gives it for a scrolled list |
| `title`, `body_height` | As for any popup. The view fills the content area, which is the 280 px column, so give it no margin of its own |

Search (`/`), key help (`?`) and the shared keys work as usual; the popup draws the search line and the key list in the visor's own form, inside the column. The key list comes from `key_help`, like any popup's. `features/system/VisorSystem.qml` is the first view.

The kit, in `styles/metroid/widgets/` (`import qs.styles.metroid.widgets`):

| Item | Interface |
| --- | --- |
| `Visor.js` | `unit(font_size)`, `text_px(n, font_size)`, `colors(Style.pal)` (the colour roles), `list_window` |
| `VisorQuestion` | `question`, `yes_label`, `no_label`, `yes_keys`, `no_keys`, `accepted`, `declined`: a yes/no question in place of the key rows |
| `VisorTabs` | `tabs` (`{ label, keys, weight, danger }`), `current`, `cap`, `picked(index)`: the row of tab plates |
| `VisorText` | `size` (px at default text), `tone` (a colour role), `tracking`, `digits` (number font), `weight`, `baseline_at` |
| `VisorSection` | `label`, `note`: a heading with a rule |
| `VisorDial` | `value` 0 to 1, `hot`, `inner`, `outer`, `cells`, `from_deg`, `to_deg`; children draw over it |
| `VisorBar` | `value` 0 to 1, `cells`, `hot`, `mark`, `arrows`, `on_cursor` |
| `VisorPlate` | `look` (`"cursor"`, `"on"`, `"danger"`, `""`), `cut`, `activated`; children draw on it |
| `VisorButton` | a plate with `keys`, `label`, `toggle` (`"on"`, `"off"`), `strong`, `danger`, `dim`, `activated` |
| `VisorKey` | `key`, `on_cursor`, `danger` |
| `VisorPip` | `on`, `lit_color` |
| `VisorEmpty` | `text`, `hint`, `failed`: the empty state |

`VisorHeading`, `VisorTicks`, `VisorSearch` and `VisorKeyHelp` are drawn by the popup, not by a view. Sizes in a view are px at the default 16 px text: multiply geometry by `Visor.unit(st.font_size)`, which only grows the layout, and let `VisorText` size the text. Read `st` from `Style.for_item(root)`.

## Hover-open

`HoverPopup.qml` (state machine in `HoverPolicy.js`) opens a bar module's popup after 300 ms of hover and closes it 250 ms after the pointer leaves both module and popup (900 ms, `bar_grace`, while the pointer is still over the bar, so a slow sweep to the next module swaps instead of closing; leaving the bar restarts the 250 ms); a click or a press inside pins it. Hover never opens a popup over a pinned one or one opened by key or IPC, which count as pinned. `BarModule` owns one helper per module (`hover_popup`, `hover_ready`; hover is always on) and routes `toggle_popup()` through it. A hover-opened popup takes no keyboard (`Popups.keyboard_off`), because Hyprland would move pointer focus off the bar and end the hover; pinning it (a click on the module or a press inside) asks for the keyboard (`grab_keyboard`), so Escape and the popup keys work at once. Bar README lists the modules that opt in.

Two helpers can share a popup name (the lualine cava slot and `media`, `system:cpu` and `system:memory`), so `Popups.hover_owner` names the one that hover-opened it. A helper that sees its popup open with no owner takes it for an outside open and pins, so the owner is cleared only after `open_name` has moved: `close()` clears it last, and a helper's pinned open clears it after `Popups.open()` (every other `Popups.open*`, from a key or IPC, clears it too; a helper passes `keep_owner` to keep its own). Moving from one module onto another while the first one's popup is hover-open swaps it in place after 60 ms (`swap_delay`; a module the pointer only crosses is skipped): the helper sets itself as owner, then calls `Popups.open(..., swap)`, and the old helper finds its popup gone and goes idle without closing anything. `Popups.swap_from` names the two popups; the outgoing window fades out instead of folding up and the incoming one skips the accent line and grows along its drop from the outgoing one's drawn extent while its content fades in. Each popup is its own layer surface under its own island, so the swap does not slide across between them. A popup on another monitor closes and reopens as before. Two same-name helpers on one island hand the owner over and the popup stays; on different islands (the cava slot and the Media module) it closes and reopens, since an open window keeps its island.

A popup in a screen-frame drawer maps its window 30 to 220 ms after `visible = true`. So 90 ms into the open delay (`warm_delay`, so a pointer sweeping across the bar builds nothing) the helper asks `Popups.warm` (name, anchor, screen) to map the drawer early. The popup is built by its `LazyPopup` and `PopupWarm` (in `frames/`) maps its window empty: `no_input` mask, no keyboard, no fillets and no published cutout (`Popup.warmed`), so the open that follows finds it mapped. Leaving the module before the delay ends, any other open, `close()` and mains power lost clear the warm and unmap the window. An open of the same popup keeps it, and a second warm of the popup from another module or screen re-latches its placement (another screen unmaps and maps the window again, since a mapped layer cannot change monitor). No warm starts while an `after_close` queue waits, because a warm window's unmap sends the same `closelayer` the queue waits for. A screen with no frame and battery never warm. The static burst and the slide need no change of their own: `LockOn` already waits for the window to be shown, and Qt does not advance the slide before the window is exposed.

The popup reports the pointer over it from two `HoverHandler`s, one on the panel and one on the content (`reveal`), because hover stops at the first control that accepts it (the seek bar, a `TransportButton`) and the panel's handler then reads false.

## Keys

Every popup uses the same keys. `?` shows the full list for the popup you're in.

| Key              | Action                                   |
| ---------------- | ---------------------------------------- |
| `Tab` / `Shift + Tab` | Next / previous tab                 |
| `1`-`9`          | Jump to a tab                            |
| `[` / `]`        | Previous / next sub-view at the bottom   |
| `j` / `k`        | Move down / up                           |
| `h` / `l`        | Change a value, or move left / right     |
| `gg` / `G`       | First / last row                         |
| `/`              | Search, `n` / `N` for next / previous match |
| `Ctrl + h` / `l` | Walk to the neighbouring bar popup       |
| `Backspace`      | Back to the popup you came from          |
| `?`              | Key help                                 |
| `q` / `Esc`      | Close                                    |

A popup with only one level of views answers both `Tab` and `[`/`]`. In the clock popup, `Tab` and `[`/`]` cycle the time zones. `h`/`l` and `j`/`k` move the cursor by a day and a week, `Shift` + `h`/`l`/`j`/`k` by a month and a year; `Enter` opens the cursor day's events, `n`/`N` jump between days with events, `o` and `e` open Calendar and `c` creates an event (see [Clock and calendar](../clock/README.md)).

Console styles draw controller buttons in place of keys in the footers and help. Each console is one entry in `ui/keys/KeyHints.js` (`controllers`): the path of its button component (`<console>/File.qml`, under `styles/<console>/widgets/`) and the key to button map. A button component is an `Item` with `button` (a name from the map), `size` and, for the Game Boy shades, `shades`.

The main binds that open things (the leader is `SUPER`):

| Bind                                  | Opens                                              |
| ------------------------------------- | -------------------------------------------------- |
| `SUPER + B`, then a letter            | A bar popup (`S` Start, `SHIFT + S` Settings, `N` notifications, `V` volume, `W` weather, `C` calendar...) |
| `SUPER + SPACE`, then a letter        | The same popups, with `S` Settings in place of Start |
| `SUPER + /`                           | Keybinds picker for the current submap             |
| `SUPER + O`                           | Apps picker                                        |
| `SUPER + SPACE` then `SPACE`, `SUPER + G` then `A` | Agent sessions picker                 |
| `SUPER + T`                           | Workspace overview with window search (`SHIFT` carries the focused window to a workspace and follows it) |
| `SUPER + CTRL + V`                    | Clipboard picker                                   |
| `SUPER + CTRL + SPACE`                | Directory picker                                   |
| `SUPER + E`                           | Emoji picker                                       |
| `ALT + TAB`, `SUPER + TAB`            | Workspace overview (also the top-left hot corner)  |
| `Print`, `SUPER + I`                  | Screenshot and recording tool                      |
| `SUPER + [` / `]`                     | Previous / next notification toast, else take the keyboard back for the open popup, else floating window |
| `ALT + GRAVE`                         | Tmux windows picker                                |
| `SUPER + Z`                           | Zoom                                               |
| `SUPER + P`                           | Color picker                                       |
| `SUPER + U`                           | Restore the last closed window                     |
| `ALT + M`                             | Mute                                               |

All binds live in `home/hypr/.config/hypr/keymaps/`.
