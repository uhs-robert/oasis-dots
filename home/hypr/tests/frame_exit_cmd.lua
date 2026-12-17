-- Prints the helper command frame.lua hands to hl.exec_cmd for the pid in arg[1], so frame-exit-watch.sh can run it
-- against real processes. Every other `hl` call is absorbed by a stub that returns itself.
local here = arg[0]:match("^(.*)/[^/]*$") or "."
local any
any = setmetatable({}, {
	-- Numeric keys read as absent, so a loop over a stub value ends at once.
	__index = function(_, key)
		if type(key) == "number" then
			return nil
		end
		return any
	end,
	__call = function()
		return any
	end,
})
local command
_G.hl = setmetatable({
	exec_cmd = function(text)
		command = text
	end,
}, {
	__index = function()
		return any
	end,
})
dofile(here .. "/../.config/hypr/config/general/frame.lua")
_G.ScreenFrame.set("round", 12, 2, "rgba(33ccffee)", "rgba(595959aa)", true, true, tonumber(arg[1]))
io.write(command or "")
