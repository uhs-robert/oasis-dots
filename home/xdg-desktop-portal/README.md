# Desktop portals and file reveal

## Opening a file's folder

Ctrl+click a file link in Claude Code, or choose "Show in folder" in a browser, and Yazi opens with that file highlighted:

- With a terminal focused, in a new tmux pane beside the active one, in the tmux client you used last.
- From any other app, or with no tmux client, in a new terminal window.

In imv, `e` leaves the picture viewer for the same place, on the picture you were looking at (needs the `imv` package stowed too).

The window uses the terminal the Hyprland config chose, else `$TERMINAL`, else kitty. Set `TERMCMD` in the service's environment to use another command, such as `foot --title files`.

These calls come in over D-Bus, so they need `filemanager1-common` installed and its user service able to run. Web links are not affected and open in the browser.

## File chooser

The file open and save dialogs of portal-aware apps are Yazi too, through `xdg-desktop-portal-termfilechooser`.

## Code

- `.local/bin/reveal-file`: opens the explorer on paths, in a tmux pane or a new window. Change the explorer here.
- `.config/org.freedesktop.FileManager1.common/yazi-wrapper.sh`: answers the D-Bus calls, decodes their URIs and picks pane or window.
- `.config/xdg-desktop-portal-termfilechooser/`: the file chooser.
- `tests/`: both wrappers and `reveal-file`, against stubs and a private tmux server.
