# Tray

The tray popup lists the apps in the system tray (StatusNotifierItems). Enter activates an app, or focuses its window if it has one; `m` opens its menu, and middle click sends it a secondary activate.

Most styles show an app's menu as a native flyout beside its row. Reticle lists the menu under its icon grid instead: `j`/`k` move, Enter or a number key picks a row, and `h` goes back to the grid. A row with a submenu (`›`) opens that submenu in the native flyout.

A picked menu row runs once the popup has closed, like every popup action that can open a window, so the app's window gets the focus.

## Code

- `TrayPopup.qml`: the popup, its keys and both layouts.
- `TrayMenu.qml`: the singleton that holds the app menus (the inline view's entries, a pick waiting for the popup to close, and the native flyout). It outlives the popup, which is destroyed after it closes, so a pick still reaches the app. Start here for anything about menu entries or the flyout.
- `ReticleTrayGrid.qml`, `ReticleTrayMenu.qml`: Reticle's icon grid and its inline menu list, views over the popup's state.
- `ReticleTray.js`: the grid and menu-list maths, tested by `home/quickshell/tests/reticle_tray.js`.
- `.claude/skills/shadow/shadow.sh tray` runs fake tray apps in a shadow bar that log every menu event they get, to check that picks reach the app.
