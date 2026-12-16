# Tray

The tray popup lists the apps in the system tray (StatusNotifierItems). Enter activates an app, or focuses its window if it has one; `m` opens its menu, and middle click sends it a secondary activate.

The tray is a list or an icon grid. Theme options > Tray layout picks it (`tray_layout`: follow the popup grid, list or grid); the default follows the Popup grid (`Style.grid`), which is on under Reticle. Each grid cell is a `GridTile`, so it takes the style's frame look. Both layouts list an app's menu inline, under the app list (classic, drawn like the app rows) or under the icon grid: `j`/`k` move, Enter or a number key picks a row, and `h` goes back to the grid. A row with a submenu (`›`) opens that submenu in the native flyout.

The popup is never taller than 60% of the screen height (header and footer included, with a 120 px floor for the list on a small screen). A longer list scrolls: the cursor keeps its row in view as `j`/`k` or the mouse wheel move it, and a fade and caret mark the hidden edge. This covers the Reticle grid, the classic app list and the inline menu in both. A submenu still opens in the native flyout, which does not scroll.

A picked menu row, and Enter on an app, run once the popup has closed, like every popup action that can open a window, so the app's window gets the focus. An app with no window yet is activated, then focused 400 ms later; a second click inside that time moves the refocus to the second app.

## Code

- `TrayPopup.qml`: the popup, its keys and both layouts. `grid_layout` (from `Style.tray_grid`, see `FrameTokens.tray_grid_on`) picks the grid; the title, footers and inline menu look follow `popup_layout`.
- `TrayMenu.qml`: the singleton that holds the app menus (the inline view's entries, a pick waiting for the popup to close, the native flyout, and the window focus after an activation). It outlives the popup, which is destroyed after it closes, so a pick or a refocus still reaches the app. Start here for anything about menu entries or the flyout.
- `ReticleTrayGrid.qml`, `TrayInlineMenu.qml`: the icon grid (any style, each cell a `GridTile` with that style's border, corner profile and ring, two columns when a cell cannot fit an app name) and the inline menu list (both layouts, styled by `classic`), views over the popup's state. The popup keeps its layer surface at the 60% cap (`reserve_height`) so opening a menu only grows the drawn panel.
- `ReticleTray.js`: the grid's column count, the menu-list maths and the tray-item-to-window match, tested by `home/quickshell/tests/reticle_tray.js`.
- `.claude/skills/shadow/shadow.sh tray` runs fake tray apps in a shadow bar that log every menu event they get, to check that picks reach the app.
