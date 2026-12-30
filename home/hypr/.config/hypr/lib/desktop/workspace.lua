--- Workspace navigation: focus, move window, cycle, scroll.

local Workspaces = require("lib.workspaces") ---@class Workspaces
local Hypr = require("lib.hypr") ---@class HyprLib

--- @param ws HL.WorkspaceSelector
local focus = function(ws) return Hypr.dispatch(hl.dsp.focus({ workspace = ws })) end

--- @param ws HL.WorkspaceSelector
local move_win = function(ws) return Hypr.dispatch(hl.dsp.window.move({ workspace = ws })) end

--- @class WorkspaceActions
local Workspace = {
  focus_last = function() return focus("previous") end,
  cycle_next = function() return focus("e+1") end,
  cycle_prev = function() return focus("e-1") end,
  move_next = function() return move_win("e+1") end,
  move_prev = function() return move_win("e-1") end,
}

--- Focus workspace by index.
--- @param n integer
Workspace.focus = function(n) return focus(n) end

--- Move active window to workspace by index.
--- @param n integer
Workspace.move = function(n) return move_win(n) end

-- "m" selectors below are per-monitor workspace selectors
-- See: https://wiki.hypr.land/Configuring/Basics/Dispatchers/#workspace-selectors

--- Focus the monitor-local workspace at slot (persistent workspace mode).
--- @param slot integer
Workspace.focus_local = function(slot) return focus("m~" .. slot) end

--- Move active window to the monitor-local workspace at slot.
--- @param slot integer
Workspace.move_local = function(slot) return move_win("m~" .. slot) end

--- Cycle to the previous or next workspace on the active monitor.
--- @param dir "prev"|"next"
--- @return fun()
Workspace.cycle_local = function(dir) return focus(dir == "next" and "m+1" or "m-1") end

--- Focus the next workspace with no windows, making one past the last when all are used (global workspaces).
--- @return fun()
Workspace.next_empty = function() return focus("emptynm") end

--- Focus the active monitor's next workspace with no windows, wrapping past its last one. With none empty it is the
--- plain next one. Not the "emptynm" selector: that never wraps, so it would make a workspace past the monitor's own.
--- @return fun()
Workspace.next_empty_local = function()
  return function()
    local current = hl.get_active_workspace()
    local monitor = current and current.monitor
    local after, before = nil, nil --- @type integer|nil, integer|nil
    for _, ws in ipairs(monitor and hl.get_workspaces() or {}) do
      local on_monitor = not ws.special and ws.monitor and ws.monitor.name == monitor.name
      if on_monitor and ws.windows == 0 then
        if ws.id > current.id then
          after = math.min(after or ws.id, ws.id)
        elseif ws.id < current.id then
          before = math.min(before or ws.id, ws.id)
        end
      end
    end
    focus(after or before or "m+1")()
  end
end

--- Move the active window to the previous or next workspace on the active monitor.
--- @param dir "prev"|"next"
--- @return fun()
Workspace.move_window_local = function(dir) return move_win(dir == "next" and "m+1" or "m-1") end

return Workspace
