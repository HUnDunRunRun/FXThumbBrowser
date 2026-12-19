-- Smoke test: native fullscreen-auxiliary behavior helper integration.
local H = dofile("tests/helpers.lua")
H.setup_path()

local calls = {}
reaper = {
  GetResourcePath = function() return H.resource_root("window_topmost") end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  FXThumb_SetWindowBehavior = function(title, enabled)
    calls[#calls + 1] = { title = title, enabled = enabled }
    return 1
  end,
}

local Window = require("fxthumb_window")
local win = Window.new("ctx", { debug_enabled = false })

win:maintain_topmost(true, true)
assert(#calls == 1 and calls[1].enabled == 1, "native fullscreen behavior enabled once")
win:maintain_topmost(true, true)
assert(#calls == 1, "no repeated native behavior calls every frame")

win:maintain_topmost(true, false)
assert(#calls == 2 and calls[2].enabled == 0, "docked state clears native fullscreen behavior")
win:maintain_topmost(true, false)
assert(#calls == 2, "clearing is not repeated every frame")

win:maintain_topmost(false, true)
assert(#calls == 2, "hidden window does not touch native behavior")

print("TOPMOST SMOKE OK")
