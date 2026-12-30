--- Menus and pickers: each opens the bar's picker or the configured menu app.

local Config = require("config") ---@class Config
local Hypr = require("lib.hypr") ---@class HyprLib
local Rules = require("config.rules") ---@class Rules
local Scripts = require("lib.scripts") ---@class Scripts

local MENU = Config.app.menu
local DMENU_CMD = Config.app.dmenu_cmd
local TERM_CMD = Config.app.term_cmd
local FILE_MANAGER = Config.app.tui_file_manager
local SHELL = (os.getenv("SHELL") or "zsh"):match("[^/]+$")
local IS_ROFI = MENU:match("[^/]+$") == "rofi"
local THEME_DIR = "~/.config/" .. MENU .. "/themes/"

--- @class Menu
local Menu = {}

--- @class Menu.ShowOpts
--- @field theme? string Filename (without path) of the rofi theme in the themes dir.
--- @field layer_rule? string Layer rule name to enable for the duration.
--- @field args? string Extra arguments appended to the rofi invocation.
--- @field run? string Launch template for the picked entry in emulated run mode, `{}` standing for it.

--- Native menu modes per tool, as args appended to the binary; other modes are emulated over the dmenu picker.
local NATIVE = {
  fuzzel = { drun = "" },
  wofi = { drun = " --show drun -i", run = " --show run -i" },
}

--- Shell commands that emit the entries of an emulated mode, one per line.
local LISTERS = {
  run = [[printf %s "$PATH" | tr : '\n' | xargs -I{} find {} -maxdepth 1 -executable ! -type d -printf '%f\n' 2>/dev/null | sort -u]],
  ssh = [[awk 'tolower($1) == "host" { for (i = 2; i <= NF; i++) if ($i !~ /[*?!]/) print $i }' ~/.ssh/config 2>/dev/null | sort -u]],
  window = [[hyprctl clients -j | jq -r 'map(select(.mapped)) | sort_by(.focusHistoryID)[] | "\(.class): \(.title)  \(.address)"']],
}

--- Return the shell command that emulates a mode with the dmenu picker, which gets `-p '<mode>: '`.
--- @param mode string
--- @param opts Menu.ShowOpts
--- @return string
local function emulated_cmd(mode, opts)
  local picker = DMENU_CMD .. " -p '" .. mode .. ": '"
  if mode == "window" then
    local focus = [[hyprctl dispatch "hl.dsp.focus({ window = 'address:{}' })"]]
    return LISTERS.window .. " | " .. picker .. " | grep -o '0x[0-9a-f]*$' | xargs -r -d '\\n' -I{} " .. focus
  end
  local run = opts.run or "setsid -f sh -c '{}'"
  if mode == "ssh" then run = "setsid -f " .. TERM_CMD .. " -e ssh {}" end
  return (LISTERS[mode] or LISTERS.run) .. " | " .. picker .. " | xargs -r -d '\\n' -I{} " .. run
end

--- Return the shell command that opens the menu in the given show mode.
--- @param mode string
--- @param opts? Menu.ShowOpts
--- @return string
local function show_cmd(mode, opts)
  opts = opts or {}
  if IS_ROFI then
    local theme_arg = opts.theme and (" -theme " .. THEME_DIR .. opts.theme) or ""
    return MENU .. " -i -show " .. mode .. theme_arg .. (opts.args and (" " .. opts.args) or "")
  end
  local native = NATIVE[MENU:match("[^/]+$")]
  if native and native[mode] and not opts.run then return MENU .. native[mode] end
  if mode == "drun" then return ":" end
  return emulated_cmd(mode, opts)
end

--- Return an action that opens the menu in the given show mode.
--- @param mode string The mode for the menu
--- @param opts? Menu.ShowOpts
--- @return fun()
Menu.show = function(mode, opts)
  opts = opts or {}
  local rule = opts.layer_rule
  local cmd = show_cmd(mode, opts)
  return function()
    if rule then
      hl.dispatch(Rules.exec_with_layer_rule(rule, cmd))
    else
      hl.dispatch(hl.dsp.exec_cmd(cmd))
    end
  end
end

--- Return an action that opens Quickshell's `provider` picker, falling back to `fallback` when it is unavailable.
--- @param provider string
--- @param fallback string Shell command, run when the bar is not running or lacks the picker.
--- @param mode? string Passed to the provider on open, e.g. "move".
--- @return fun()
function Menu.picker(provider, fallback, mode)
  local function quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end
  return Hypr.exec(
    Scripts.qs_picker .. " " .. provider .. " " .. quote(fallback) .. (mode and (" " .. quote(mode)) or "")
  )
end

-- Basic Action
Menu.drun = function() return Menu.picker("apps", show_cmd("drun")) end

--- Return an action that opens the apps picker, which goes to the next empty workspace once an app is picked. The menu
--- app cannot report a pick before it launches, so as the fallback it switches first.
--- @return fun()
function Menu.drun_next_empty()
  local drun = show_cmd("drun")
  local fallback = drun == ":" and drun or ("~/.local/bin/hypr-act workspace.next_empty; " .. drun)
  return Menu.picker("apps", fallback, "next_empty")
end

Menu.ssh = function() return Menu.show("ssh") end
Menu.window = function() return Menu.show("window") end

--- Return an action that lists the active submap's described binds, falling back to the rofi script.
--- @return fun()
function Menu.keybinds()
  return function() Menu.picker("keybinds", Scripts.keybind_help, hl.get_current_submap())() end
end

--- Return an action that opens the Quickshell workspace overview.
--- @return fun()
function Menu.overview() return Hypr.exec(Scripts.qs_ipc .. " call overview open") end

--- Return an action that opens the workspace overview with window search active.
--- @return fun()
function Menu.overview_search() return Hypr.exec(Scripts.qs_ipc .. " call overview search") end

--- Return an action that opens the overview carrying the focused window, to drop it on a workspace.
--- @param follow boolean Follow the window to its new workspace.
--- @return fun()
function Menu.overview_move(follow)
  return Hypr.exec(Scripts.qs_ipc .. " call overview " .. (follow and "move_follow" or "move_silent"))
end

--- Return an action that opens the Quickshell tmuxifier layouts picker, falling back to the script's rofi list.
--- @return fun()
function Menu.tmux() return Menu.picker("projects", Scripts.tmux_layout) end

--- Return an action that opens the Quickshell keeptabs popup, falling back to the rofi picker.
--- @return fun()
function Menu.agents()
  local open = Scripts.qs_ipc .. " call popup open keeptabs"
  local pick = "~/.local/bin/keeptabs-pick"
  return Hypr.exec(
    "sh -c 'out=$(" .. open .. ' 2>&1) && [ -z "$out" ] || { [ -x ' .. pick .. " ] && exec " .. pick .. "; }'"
  )
end

--- Return an action that opens the Quickshell agent sessions picker, falling back to keeptabs' own picker.
--- @return fun()
function Menu.agents_picker() return Menu.picker("agents", "~/.local/bin/keeptabs-pick") end

--- Return an action that opens the Quickshell Firefox tabs picker; without the bar it says so, as no menu lists tabs.
--- @return fun()
function Menu.firefox_tabs_picker()
  return Menu.picker("firefox_tabs", "notify-send 'Browser Tabs' 'The tabs picker needs the Quickshell bar.'")
end

--- Return an action that opens the Quickshell windows picker, falling back to rofi's window list.
--- @return fun()
function Menu.windows_picker() return Menu.picker("windows", show_cmd("window")) end

--- Return an action that picks a clipboard history entry and copies it back.
--- @return fun()
function Menu.clipboard()
  local picker = DMENU_CMD .. " -p 'Clipboard'"
  return Menu.picker("clipboard", "cliphist list | " .. picker .. " | cliphist decode | wl-copy")
end

--- Return an action that deletes a single clipboard history entry.
--- @return fun()
function Menu.clipboard_delete()
  local picker = DMENU_CMD .. " -p 'Delete from clipboard'"
  return Menu.picker("clipboard", "cliphist list | " .. picker .. " | cliphist delete", "delete")
end

--- Return an action that picks a voxtype dictation and types it into the focused window again.
--- @return fun()
function Menu.voxtype_history()
  local picker = DMENU_CMD .. " -p 'Dictation'"
  -- The plain list starts with a status line; entry lines start with their id. The delay lets focus return from the menu.
  local list = "voxtype history list -n 500 | grep -E '^[0-9]{8}-' | " .. picker
  return Menu.picker("voxtype_history", list .. " | cut -d' ' -f1 | xargs -r voxtype history paste --delay-ms 200")
end

--- Return an action that opens a zoxide directory in the file manager, or in `app` when given.
--- @param app? string
--- @return fun()
function Menu.zoxide(app)
  local picker = DMENU_CMD .. (IS_ROFI and " -theme-str 'listview { columns: 1; }'" or "") .. " -p 'Directory'"
  local fm = FILE_MANAGER == "yazi" and "if type y >/dev/null 2>&1; then y; else yazi; fi" or FILE_MANAGER
  local shell = SHELL .. ' -i -c \'cd "{}" && ' .. (app or fm) .. "; exec " .. SHELL .. " -i'"
  local class = app and "" or (" --class " .. FILE_MANAGER)
  local open = TERM_CMD .. class .. " -e " .. shell
  local rofi = "zoxide query -l | " .. picker .. " | xargs -r -I{} " .. open
  if app then return Hypr.exec(rofi) end
  return Menu.picker("dirs", rofi, FILE_MANAGER)
end

--- Return an action that picks a character and types it into the focused window.
--- @return fun()
function Menu.emoji()
  local args = IS_ROFI and " --selector-args '-name rofiDmenu'" or ""
  return Menu.picker("emoji", "rofimoji --action type" .. args)
end

--- Return an action that picks a Bitwarden entry (see ~/.config/rofi-rbw.rc).
--- @return fun()
function Menu.bitwarden() return Hypr.exec("rofi-rbw") end

return Menu
