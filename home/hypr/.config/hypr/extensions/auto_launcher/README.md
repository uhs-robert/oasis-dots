# Session launcher

A workspace session launcher, picked in the Quickshell picker (or the dmenu command in `Config.app.dmenu_cmd`, rofi by default, when the bar is not running). A session is a named set of apps, each pinned to a specific monitor and workspace offset. `sessions.lua` ships a few generic ones (Browsing, Files, Game, System Monitor, System Update) built from your `Config.app` choices and common apps (Firefox, Steam, btop, topgrade). A session monitor that is not connected folds onto the highest connected one, so they work on any layout.

Trigger the picker with `SUPER + SHIFT + O`.

## Your own sessions

Your own sessions go in your `custom/` config and are registered on top of the defaults. `Sessions.term` runs a command in the configured terminal under its own window class, `Sessions.tmuxifier` opens a tmuxifier session through the `tmux` package's `restore.sh`, which first offers the [sessions of before a crash or reboot](../../../../../tmux/README.md#getting-your-sessions-back), and a plain table launches any app:

```lua
-- custom/sessions.lua, required from custom/init.lua
local Sessions = require("extensions.auto_launcher.sessions")

Sessions.add("💼 Work", {
  { monitor = 1, ws = 1, cmd = "firefox --new-window", class = "firefox" },
  Sessions.tmuxifier({ session = "work", monitor = 2, ws = 1 }),
  { monitor = 2, ws = 2, cmd = "slack", class = "slack", size = { 1064, 461 }, delay = 5000 },
})

Sessions.remove("🎮 Game") -- drop a default; Sessions.clear() drops them all
```

An app that opens more than one window, such as a browser restoring its last session, can place the later windows with `extra_windows`. The launcher places the first new window on the entry's own spot and each later window of the same class on the next listed spot, in the order they open:

```lua
{
  monitor = 3, ws = 1, cmd = "firefox", class = "firefox",
  extra_windows = { { monitor = 2, ws = 1 } },
}
```

Each spot takes `monitor` and `ws` (or `special`), plus `float`, `size` and `pos`. The field works in Lua sessions only. Sessions saved from Settings drop it.

The launcher matches `class` exactly against the window class Hyprland reports. Flatpak Firefox reports `org.mozilla.firefox`, so set that class in your custom session.

`Launcher.launch(name)` starts a session by exact name without the picker. voxcmd uses it for "open the work session" (see its [Sessions](../../../../../voxcmd/.config/voxcmd/README.md#sessions) section), with `Launcher.write_names(path)` to list them.

## Code

- `init.lua`: binds the picker key.
- `launcher.lua`: the picker, `Launcher.launch` and `Launcher.write_names`, and the window rules and placement that start each app.
  It waits for each app window through `lib/desktop/window_wait.lua`.
- `sessions.lua`: the session registry, the shipped defaults, and sessions saved from the Settings Sessions tab (`sessions.json` in the state directory), which win over a Lua session of the same name.
- `prompt.lua`: the non-blocking dmenu prompt.
- `capture.lua`: turns open windows into draft session entries for the Settings Sessions tab.
- `provenance.lua`: remembers which entry opened each window, so capture saves the exact command.
