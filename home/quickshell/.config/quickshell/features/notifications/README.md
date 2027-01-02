# Notifications

`notifications/` holds `NotificationState` (history, toasts, Do Not Disturb), its IPC handler, `NotificationMarkup.js` and `NotificationRows.js`, the notification center popup with its header button and cards, and the toasts with their card.

Notification history is kept in memory only (the last 100) and is gone when the shell restarts. The Do Not Disturb flag is saved as `{ "dnd": true }` in `notifications.json` in the Quickshell state folder (`$XDG_STATE_HOME/quickshell/`, default `~/.local/state/quickshell/`).

`qs-ipc call notifications history <count> <app>` prints that history as a JSON array, newest first: the newest `count` entries (`0` or less for all), only those from `app` when it is not `""`. Each entry is `get_last`'s fields plus the time it arrived, its urgency and whether the center has been opened since:

```json
[{"time": "2026-10-12T14:03:07.512Z", "app": "voxcmd", "summary": "voxcmd failed", "body": "Lock", "icon": "", "urgency": "normal", "read": false}]
```

Transient notifications (`notify-send --transient`) are shown as toasts but never kept, so the history holds only notifications sent without that hint; voxcmd, for one, sends only its errors that way. Notifications an app closes or replaces leave the history too.

## Toasts

`NotificationToasts.qml` shows the newest five toasts at the top right. With the frame on, the screen is the one focused when the stack opens and stays through the show; floating cards follow the focused screen.

- **Frame on:** the stack is one drawer (`ui/frames/TransientDrawer.qml`, pocketed against the right band) that grows to the stack's height over 190 ms and folds over 120 ms. A card added or removed, or one arriving mid-fold, retargets the same depth (`Behavior on extent`) rather than restarting it. Cards take no arrival art (`in_drawer` in `NotificationToastCard.qml`), fade out when closed, and share the drawer's material, split by a rule, except in the styles that give each toast a face of its own (below). The window is five tall cards deep, or what the frame leaves; a stack taller than that clips its last card and drops none. It may overlap the OSD at the top right, with no offset. A switch of the frame or the bar edge while shown restarts the drawer from closed.
- **Frame off:** floating cards at 8 px from the corner. In most styles a card plays the style's arrival (`toast_enter`), fades out when closed and jumps when the stack changes. Four styles move the whole stack (below).
- **Input:** the window's mask is the drawer body, so clicks and hover reach the cards while the rest of the window is click-through. Cards slide under a still cursor while the drawer moves, so hover is ignored then and settled once afterwards (`ToastExtent.hover_action`): a card still hovered pauses its countdown, and one the cursor has left resumes it from the full interval.
- **Keys:** `toast_focus` holds the keyboard only while the window is shown; the fold ends it.

### Floating motion

Four `toast_enter` values also set how a floating toast leaves and how the others make room. They play on AC power; on battery these toasts only fade, as in the other styles. Any style can borrow one in Theme options.

| Value | Style | Arrives | Leaves | Others move |
| --- | --- | --- | --- | --- |
| `window` | FF7 | opens from its middle, empty, then the text at once | the same, backwards | straight, 110 ms |
| `hud` | Half-Life | at once and lit, the light drains off | dims in one step, then its place closes | 140 ms |
| `drift` | Modern | drifts in from the screen edge | drifts back out | 260 ms |
| `cells` | Neovim | uncovered from the right, a character cell at a time | the same, backwards | by text rows, 130 ms |

The state drops a toast at once, however it goes (a click, a key, its timer, its app). Only its card stays until it has played its way out, and that card takes no clicks or keys. A new toast waits until the others have cleared its place. A style switch, the frame or a pulled plug mid-motion puts every card in its place at once.

### Style faces

Some styles draw a toast the way their own windows look, floating and in the drawer alike:

| Style | Toast | Critical |
| --- | --- | --- |
| NES | the double-border window | thicker red rings |
| SNES | the center's blue speech box, with the app as the speaker | red border |
| Game Boy | the center's pixel-bordered box | header text |
| PSX | a title strip with the app name | header text, and a red outline when floating |
| Terminal | the app name in a title tab | red tab |

In the drawer, a critical Oasis toast also has a red bar on its left edge. On a keyboard-selected Modern or Neovim toast the unfocused actions get a dark fill.

### Reticle toasts

With `card_layout: "reticle"` each toast is a mini bracket popup (`styles/reticle/widgets/ReticleToast.qml`): a title strip with the index, the app name and a level chip (NEW, LOW or CRITICAL), the summary, up to three lines of body, then `[Enter] Open`, `[D] Dismiss` and one keyed button per app action, with the time at the right. Every chip uses the accent and only a critical toast uses the error color, for its chip and its left edge. There is no timer bar. In the drawer the cards split on rules and draw no brackets; with the frame off each floats with its own four corner brackets.

An app action takes a color by its meaning (`ui/keys/ActionKind.js`, tested by `tests/action_kind.js`): green on the border and label for accept, ok, yes, confirm, allow, approve, join and answer, red for reject, cancel, decline, deny, dismiss, no, ignore, block, delete and remove, plain otherwise. Words match whole and without case. The label decides and the identifier counts only when the label matches no list. Red wins on a mixed label. A negation (`not`, `never`, `n't` with a straight or curly apostrophe, `dont`) makes the whole text red, so "Don't allow", "Not now" and "Don't block" are red. A focused button keeps its accent border. Reticle only; the other styles keep plain chips.

On a focused stack, `1` to `9` run the selected toast's nth app action, `h` and `l` move between Open and the actions, `Enter` runs the focused button and `d` dismisses.

## Center

`NotificationsPopup.qml` shows the history on the tabs All, Apps and Critical, newest first or by app name (`[` and `]`). With `popup_layout: "reticle"` it opens on Apps, one row per app with a count box (error color while the app holds an unread critical notification), and the app of the latest activity open in place. One app is open at a time.

`j` and `k` move over the rows, `l` or `Enter` opens an app and `h` folds it, `Enter` on a note opens it, and `d` or `x` dismisses the note or, on an app row, the whole app with no confirm. `l` on a note with app actions moves onto them. `1` to `3` pick a tab, `t` toggles Do Not Disturb and `C` clears all, as in the other styles.

## Code

- `NotificationState.qml`: history, toasts, the toast timers and focus, Do Not Disturb and the digit-key action (`invoke_toast_action_at`).
- `NotificationToasts.qml`, `NotificationToastCard.qml`, `ToastExtent.js`: the toast window, which places the cards; one card, which plays its own motions; the drawer's depth and the stack's places. `tests/toast_motion/` changes the stack mid-motion. The card picks its face by `card_layout` and loads `ReticleToast` for the Reticle one.
- `ToastHead.qml`: the title strip or tab of a style with `toast_head`.
- `NotificationsPopup.qml`: the center, its rows, keys and clear sequence. `NotificationsReticle.qml` is its Reticle body.
- `NotificationRows.js`: the digit-key action lookup and the Reticle center's rows, tested by `tests/notification_rows.js`.
- `ui/keys/ActionKind.js`: the action color kind for the Reticle buttons, shared with the style layer.
- `styles/reticle/widgets/`: `ReticleToast`, `AppGroupRow` and `ReticleNote`.
