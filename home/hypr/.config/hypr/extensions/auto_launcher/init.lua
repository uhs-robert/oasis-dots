local Bind = require("lib.key.bind") ---@class BindLib
local Launcher = require("extensions.auto_launcher.launcher") ---@class Launcher

Bind.leader_key("CTRL + O", Launcher.show_picker, "Session Launcher")
