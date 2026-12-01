-- init.lua
---@diagnostic disable: undefined-global, redundant-parameter

-- Plugins
-- Full border around the window; frame-border.lua is generated from the Quickshell screen frame (round -> "rounded")
-- into the same $XDG_CONFIG_HOME/yazi that scripts/frame-app-corners writes to.
local frame_ok, frame_border = pcall(function()
	local config = os.getenv("XDG_CONFIG_HOME")
	if not config or config == "" then
		config = os.getenv("HOME") .. "/.config"
	end
	return dofile(config .. "/yazi/frame-border.lua")
end)
require("full-border"):setup({
	-- Available values: "plain", "rounded"
	set = frame_ok and type(frame_border) == "string" and frame_border or "plain",
})

-- Fuse Archive
-- require("fuse-archive"):setup({
-- 	smart_enter = true,
-- 	mount_dir = "/tmp",
-- })

-- Folder Rules
require("folder-rules"):setup()

-- Git integration
require("git"):setup()
require("githead"):setup({
	branch_prefix = "on",
	branch_borders = "()",
	branch_symbol = " ",
	branch_color = "blue",
	remote_branch_color = "cyan",

	tag_symbol = "󰓼 ",
	tag_color = "magenta",
	commit_symbol = " ",
	commit_color = "bright magenta",
	stashes_symbol = " ",
	stashes_color = "red",
	state_symbol = "󱐋 ",
	state_color = "bright yellow",

	staged_symbol = " ",
	staged_color = "green",
	unstaged_symbol = " ",
	unstaged_color = "yellow",
	untracked_color = "bright blue",
	untracked_symbol = " ",
})

-- Relative Motion
require("relative-motions"):setup({
	show_numbers = "relative",
})

-- SSHFS
require("sshfs"):setup({
	enable_custom_hosts = false,
	-- mount_dir = os.getenv("HOME") .. "/mnt",
	-- default_mount_point = "root",
	sshfs_options = {
		"reconnect",
		"compression=yes",
		"cache_timeout=300",
		"ConnectTimeout=10",
		"ServerAliveInterval=15",
		"ServerAliveCountMax=3",
		"dir_cache=no",
		"dcache_timeout=600",
	},
	global_paths = {
		"~/.config",
		"/var/www",
		-- "/srv",
		-- "/opt"
		"/var/log",
		"/etc",
		-- "/tmp",
		-- "/usr/local",
		-- "/data",
		-- "/var/lib",
	},
	host_paths = {
		-- Optionally define default mount paths for specific hosts
		["whatbox"] = {
			"~/files",
		},
	},
})

local steam_appid = require("steam-appid")

function Linemode:steam_appid()
	return steam_appid.linemode(self)
end

require("restore"):setup()

-- Show symlink in status bar
Status:children_add(function(self)
	local h = self._current.hovered
	if h and h.link_to then
		return " -> " .. tostring(h.link_to)
	else
		return ""
	end
end, 3300, Status.LEFT)

-- Show username and hostname in header
Header:children_add(function()
	if ya.target_family() ~= "unix" then
		return ""
	end
	return ui.Span(ya.user_name() .. "@" .. ya.host_name() .. ":"):fg("blue")
end, 500, Header.LEFT)

-- Hide preview in NVIM
-- if os.getenv("NVIM") then
-- 	require("toggle-pane"):entry("min-preview")
-- end

-- Tell the Quickshell bar's Directory module which folder this Yazi shows: Yazi never changes its own cwd, so the bar
-- reads $XDG_RUNTIME_DIR/yazi-cwd-<pid> instead. The file is the process start time (field 22 of /proc/<pid>/stat),
-- a newline, then the path to the end of the file. The start time lets the bar and the sweep below tell a live Yazi's
-- file from a dead one's under a reused pid.

-- Start time of process `pid`, or nil when it is gone. The comm in field 2 can hold spaces and ')', so the fields
-- count from the last ") ": field 22 is the 20th word after it. One read, so a pid that dies mid-call is just nil.
local function start_ticks(pid)
	local stat = io.open("/proc/" .. pid .. "/stat")
	local text = stat and stat:read("a")
	if stat then
		stat:close()
	end
	local rest = text and text:match("^.*%) ([^\n]*)")
	if not rest then
		return nil
	end
	local n = 0
	for word in rest:gmatch("%S+") do
		n = n + 1
		if n == 20 then
			return word
		end
	end
	return nil
end

local function runtime_dir()
	local dir = os.getenv("XDG_RUNTIME_DIR")
	if dir and dir ~= "" then
		return dir
	end
end

-- Removes the files of Yazis that are gone: no such pid, or a pid now held by another process (a different start
-- time). A live Yazi's file, this one included, always matches and stays. ls instead of fs.read_dir: read_dir hangs
-- Yazi at 5000 entries. A failed remove is ignored: another Yazi sweeping at once may have won it.
local function sweep_stale_cwd_files()
	local dir = runtime_dir()
	local ls = dir and io.popen('ls -1 -- "$XDG_RUNTIME_DIR" 2>/dev/null')
	if not ls then
		return
	end
	for name in ls:lines() do
		local pid, tmp = name:match("^yazi%-cwd%-(%d+)$"), false
		if not pid then
			pid, tmp = name:match("^yazi%-cwd%-(%d+)%.tmp$"), true
		end
		if pid then
			local path = dir .. "/" .. name
			local live = start_ticks(pid)
			local stale = live == nil
			if not stale and not tmp then
				local file = io.open(path)
				local recorded = file and file:read("l")
				if file then
					file:close()
				end
				-- A file that vanished since ls is someone else's removal: nothing left to do.
				stale = file ~= nil and recorded ~= live
			end
			if stale then
				os.remove(path)
			end
		end
	end
	ls:close()
end

-- The file is written whole under a .tmp name and renamed over, so the bar never reads half a path.
local function publish_cwd()
	local dir = runtime_dir()
	local stat = io.open("/proc/self/stat")
	local pid = stat and stat:read("n")
	if stat then
		stat:close()
	end
	local ticks = pid and start_ticks(pid)
	if not dir or not ticks then
		return
	end
	local path = dir .. "/yazi-cwd-" .. pid
	local out = io.open(path .. ".tmp", "w")
	if out then
		local written = out:write(ticks, "\n", tostring(cx.active.current.cwd))
		local closed = out:close()
		-- A failed write (full tmpfs) must not replace the last good file with a short one.
		if written and closed then
			os.rename(path .. ".tmp", path)
		else
			os.remove(path .. ".tmp")
		end
	end
end

sweep_stale_cwd_files()
ps.sub("cd", publish_cwd)
ps.sub("tab", publish_cwd)
