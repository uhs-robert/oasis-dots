--- Leader submap
--- Entry point to every other submap; direct binds mirror their global leader key

local BarRows = require("keymaps.submaps.bar.rows") --- @class BarRows
local Config = require("config") --- @class Config
local Hypr = require("lib.hypr") --- @class HyprLib
local Scripts = require("lib.scripts") --- @class Scripts
local Submap = require("lib.key.submap") --- @class Submap
local Launcher = require("extensions.auto_launcher.launcher") ---@class Launcher

-- The actions the rows name.
require("lib.act.defs.launch")
require("lib.act.defs.pickers")
require("lib.act.defs.tools")

local KEEP = { keep = true }

Submap.define({
  name = "Leader",
  desc = "+Leader",
  enter = Config.leader .. " + SPACE",

  escape = "reset",
  catchall = "reset",

  binds = function()
    -- Rows name actions by id; a label here replaces the action's own, as the submap labels are shorter.
    local binds = {
      -- stylua: ignore start
      -- Pickers
      { "SPACE",         "picker.agents" },
      { "SLASH",         "picker.directory",                              "Directory" },
      { "O",             "menu.drun" },
      { "SHIFT + O",     "menu.drun_next_empty" },
      { "CTRL + O",      Launcher.show_picker,                            "Session Launcher" },
      { "CTRL + V",      "picker.clipboard",                              "Clipboard" },
      { "TAB",           "overview.open",                                 "Workspace Overview" },
      { "CTRL + T",      "picker.tmux",                                   "Tmux Windows" },
      { "SHIFT + T",     "picker.firefox_tabs",                           "Browser Tabs" },
      { "CTRL + E",      "picker.emoji",                                  "Emoji" },

      -- Commands
      { "PERIOD",        "voice.dictate" },
      { "COMMA",         "voice.command" },
      { "SHIFT + COMMA", "voice.stop" },
      { "CTRL + COMMA",  "voice.rapid" },
      { "CTRL + PERIOD", "voice.wake" },
      { "SHIFT + PERIOD", "picker.voxtype_history",                       "Dictation History" },
      -- SHIFT + SLASH would read as help, but every submap keeps it for the which-key toggle.
      { "CTRL + SLASH",  Hypr.exec(Scripts.voxcmd_help),                    "Voice Help" },

      -- Submaps
      { "G",             { "submap.enter", { "Groups" } },                "+Groups",        KEEP },
      -- stylua: ignore end
    }

    local bar_overrides = {
      S = BarRows.row("S", "settings", "Settings"),
      ["SHIFT + S"] = BarRows.row("SHIFT + S", "start", "Start Menu"),
    }
    for _, row in ipairs(BarRows.binds(bar_overrides)) do
      table.insert(binds, row)
    end
    return binds
  end,
}).setup()
