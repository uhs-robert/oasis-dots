# Workspace overview

`overview/` holds the workspace overview (`Overview`, its frame, tiles, search list and aim overlays, `Voice.js` for the voice snapshot) and the saved-session store (`Sessions`, `SessionJson.js`).

In the workspace overview, `[`/`]` cycle windows, `Tab`/`Shift + Tab` toggle the special workspaces, `s` picks a whole screen, `w` sends the selected workspace to a monitor (pick it like `s`, `Enter` confirms) and `W` swaps its windows with another workspace's (move to it, `Enter` confirms), `f` toggles the view and `/` searches windows by class, title or workspace. Leader+T opens the [windows picker](../launcher/README.md#windows), not this search; `overview.search` (`qs-ipc call overview search`) still opens the overview searching, on the window before the focused one. Save mode (from Settings > Sessions) is the same overview with every window marked and no moving or closing. The share picker is the same overview with only shareable windows; there `r` opens the region selector, and Esc in it comes back.

## Workspace overview and voice

Voice drives the open overview through two things only: a snapshot file it publishes and one IPC entry, so voice and keys run the same functions. The voxcmd side is the Overview integration (`home/voxcmd/.config/voxcmd/README.md`).

- `$XDG_RUNTIME_DIR/voxcmd/overview.json`, rewritten (60 ms debounce) whenever the model, the marks or the mode change, and `{"version":1,"open":false}` while closed: `{version, open, special, marks: [address], monitors: [{id, slot, horizontal, vertical, focused}], items: [...]}`. A window item is `{n, kind: "window", id: address, label, workspace, monitor, marked}`, a workspace item `{n, kind: "workspace", id, label, workspace, monitor, marked: false, windows, shown}` (`id` and `workspace` are the id as a string, or `sp:<name>`). `n` for windows counts from 1 by monitor slot, workspace order and reading order; for workspaces it is the id (the position in hjkl order in the special view). `horizontal` (`left`, `middle`, `right`) and `vertical` (`top`, `middle`, `bottom`) come from the monitors' geometry (`features/overview/Voice.js`: rows by vertical position, then columns within a row) and are empty while there is one row or column to tell apart; `slot` is the `SUPER + CTRL + n` slot, 0 when unknown.
- `qs ipc call overview act <verb> "<args>"` returns `ok` or `error: <why>`. Window arguments are addresses; with none, `move`, `send` and `close` take the marks, or the selected window when nothing is marked, as `m` and `x` do. `mark`/`unmark <addr...>`, `clear`, `close [addr...]`, `focus <addr>` (closes the overview), `move <workspace> [addr...]`, `send <monitor> [addr...]` (to its visible workspace), `workspace <ref>` (focus, closes the overview), `workspace_to_monitor <id> <monitor>`, `swap_workspaces <ref> <ref>` (every window of one trades places with every window of the other) and `close_overview`.
- While voxcmd has a voice session of kind `overview` open (`VoxSessionState`), every window shows its `n` in a bordered badge at its bottom left, after a window glyph (nf-fa-window_maximize), and workspace chips read "WS n" (numeric names only). A marked window shows only its check badge at the top right while the numbers show, with no mark-order number.
- `w` and `W` call the same `move_workspace_to_monitor` and `swap_workspaces` the `act` verbs do.

## Code

- `Overview.qml` is the workspace overview: the full-screen window, its model, keys, marks, search, help and the share and save modes. `OverviewIpc.qml` is its `overview` IPC target. `OverviewFrame.qml` draws the style's panel around it. `SessionNamePopup.qml` is the save mode's name field.
- `Layout.js` places the groups like the real monitors, or in the filmstrip view. `WorkspaceTile.qml` draws one workspace with its windows. `SearchList.qml` is the ranked match list for `/`.
- `OverviewWindow.qml` and `MonitorGroup.qml` are the peak skin's window rectangle and monitor panel, drawn only here.
- `ScopeAim.qml` (PS1), `LockAim.qml` and `AmmoCounter.qml` (GoldenEye) are the style overlays on the selected window.
- The `peak` overview skin (`overview_skin: "peak"`, set by the Peak style and borrowable by any other) draws each workspace as a `CardSlot` with its windows as outlined rectangles (`OverviewWindow.qml`) and each monitor as a bracketed hairline panel (`MonitorGroup.qml`). Each window shows its thumbnail (inset 1 px, 3 px when selected or swapped) under its label and badges, none below about 12x10 px and none on the carry ghost. It shows a workspace name only for a named workspace. The gates are `peak` in `WorkspaceTile.qml` and `peak_skin` in `Overview.qml`; with another skin every gated item draws as before.
- `Voice.js` builds the voice snapshot described above.
- `Sessions.qml` and `SessionJson.js` read and write the saved sessions in `sessions.json`.
- voxcmd's `home/voxcmd/tests/run-overview.sh` covers the voice contract against a fixture snapshot.
