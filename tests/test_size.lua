-- Smoke test: fxthumb_window collapse/expand size state machine.
local H = dofile("tests/helpers.lua")
H.setup_path()

local set_calls, ex_calls, collapse_calls = {}, {}, {}
local cur_w, cur_h = 400, 220 -- small size saved in ini

reaper = {
  GetResourcePath = function() return H.resource_root("window_size") end,
  RecursiveCreateDirectory = function() end,
  ImGui_Cond_Always = function() return "always" end,
  ImGui_SetNextWindowSize = function(_, w, h)
    set_calls[#set_calls + 1] = { w = w, h = h }
    cur_w, cur_h = w, h
  end,
  ImGui_SetWindowSizeEx = function(_, _, w, h)
    ex_calls[#ex_calls + 1] = { w = w, h = h }
    cur_w, cur_h = w, h
  end,
  ImGui_SetNextWindowCollapsed = function(_, v)
    collapse_calls[#collapse_calls + 1] = v
  end,
  ImGui_GetWindowSize = function() return cur_w, cur_h end,
  ImGui_WindowFlags_None = function() return 0 end,
  ImGui_WindowFlags_TopMost = function() return 1024 end,
}

local Window = require("fxthumb_window")
local win = Window.new("ctx", { debug_enabled = false })

local function frame(visible)
  win:before_begin()
  win:after_begin(visible)
  win:after_visible(visible)
end

-- 1) startup forces 1100x720 and does not record the tiny ini size
frame(true)
assert(cur_w == 1100 and cur_h == 720, "startup force 1100x720")
assert(win.restore_w == 1100 and win.restore_h == 720, "startup no pollution")
for _ = 1, 40 do frame(true) end
assert(win.restore_w == 1100 and win.restore_h == 720, "settle 1100x720")

-- 2) user resizes to 1400x900; stable size is recorded
cur_w, cur_h = 1400, 900
for _ = 1, 3 do frame(true) end
assert(win.restore_w == 1400 and win.restore_h == 900, "record 1400x900")

-- 3) collapse (Begin invisible, tiny height) does not pollute the record
frame(false)
cur_w, cur_h = 1400, 40
frame(false)
assert(win.was_collapsed == true, "collapse detected")
assert(win.restore_w == 1400 and win.restore_h == 900, "collapse no pollution")

-- 4) expand triggers pending restore, then consecutive force frames
cur_w, cur_h = 1400, 220
frame(true)
assert(win.pending_restore == true, "expand sets pending")
frame(true)
assert(cur_w == 1400 and cur_h == 900, "expand restores 1400x900, got " .. cur_w .. "x" .. cur_h)
assert(win.force_restore_frames == 3, "force restore frames queued")

-- 5) force frames keep the size and delay pollution
cur_w, cur_h = 1400, 100
for _ = 1, 4 do frame(true) end
assert(cur_w == 1400 and cur_h == 900, "force restore maintains size")
assert(win.restore_w == 1400 and win.restore_h == 900, "delay no pollution")

-- 6) second collapse/expand behaves the same
cur_w, cur_h = 1400, 40
frame(false)
cur_w, cur_h = 1400, 220
frame(true)
frame(true)
assert(cur_w == 1400 and cur_h == 900, "second expand restores 1400x900")

assert(#collapse_calls > 0 and collapse_calls[1] == false, "SetNextWindowCollapsed(false) called")
assert(#ex_calls > 0, "SetWindowSizeEx fallback called")
assert(Window.flags({ topmost = true }) == 1024, "floating browser window must be topmost")
assert(Window.flags({ topmost = false }) == 0, "docked/floating flag override must clear topmost")
assert(Window.flags({}) == 1024, "topmost defaults on for floating windows")

print("final restore:", win.restore_w .. "x" .. win.restore_h)
print("set calls:", #set_calls, "ex calls:", #ex_calls, "collapse calls:", #collapse_calls)
print("SIZE LOGIC OK")
