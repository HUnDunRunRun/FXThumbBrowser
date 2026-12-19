local H = dofile("tests/helpers.lua")
H.setup_path()

local pressed = {}
local key_values = {
  Left = 1, Right = 2, Up = 3, Down = 4, Enter = 5, Space = 6,
  Escape = 7, Delete = 8, F = 9, K = 10, Z = 11, F5 = 12, Slash = 13,
  LeftCtrl = 14, RightCtrl = 15, LeftSuper = 16, RightSuper = 17,
}
local reaper_mock = {
  ImGui_IsKeyPressed = function(_, key) return pressed[key] == true end,
  ImGui_IsKeyDown = function() return false end,
  ImGui_IsAnyItemActive = function() return false end,
}
for name, key in pairs(key_values) do
  reaper_mock["ImGui_Key_" .. name] = key
end
reaper = reaper_mock

local Shortcuts = require("fxthumb_shortcuts")
local visible = {}
for i = 1, 10 do visible[i] = { ident = "P" .. i, name = "P" .. i } end
local state = {
  visible = visible, focus_index = 1, keyboard_focus = false,
  scroll_to_focus = false, cols = 4, selected = {},
}

local function press(name)
  pressed = { [key_values[name]] = true }
  Shortcuts.handle({}, state, {})
  pressed = {}
end

-- First arrow focuses the first card, doesn't skip it, and enables the focus frame.
assert(state.keyboard_focus == false, "focus frame must be hidden by default")
press("Right")
assert(state.keyboard_focus == true, "keyboard navigation should reveal focus frame")
assert(state.focus_index == 1, "first arrow should focus the first card")
assert(state.scroll_to_focus == true, "focus should scroll into view")
press("Right")
assert(state.focus_index == 2, "second arrow moves to next card")
press("Down")
assert(state.focus_index == 6, "down moves by one column count")

-- Re-entering keyboard focus after it was cleared starts at the first card again.
state.keyboard_focus = false
state.focus_index = 7
press("Down")
assert(state.focus_index == 1 and state.keyboard_focus == true,
  "re-entering keyboard mode should focus first card")

print("FOCUS SMOKE OK")
