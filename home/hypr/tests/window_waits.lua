-- Drives lib/desktop/window_wait.lua and its three callers (the auto launcher, the scratchpad adopt and the bottom
-- terminal prefill) against a stubbed `hl` with a virtual clock. The risky paths are the lifecycle ones: the
-- subscription set, a timeout racing a match, a late title, two waits of one class, a reused address, a raising
-- callback, shutdown and a window that opens right at the launch.
--
--   lua home/hypr/tests/window_waits.lua
local here = arg[0]:match("^(.*)/[^/]*$") or "."
local hypr_dir = here .. "/../.config/hypr"

local failures = 0
local function check(name, ok, detail)
  if not ok then
    failures = failures + 1
    print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end
local function eq(name, got, want) check(name, got == want, "got " .. tostring(got) .. ", want " .. tostring(want)) end

local clock, timers, handlers, dispatched, execs, windows
--- Live subscriptions at the moment of each launch dispatch: a wait started after the launch shows 0.
local exec_subs

--- Fresh stub state and a fresh copy of every module under test, as a config reload gives.
local function reset()
  clock, timers, handlers, dispatched, execs, windows = 0, {}, {}, {}, {}, {}
  exec_subs = {}
  for name in pairs(package.loaded) do
    if name:match("^lib%.desktop") or name:match("^extensions%.") then package.loaded[name] = nil end
  end
  _G.hl = {
    on = function(event, fn)
      local sub = { event = event, fn = fn, active = true }
      function sub:remove() self.active = false end
      function sub:is_active() return self.active end
      handlers[#handlers + 1] = sub
      return sub
    end,
    timer = function(fn, opts)
      assert(opts.timeout > 0, "hl.timer: opts.timeout must be > 0")
      local t = { fn = fn, due = clock + opts.timeout, type = opts.type, period = opts.timeout, enabled = true }
      function t:set_enabled(on)
        if not _G.ignore_disable then self.enabled = on end
      end
      timers[#timers + 1] = t
      return t
    end,
    dispatch = function(d)
      dispatched[#dispatched + 1] = d
      if d.kind == "exec" then
        local live = 0
        for _, sub in ipairs(handlers) do
          if sub.active then live = live + 1 end
        end
        exec_subs[#exec_subs + 1] = live
      end
    end,
    exec_cmd = function(cmd) execs[#execs + 1] = cmd end,
    get_windows = function()
      _G.window_reads = (_G.window_reads or 0) + 1
      return windows
    end,
    get_active_window = function() return nil end,
    get_active_workspace = function() return nil end,
    get_active_monitor = function() return nil end,
    get_monitors = function() return {} end,
    window_rule = function() return { set_enabled = function() end } end,
    notification = { create = function() end },
    dsp = {
      exec_cmd = function(cmd, rules) return { kind = "exec", cmd = cmd, rules = rules } end,
      focus = function(o) return { kind = "focus", o = o } end,
      window = {
        move = function(o) return { kind = "move", o = o } end,
        float = function(o) return { kind = "float", o = o } end,
        resize = function(o) return { kind = "resize", o = o } end,
      },
      workspace = { toggle_special = function(n) return { kind = "toggle_special", name = n } end },
    },
  }
end

--- Runs the due timers in order until the clock reaches `to`.
local function advance(to)
  while true do
    local next_timer
    for _, t in ipairs(timers) do
      if t.enabled and t.due <= to and (not next_timer or t.due < next_timer.due) then next_timer = t end
    end
    if not next_timer then break end
    clock = math.max(clock, next_timer.due)
    if next_timer.type == "repeat" then
      next_timer.due = clock + next_timer.period
    else
      next_timer.enabled = false
    end
    next_timer.fn()
  end
  clock = to
end
local function tick(ms) advance(clock + ms) end

local function emit(event, w)
  for _, sub in ipairs({ table.unpack(handlers) }) do
    if sub.active and sub.event == event then sub.fn(w) end
  end
end
--- Live window event subscriptions. The one hyprland.shutdown subscription lives as long as the module.
local function active_subs()
  local n = 0
  for _, sub in ipairs(handlers) do
    if sub.active and sub.event ~= "hyprland.shutdown" then n = n + 1 end
  end
  return n
end

local sid = 0
local function win(class, title, address)
  sid = sid + 1
  return { class = class, title = title or "", address = address or ("0x" .. sid), stable_id = sid, initial_class = class }
end

local function load_wait() return dofile(hypr_dir .. "/lib/desktop/window_wait.lua") end

local function collect()
  local got = { windows = {}, timeouts = {} }
  got.opts = {
    on_window = function(w, i) got.windows[#got.windows + 1] = { w = w, i = i } end,
    on_timeout = function(n) got.timeouts[#got.timeouts + 1] = n end,
  }
  return got
end

-- 1. A matching window opening is delivered once, from a timer and not from the handler.
do
  reset()
  local W, got = load_wait(), collect()
  got.opts.class = "app"
  W.start(got.opts)
  local w = win("app", "t", "0xA")
  emit("window.open", w)
  eq("1 not delivered inside the handler", #got.windows, 0)
  tick(1)
  eq("1 delivered once", #got.windows, 1)
  eq("1 address", got.windows[1].w.address, "0xA")
  eq("1 stable id", got.windows[1].w.stable_id, w.stable_id)
  emit("window.open", w)
  emit("window.title", w)
  tick(20000)
  eq("1 never twice", #got.windows, 1)
  eq("1 no timeout after success", #got.timeouts, 0)
  eq("1 unsubscribed when done", active_subs(), 0)
end

-- 2. A late title or class is delivered when it arrives, only for a window seen at open.
do
  reset()
  local W, got = load_wait(), collect()
  got.opts.class, got.opts.title = "app", "wanted"
  W.start(got.opts)
  local w = win("app", "first")
  emit("window.open", w)
  tick(1)
  eq("2 title mismatch waits", #got.windows, 0)
  w.title = "the wanted one"
  emit("window.title", w)
  tick(1)
  eq("2 late title delivered", #got.windows, 1)

  reset()
  W, got = load_wait(), collect()
  got.opts.class = "app"
  W.start(got.opts)
  w = win("other", "x")
  emit("window.open", w)
  w.class = "app"
  emit("window.class", w)
  tick(1)
  eq("2 late class delivered", #got.windows, 1)

  -- Events before window.open carry an unmapped window: they never create a candidate.
  reset()
  W, got = load_wait(), collect()
  got.opts.class = "app"
  W.start(got.opts)
  emit("window.class", win("app", "x"))
  emit("window.title", win("app", "x"))
  tick(1)
  eq("2 pre-open events ignored", #got.windows, 0)
end

-- 3. A window open before the wait began is never delivered, even when its title changes to match.
do
  reset()
  local W, got = load_wait(), collect()
  local old = win("app", "old")
  emit("window.open", old)
  got.opts.class, got.opts.title = "app", "new"
  W.start(got.opts)
  old.title = "new"
  emit("window.title", old)
  tick(1)
  eq("3 old window skipped", #got.windows, 0)
  -- A second wait started after a window opened skips it too, while the first wait may still take it.
  reset()
  W = load_wait()
  local a, b = collect(), collect()
  a.opts.class, b.opts.class = "app", "app"
  W.start(a.opts)
  emit("window.open", win("app", "first"))
  W.start(b.opts)
  tick(1)
  eq("3 earlier wait gets the earlier window", #a.windows, 1)
  eq("3 later wait does not", #b.windows, 0)
end

-- 3b. A window that opened before a later wait began is not handed to it, even if only that wait matches.
do
  reset()
  local W = load_wait()
  local early, late = collect(), collect()
  early.opts.class = "never"
  W.start(early.opts)
  local w = win("app", "x")
  emit("window.open", w)
  late.opts.class = "app"
  W.start(late.opts)
  emit("window.title", w)
  tick(1)
  eq("3b later wait skips an earlier window", #late.windows, 0)
end

-- 4. Timeout: failure callback once, unsubscribed, and a timeout racing a match yields one outcome only.
do
  reset()
  local W, got = load_wait(), collect()
  got.opts.class, got.opts.timeout_ms = "app", 1000
  W.start(got.opts)
  tick(999)
  eq("4 not yet", #got.timeouts, 0)
  tick(1)
  eq("4 timeout once", #got.timeouts, 1)
  eq("4 delivered none", got.timeouts[1], 0)
  eq("4 unsubscribed", active_subs(), 0)
  emit("window.open", win("app"))
  tick(5000)
  eq("4 late window ignored", #got.windows, 0)
  eq("4 still one timeout", #got.timeouts, 1)

  -- Match first at the due time of the timeout: the window wins and the timeout does not fire.
  reset()
  W, got = load_wait(), collect()
  got.opts.class, got.opts.timeout_ms = "app", 1000
  W.start(got.opts)
  tick(999)
  emit("window.open", win("app"))
  tick(5000)
  eq("4 match wins", #got.windows, 1)
  eq("4 no timeout after a match", #got.timeouts, 0)

  -- Timeout first at the same instant: the match arrives after and is dropped.
  reset()
  W, got = load_wait(), collect()
  got.opts.class, got.opts.timeout_ms = "app", 1000
  W.start(got.opts)
  tick(1000)
  emit("window.open", win("app"))
  tick(10)
  eq("4 timeout wins", #got.timeouts, 1)
  eq("4 no delivery after the timeout", #got.windows, 0)
end

-- 4b. A timer firing that disable could not stop (already queued) does not time out a wait that matched.
do
  reset()
  _G.ignore_disable = true
  local W, got = load_wait(), collect()
  got.opts.class, got.opts.timeout_ms, got.opts.count = "app", 1000, 2
  W.start(got.opts)
  tick(900)
  emit("window.open", win("app"))
  tick(150)
  eq("4b stale first timer does nothing", #got.timeouts, 0)
  _G.ignore_disable = nil
end

-- 5. Two waits of one class: the oldest gets the first window. A reused address with a new stable id is a new window.
do
  reset()
  local W = load_wait()
  local a, b = collect(), collect()
  local run = {}
  a.opts.class, b.opts.class = "app", "app"
  a.opts.scope, b.opts.scope = run, run
  W.start(a.opts)
  W.start(b.opts)
  emit("window.open", win("app", "x", "0xSAME"))
  tick(1)
  eq("5 oldest wait takes first", #a.windows, 1)
  eq("5 younger waits", #b.windows, 0)
  emit("window.open", win("app", "y", "0xSAME"))
  tick(1)
  eq("5 reused address is a new window", #b.windows, 1)
  eq("5 younger got the second", b.windows[1].w.title, "y")
  eq("5 both done, unsubscribed", active_subs(), 0)
  -- Different classes do not conflict.
  reset()
  W = load_wait()
  local c, d = collect(), collect()
  c.opts.class, d.opts.class = "one", "two"
  W.start(c.opts)
  W.start(d.opts)
  emit("window.open", win("two"))
  emit("window.open", win("one"))
  tick(1)
  eq("5 class one", #c.windows, 1)
  eq("5 class two", #d.windows, 1)
end

-- 5b. Waits of different scopes do not consume each other's windows: a session wait on a class takes a window before
-- its title is set, and a scratchpad wait on the same class and a title still gets it when the title arrives.
do
  reset()
  local W = load_wait()
  local session, adopt = collect(), collect()
  session.opts.class = "app"
  adopt.opts.class, adopt.opts.title = "app", "wanted"
  W.start(session.opts)
  W.start(adopt.opts)
  local w = win("app", "loading")
  emit("window.open", w)
  tick(1)
  eq("5b session wait took the window", #session.windows, 1)
  w.title = "wanted"
  emit("window.title", w)
  tick(1)
  eq("5b adopt wait still gets it", #adopt.windows, 1)
  eq("5b the session wait got it once", #session.windows, 1)

  -- One wait never gets a window twice, whatever its count.
  reset()
  W = load_wait()
  local one = collect()
  one.opts.class, one.opts.count = "app", 2
  W.start(one.opts)
  local x = win("app", "x")
  emit("window.open", x)
  emit("window.title", x)
  tick(1)
  eq("5b a wait never takes one window twice", #one.windows, 1)
end

-- 5c. Waits of different scopes that all match one window.open each get it, and none is skipped when an earlier one
-- finishes (the walk runs over a copy of the wait list).
do
  reset()
  local W = load_wait()
  local gots = { collect(), collect(), collect() }
  for _, got in ipairs(gots) do
    got.opts.class = "app"
    W.start(got.opts)
  end
  emit("window.open", win("app"))
  tick(1)
  eq("5c first scope", #gots[1].windows, 1)
  eq("5c second scope", #gots[2].windows, 1)
  eq("5c third scope", #gots[3].windows, 1)
  eq("5c all finished, unsubscribed", active_subs(), 0)
end

-- 6. count: later windows get later indexes, the timeout restarts per window, and an unfilled count times out once.
do
  reset()
  local W, got = load_wait(), collect()
  got.opts.class, got.opts.count, got.opts.timeout_ms = "app", 3, 1000
  W.start(got.opts)
  tick(900)
  local first = win("app")
  emit("window.open", first)
  tick(1)
  -- A title change after the map must not hand the same window to the next owed slot.
  emit("window.title", first)
  emit("window.class", first)
  tick(1)
  eq("6 one window is delivered once", #got.windows, 1)
  tick(900)
  emit("window.open", win("app"))
  tick(900)
  eq("6 timeout restarts per window", #got.timeouts, 0)
  eq("6 two delivered, indexed", got.windows[2] and got.windows[2].i, 2)
  tick(200)
  eq("6 one timeout for the missing third", #got.timeouts, 1)
  eq("6 timeout reports the delivered count", got.timeouts[1], 2)
  eq("6 no more subscriptions", active_subs(), 0)
end

-- 7. Shutdown cancels all waits; only window.open/title/class/shutdown are subscribed; handlers read no windows.
do
  reset()
  _G.window_reads = 0
  local W, got = load_wait(), collect()
  got.opts.class = "app"
  W.start(got.opts)
  local events = {}
  for _, sub in ipairs(handlers) do
    events[sub.event] = true
  end
  check("7 no destroy subscription", not events["window.destroy"])
  check("7 no close subscription", not events["window.close"])
  check("7 shutdown subscribed", events["hyprland.shutdown"])
  W.start(got.opts)
  local shutdown_subs = 0
  for _, sub in ipairs(handlers) do
    if sub.event == "hyprland.shutdown" and sub.active then shutdown_subs = shutdown_subs + 1 end
  end
  eq("7 one shutdown subscription for the module, not one per wait", shutdown_subs, 1)
  emit("hyprland.shutdown")
  eq("7 subscriptions removed", active_subs(), 0)
  emit("window.open", win("app"))
  tick(60000)
  eq("7 nothing after shutdown", #got.windows + #got.timeouts, 0)
  W.start(got.opts)
  eq("7 no new wait after shutdown", active_subs(), 0)
  eq("7 handlers read no windows", _G.window_reads, 0)

  -- A match whose callback is still pending when shutdown comes must not run it: it would read windows mid-teardown.
  reset()
  W, got = load_wait(), collect()
  got.opts.class, got.opts.count = "app", 2
  W.start(got.opts)
  emit("window.open", win("app"))
  emit("hyprland.shutdown")
  tick(1)
  eq("7 pending callback dropped by shutdown", #got.windows, 0)

  -- The same for a wait whose last window matched: it left the wait list, but its callback is still pending.
  reset()
  W, got = load_wait(), collect()
  got.opts.class = "app"
  W.start(got.opts)
  emit("window.open", win("app"))
  emit("hyprland.shutdown")
  tick(1)
  eq("7 pending callback of a finished wait dropped by shutdown", #got.windows, 0)
end

-- 8. A raising callback leaves the state settled.
do
  reset()
  local W = load_wait()
  local n = 0
  W.start({
    class = "app",
    count = 2,
    on_window = function()
      n = n + 1
      error("boom")
    end,
  })
  emit("window.open", win("app"))
  emit("window.open", win("app"))
  local ok = pcall(tick, 1)
  check("8 callback error surfaces", not ok)
  pcall(tick, 1)
  eq("8 both windows still delivered", n, 2)
  eq("8 wait ended, unsubscribed", active_subs(), 0)
end

-- 9. Callers. Heavy dependencies are stubs; the callers' own files are the real ones.
local function stub_deps()
  package.loaded["config"] = {
    app = { term_cmd = "term" },
    special_workspaces = {},
    ws_per_monitor = 10,
  }
  package.loaded["lib.hypr"] = { exec = function(c) return function() execs[#execs + 1] = c end end }
  package.loaded["lib.workspaces"] = {}
  package.loaded["lib.closed_windows"] = {}
end

local function package_path_for_hypr() package.path = hypr_dir .. "/?.lua;" .. hypr_dir .. "/?/init.lua;" .. package.path end
package_path_for_hypr()

-- 9a. Terminal prefill: the wait starts before the exec, the 300 ms settle runs, the timeout path types nothing.
do
  reset()
  stub_deps()
  package.loaded["lib.desktop.terminal"] = nil
  local Terminal = dofile(hypr_dir .. "/lib/desktop/terminal.lua")
  Terminal.bottom("ls -la", true)()
  eq("9a wait subscribed before the exec", exec_subs[1] and exec_subs[1] > 0, true)
  emit("window.open", win("bottom-half-screen", "x", "0xB"))
  tick(1)
  eq("9a not typed yet during the settle", #execs, 0)
  tick(300)
  eq("9a typed after the settle", execs[1], "wtype -- 'ls -la'")
  eq("9a focused the window", dispatched[2].o.window, "address:0xB")

  reset()
  stub_deps()
  Terminal = dofile(hypr_dir .. "/lib/desktop/terminal.lua")
  Terminal.bottom("ls", true)()
  tick(10000)
  eq("9a timeout types nothing", #execs, 0)
  eq("9a timeout unsubscribes", active_subs(), 0)
end

-- 9b. Scratchpad adopt: moves only the new matching window, the adopting guard blocks a double press, a late title
-- is adopted, and a timeout releases the guard.
do
  reset()
  stub_deps()
  local Config = package.loaded["config"]
  Config.special_workspaces = { scratch = { cmd = "browser", class = "Br", title = "Notes" } }
  local Window = dofile(hypr_dir .. "/lib/desktop/window.lua")
  local toggle = Window.toggle_special("scratch")
  toggle()
  toggle()
  local execs_of_launch = 0
  for _, d in ipairs(dispatched) do
    if d.kind == "exec" then execs_of_launch = execs_of_launch + 1 end
  end
  eq("9b double press launches once", execs_of_launch, 1)
  eq("9b wait subscribed before the exec", exec_subs[1] and exec_subs[1] > 0, true)
  local other = win("Br", "Inbox", "0xOTHER")
  emit("window.open", other)
  local mine = win("Br", "loading", "0xMINE")
  emit("window.open", mine)
  tick(1)
  eq("9b nothing adopted yet", #dispatched, 1)
  mine.title = "My Notes - Browser"
  emit("window.title", mine)
  tick(1)
  local move
  for _, d in ipairs(dispatched) do
    if d.kind == "move" then move = d end
  end
  eq("9b late title adopted", move and move.o.window, "address:0xMINE")
  eq("9b onto the special", move and move.o.workspace, "special:scratch")
  toggle()
  local launches = 0
  for _, d in ipairs(dispatched) do
    if d.kind == "exec" then launches = launches + 1 end
  end
  eq("9b guard cleared after adopt", launches, 2)

  -- Timeout clears the guard.
  reset()
  stub_deps()
  package.loaded["config"].special_workspaces = { scratch = { cmd = "browser", class = "Br", title = "Notes" } }
  Window = dofile(hypr_dir .. "/lib/desktop/window.lua")
  toggle = Window.toggle_special("scratch")
  toggle()
  tick(10000)
  toggle()
  launches = 0
  for _, d in ipairs(dispatched) do
    if d.kind == "exec" then launches = launches + 1 end
  end
  eq("9b guard cleared by the timeout", launches, 2)
end

-- 9c. Auto launcher: placement, on_done on success and on timeout, extra windows, chained order, subscribe-first.
do
  local function launcher_env(apps, sequential)
    reset()
    stub_deps()
    local recorded = {}
    package.loaded["config"].ws_per_monitor = 10
    package.loaded["config.monitors"] = { is_single = function() return true end, resolve_slot = function(m) return m end }
    package.loaded["extensions.auto_launcher.sessions"] = {
      resolve = function() return { s = { apps = apps, sequential = sequential } } end,
    }
    package.loaded["extensions.auto_launcher.provenance"] = {
      record = function(address, app) recorded[#recorded + 1] = { address = address, app = app } end,
    }
    package.loaded["extensions.auto_launcher.prompt"] = {}
    package.loaded["lib.json"] = {}
    local Launcher = dofile(hypr_dir .. "/extensions/auto_launcher/launcher.lua")
    return Launcher, recorded
  end
  local function moves()
    local list = {}
    for _, d in ipairs(dispatched) do
      if d.kind == "move" then list[#list + 1] = d.o end
    end
    return list
  end

  local Launcher, recorded = launcher_env({ { cmd = "foot", class = "foot", monitor = 1, ws = 2 } })
  -- Subscribe-first: the window opens inside the launch dispatch.
  local real_dispatch = hl.dispatch
  hl.dispatch = function(d)
    real_dispatch(d)
    if d.kind == "exec" then emit("window.open", win("foot", "t", "0xF")) end
  end
  Launcher.launch("s")
  tick(1)
  local m = moves()
  eq("9c window that opens at the launch is placed", m[1] and m[1].window, "address:0xF")
  eq("9c on its workspace", m[1] and m[1].workspace, 2)
  eq("9c provenance recorded", recorded[1] and recorded[1].address, "0xF")

  -- A window open before the launch is never taken.
  Launcher, recorded = launcher_env({ { cmd = "foot", class = "foot", monitor = 1, ws = 2 } })
  emit("window.open", win("foot", "old", "0xOLD"))
  Launcher.launch("s")
  tick(1)
  eq("9c old window skipped", #moves(), 0)
  tick(15000)

  -- Chain: on_done on success advances to the next entry; on timeout it advances too.
  Launcher = launcher_env({
    { cmd = "one", class = "one", monitor = 1, ws = 1 },
    { cmd = "two", class = "two", monitor = 1, ws = 1 },
  }, true)
  Launcher.launch("s")
  local function launched()
    local list = {}
    for _, d in ipairs(dispatched) do
      if d.kind == "exec" then list[#list + 1] = d.cmd end
    end
    return list
  end
  eq("9c chain starts with one", #launched(), 1)
  tick(15000)
  eq("9c on_done(nil) on timeout advances the chain", #launched(), 2)

  Launcher = launcher_env({
    { cmd = "one", class = "one", monitor = 1, ws = 1 },
    { cmd = "two", class = "two", monitor = 1, ws = 1 },
  }, true)
  Launcher.launch("s")
  emit("window.open", win("one"))
  tick(1)
  eq("9c on_done on success advances the chain", #launched(), 2)

  -- Extra windows: the second window goes to the extra spot, a missing third stays silent.
  Launcher, recorded = launcher_env({
    { cmd = "foot", class = "foot", monitor = 1, ws = 1, extra_windows = { { class = "foot", monitor = 1, ws = 3 } } },
  })
  Launcher.launch("s")
  emit("window.open", win("foot", "a", "0x1"))
  tick(1)
  emit("window.open", win("foot", "b", "0x2"))
  tick(1)
  m = moves()
  eq("9c extra window on its spot", m[2] and m[2].workspace, 3)
  eq("9c only the first window is recorded", #recorded, 1)
  tick(60000)

  -- Title-only entry: exact match.
  Launcher, recorded = launcher_env({ { cmd = "x", title = "Exact", monitor = 1, ws = 1 } })
  Launcher.launch("s")
  emit("window.open", win("", "Exact Plus", "0xT1"))
  emit("window.open", win("", "Exact", "0xT2"))
  tick(1)
  m = moves()
  eq("9c title entries match exactly", m[1] and m[1].window, "address:0xT2")

  -- An entry with neither class nor title calls on_done(nil) at once.
  Launcher = launcher_env({
    { cmd = "one", monitor = 1, ws = 1 },
    { cmd = "two", class = "two", monitor = 1, ws = 1 },
  }, true)
  Launcher.launch("s")
  eq("9c entry without a match advances at once", #launched(), 2)

  -- Two same-class entries in one session: the first entry gets the first window.
  Launcher, recorded = launcher_env({
    { cmd = "a", class = "foot", monitor = 1, ws = 1 },
    { cmd = "b", class = "foot", monitor = 1, ws = 2 },
  })
  Launcher.launch("s")
  emit("window.open", win("foot", "second-opened", "0xS1"))
  emit("window.open", win("foot", "third", "0xS2"))
  tick(1)
  eq("9c oldest wait first window", recorded[1] and recorded[1].app.cmd, "a")
  eq("9c younger wait second window", recorded[2] and recorded[2].app.cmd, "b")
  eq("9c the two entries got different windows", recorded[1] and recorded[1].address, "0xS1")
  eq("9c second entry got the second window", recorded[2] and recorded[2].address, "0xS2")
end

if failures > 0 then
  print(failures .. " check(s) failed")
  os.exit(1)
end
print("window_waits: ok")
