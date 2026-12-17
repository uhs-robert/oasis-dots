--- Waits for the new window of a launch, driven by Hyprland's window events instead of a poll.
---
--- Start a wait BEFORE the launch: a window that opens between the launch and a later subscription is never seen.
--- A config reload clears the Lua state, so a wait in flight is dropped with no callback (no timeout, no on_window).
--- The callers' state resets with it.

--- Longest wait with no window delivered, unless the caller gives another.
local DEFAULT_TIMEOUT_MS = 10000
--- Shortest timer Hyprland accepts (hl.timer rejects 0): the hop that takes the callback off the event stack.
local HANDOFF_MS = 1

--- @class WindowWait.Opts
--- @field class string|nil  exact match on window.class
--- @field title string|nil  match on window.title: a plain substring, or the whole title with `title_exact`
--- @field title_exact boolean|nil
--- @field timeout_ms integer|nil  idle limit, restarted after each delivered window
--- @field count integer|nil  windows to deliver, default 1
--- @field scope table|nil  waits of one scope never share a window; a wait with none is its own scope, so a window it takes can also go to another caller's wait
--- @field on_window fun(window: WindowWait.Window, index: integer)  per matching window, from a 1 ms timer
--- @field on_timeout fun(delivered: integer)|nil  once, when the idle limit ends with windows still owed

--- @class WindowWait.Window
--- @field address string
--- @field stable_id string|integer
--- @field class string
--- @field title string

--- @class WindowWait
local WindowWait = {}

--- Waits in start order: the oldest wait takes a matching window first.
--- @type table[]
local waits = {}
--- Windows seen at window.open since the first wait began, by stable_id. Hyprland reuses addresses, never stable ids.
--- @type table<string|integer, table>
local candidates = {}
--- @type table[]|nil  window event subscriptions, present while at least one wait is pending
local subs = nil
local serial = 0
local shut_down = false

local function matches(wait, w)
  if wait.class and w.class ~= wait.class then return false end
  if wait.title then
    local title = w.title
    if type(title) ~= "string" then return false end
    if wait.title_exact then
      if title ~= wait.title then return false end
    elseif not string.find(title, wait.title, 1, true) then
      return false
    end
  end
  return true
end

local function drop_subscriptions()
  for _, sub in ipairs(subs or {}) do
    sub:remove()
  end
  subs = nil
  candidates = {}
end

local function finish(wait)
  if wait.done then return end
  wait.done = true
  wait.generation = wait.generation + 1
  if wait.timer then wait.timer:set_enabled(false) end
  for i, other in ipairs(waits) do
    if other == wait then
      table.remove(waits, i)
      break
    end
  end
  if #waits == 0 and subs then drop_subscriptions() end
end

local function arm_timeout(wait)
  wait.generation = wait.generation + 1
  if wait.timer then wait.timer:set_enabled(false) end
  local generation = wait.generation
  wait.timer = hl.timer(function()
    -- A match that won the race bumped the generation, so this stale firing does nothing.
    if shut_down or wait.done or wait.generation ~= generation then return end
    finish(wait)
    if wait.on_timeout then wait.on_timeout(wait.delivered) end
  end, { timeout = wait.timeout_ms, type = "oneshot" })
end

--- Hands a window to the oldest wait of each scope that matches it. Table reads only: Hyprland aborts a handler
--- after 50 ms. Separate scopes (a session launch and a scratchpad adopt of one class) each get the window, as two
--- independent pollers did.
local function offer(candidate, w)
  -- A copy: finishing a wait removes it from `waits`.
  for _, wait in ipairs({ table.unpack(waits) }) do
    if not candidate.claimed[wait.scope] and wait.id <= candidate.serial and matches(wait, w) then
      candidate.claimed[wait.scope] = true
      wait.delivered = wait.delivered + 1
      local index = wait.delivered
      local snapshot = { address = w.address, stable_id = w.stable_id, class = w.class, title = w.title }
      if wait.delivered >= wait.count then
        finish(wait)
      else
        arm_timeout(wait)
      end
      -- The callback dispatches and reads windows, so it leaves the handler. State is settled above, which
      -- keeps a raising callback from leaving the wait half-claimed.
      hl.timer(function()
        if shut_down then return end
        wait.on_window(snapshot, index)
      end, { timeout = HANDOFF_MS, type = "oneshot" })
    end
  end
end

local function on_open(w)
  if shut_down or not w or w.stable_id == nil then return end
  if not candidates[w.stable_id] then candidates[w.stable_id] = { serial = serial, claimed = {} } end
  offer(candidates[w.stable_id], w)
end

--- A title or class set after the map only counts for a window already seen at window.open: the events before the
--- open carry an unmapped window with empty fields.
local function on_change(w)
  if shut_down or not w or w.stable_id == nil then return end
  local candidate = candidates[w.stable_id]
  if candidate then offer(candidate, w) end
end

local function subscribe()
  -- Never window.destroy or window.close: at logout they fire mid-teardown (#1486). hyprland.shutdown ends first.
  subs = {
    hl.on("window.open", on_open),
    hl.on("window.title", on_change),
    hl.on("window.class", on_change),
  }
end

-- One subscription for the life of the module, made at load so it also covers a wait that matched a moment ago:
-- its deferred callback is no longer in `waits` to cancel. A config reload clears the Lua state, and the module
-- with it, so no second subscription is left behind.
hl.on("hyprland.shutdown", function()
  shut_down = true
  for _, wait in ipairs({ table.unpack(waits) }) do
    finish(wait)
  end
end)

--- Waits for new windows matching `class` and/or `title`. Needs at least one of the two.
--- @param opts WindowWait.Opts
WindowWait.start = function(opts)
  assert(opts.class or opts.title, "a window wait needs a class or a title")
  if shut_down then return end
  serial = serial + 1
  local wait = {
    id = serial,
    class = opts.class,
    title = opts.title,
    title_exact = opts.title_exact,
    timeout_ms = opts.timeout_ms or DEFAULT_TIMEOUT_MS,
    count = opts.count or 1,
    on_window = opts.on_window,
    on_timeout = opts.on_timeout,
    delivered = 0,
    generation = 0,
    done = false,
  }
  wait.scope = opts.scope or wait
  waits[#waits + 1] = wait
  if not subs then subscribe() end
  arm_timeout(wait)
end

return WindowWait
