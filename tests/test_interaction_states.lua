local H = dofile("tests/helpers.lua")
H.setup_path()
local mock = H.resource_root("interaction_states")
local pushed = {}

local reaper_mock = {
  GetResourcePath = function() return mock end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function() end,
  APIExists = function() return false end,
  ImGui_PushStyleColor = function(_, idx, value) pushed[idx] = value end,
  ImGui_PopStyleColor = function() end,
  ImGui_PushStyleVar = function() end,
  ImGui_PopStyleVar = function() end,
  ImGui_Button = function() return false end,
  ImGui_Text = function() end,
  ImGui_TextColored = function() end,
  ImGui_PushFont = function() end,
  ImGui_PopFont = function() end,
  ImGui_GetContentRegionAvail = function() return 300 end,
  ImGui_GetCursorPos = function() return 0, 0 end,
  ImGui_SetCursorPos = function() end,
  ImGui_GetTextLineHeightWithSpacing = function() return 18 end,
  ImGui_GetTextLineHeight = function() return 16 end,
  ImGui_GetWindowDrawList = function() return {} end,
  ImGui_DrawList_AddRect = function() end,
  ImGui_DrawList_AddRectFilled = function() end,
  ImGui_DrawList_AddText = function() end,
  ImGui_DrawList_AddLine = function() end,
  ImGui_DrawList_AddCircleFilled = function() end,
  ImGui_GetDisplaySize = function() return 1600, 1000 end,
  ImGui_GetCursorScreenPos = function() return 0, 0 end,
  ImGui_IsItemHovered = function() return false end,
  ImGui_IsItemActive = function() return false end,
}

for _, name in ipairs({
  "WindowBg","ChildBg","PopupBg","TitleBg","TitleBgActive","TitleBgCollapsed","Text","TextDisabled",
  "FrameBg","FrameBgHovered","FrameBgActive","Button","ButtonHovered","ButtonActive","Header",
  "HeaderHovered","HeaderActive","Separator","SeparatorHovered","SeparatorActive","Border",
  "ScrollbarBg","ScrollbarGrab","ScrollbarGrabHovered","ScrollbarGrabActive","CheckMark",
  "SliderGrab","SliderGrabActive","NavCursor","TableRowBg","TableRowBgAlt",
  "TableBorderLight","TableBorderStrong",
}) do
  reaper_mock["ImGui_Col_" .. name] = function() return name end
end

reaper = reaper_mock

local Theme = require("fxthumb_theme")
local Palettes = require("fxthumb_skin_palettes")
local Common = require("fxthumb_ui_common")

local function rgb(value)
  local a = value % 256
  local v = (value - a) / 256
  return math.floor(v / 65536) % 256, math.floor(v / 256) % 256, v % 256
end

local function dist(a, b)
  local ar, ag, ab = rgb(a)
  local br, bg, bb = rgb(b)
  return math.sqrt((ar - br) ^ 2 + (ag - bg) ^ 2 + (ab - bb) ^ 2)
end

local skin_ids = {
  "default", "glass_light", "glass_dark", "hardware", "hardware_dark", "protools",
}

for _, id in ipairs(skin_ids) do
  Theme.set_skin(id)
  local C = Theme.C
  local source = id == "default" and C or Palettes[id].colors
  for _, key in ipairs({
    "hover_bg", "hover_border", "hover_text", "pressed_bg", "pressed_border",
    "pressed_text", "selected_bg", "selected_border", "selected_text", "focus_ring",
    "menu_hover", "menu_pressed", "scrollbar_hover", "scrollbar_active", "accent_pressed",
  }) do
    assert(type(source[key]) == "number", id .. " missing interaction token " .. key)
    assert(C[key] == source[key], id .. " token not applied: " .. key)
  end

  local hover_sep = dist(C.hover_bg, C.popup_bg)
  local press_sep = dist(C.pressed_bg, C.popup_bg)
  local press_delta = dist(C.pressed_bg, C.hover_bg)
  assert(hover_sep >= 18, id .. " hover is too close to popup: " .. hover_sep)
  assert(press_sep > hover_sep, id .. " pressed is not stronger than hover: " .. press_sep .. " vs " .. hover_sep)
  assert(press_delta >= 18, id .. " pressed is too close to hover: " .. press_delta)
end

Theme.set_skin("protools")
pushed = {}
Theme.push_styled("ctx")
local C = Theme.C
assert(pushed.FrameBgHovered == C.hover_bg, "FrameBgHovered mapping")
assert(pushed.FrameBgActive == C.pressed_bg, "FrameBgActive mapping")
assert(pushed.ButtonHovered == C.hover_bg, "ButtonHovered mapping")
assert(pushed.ButtonActive == C.pressed_bg, "ButtonActive mapping")
assert(pushed.HeaderHovered == C.menu_hover, "HeaderHovered mapping")
assert(pushed.HeaderActive == C.menu_pressed, "HeaderActive mapping")
assert(pushed.ScrollbarGrabHovered == C.scrollbar_hover, "ScrollbarGrabHovered mapping")
assert(pushed.ScrollbarGrabActive == C.scrollbar_active, "ScrollbarGrabActive mapping")
assert(pushed.NavCursor == C.focus_ring, "NavCursor mapping")
Theme.pop_styled("ctx", 1, 0)

pushed = {}
Common.accent_button("ctx", "测试", 80, 26)
assert(pushed.ButtonHovered == C.accent, "accent button hover")
assert(pushed.ButtonActive == C.accent_pressed, "accent button pressed must use accent_pressed")

pushed = {}
Common.ghost_button("ctx", "测试", 80, 26)
assert(pushed.ButtonHovered == C.hover_bg, "ghost button hover")
assert(pushed.ButtonActive == C.pressed_bg, "ghost button pressed")

Theme.set_skin("default")
print("INTERACTION STATES OK")
