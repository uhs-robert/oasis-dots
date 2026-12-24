-- demo/prompt-spec.lua
-- Prints the JSON HyprVim hands Quickshell for its `:` prompt, without a running Hyprland, so stills.sh can open the
-- real prompt in a shadow bar. Usage: lua prompt-spec.lua <hyprvim checkout> <scratch dir>

local checkout, scratch = arg[1], arg[2]
assert(checkout and scratch, "usage: prompt-spec.lua <hyprvim checkout> <scratch dir>")

table.insert(package.searchers, 2, function(name)
  local rest = name:match("^hyprvim%.(.+)$") or (name == "hyprvim" and "init")
  if not rest then return nil end
  for _, suffix in ipairs({ ".lua", "/init.lua" }) do
    local loaded = loadfile(checkout .. "/" .. rest:gsub("%.", "/") .. suffix)
    if loaded then return loaded end
  end
end)

-- Every Hyprland call answers with something callable and indexable; timers run at once.
local function inert()
  return setmetatable({}, { __index = function() return inert() end, __call = function() return inert() end })
end
hl = setmetatable({
  timer = function(run) run() end,
  get_config = function() return "dwindle" end,
}, { __index = function() return inert() end })

os.execute = function() return true end
io.popen = function() return io.open("/dev/null") end

local config = require("hyprvim.config")
config.state_dir = scratch
config.prompt = config.prompt or {}
config.prompt.frontend = "quickshell"
config.prompt.history = false
-- Only the terminal fallback uses it, and that command is built but never run.
config.term_cmd = function() return "true" end

local spec
local open = io.open
io.open = function(path, mode)
  if tostring(path):match("prompt%-spec.*%.json$") then spec = path end
  return open(path, mode)
end

require("hyprvim.vim.commands.command").prompt()
assert(spec, "HyprVim wrote no prompt spec")
local file = assert(open(spec))
print((file:read("*a")))
file:close()
os.remove(spec)
