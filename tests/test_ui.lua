local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_ui")

local calls = {}
local drawn_colors = {}
local function rec(name, ...) calls[name] = (calls[name] or 0) + 1 end
local popup_open = false
local click_button = nil
local frame_texts = {}
local button_labels = {}
local cursor_pos_now = { 10, 20 }
local text_logs = {}
local clip_depth = 0
local clip_rects = {}

local reaper_mock = {
  GetResourcePath = function() return MOCK_RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  APIExists = function() return false end,
  ImGui_SetNextItemWidth = function() rec("SetNextItemWidth") end,
  ImGui_BeginCombo = function() rec("BeginCombo"); return false end,
  ImGui_EndCombo = function() rec("EndCombo") end,
  ImGui_Selectable = function() rec("Selectable"); return false end,
  ImGui_InvisibleButton = function() rec("InvisibleButton"); return false end,
  ImGui_InputText = function(_, _, v) rec("InputText"); return false, v end,
  ImGui_Button = function(_, label)
    rec("Button")
    if label then button_labels[#button_labels + 1] = label end
    if click_button and label == click_button then
      click_button = nil
      return true
    end
    return false
  end,
  ImGui_SameLine = function() rec("SameLine") end,
  ImGui_NewLine = function() rec("NewLine") end,
  ImGui_Text = function(_, s)
    rec("Text")
    if s then
      text_logs[#text_logs + 1] = { text = s, x = cursor_pos_now[1], y = cursor_pos_now[2] }
    end
  end,
  ImGui_TextWrapped = function() rec("TextWrapped") end,
  ImGui_TextColored = function(_, _, s)
    rec("TextColored")
    if s then frame_texts[#frame_texts + 1] = s end
  end,
  ImGui_Separator = function() rec("Separator") end,
  ImGui_Spacing = function() rec("Spacing") end,
  ImGui_BeginChild = function() rec("BeginChild"); return true end,
  ImGui_EndChild = function() rec("EndChild") end,
  ImGui_GetContentRegionAvail = function() rec("GetContentRegionAvail"); return 900 end,
  ImGui_GetCursorPosX = function() rec("GetCursorPosX"); return 10 end,
  ImGui_SetCursorPosX = function() rec("SetCursorPosX") end,
  ImGui_GetCursorPos = function() rec("GetCursorPos"); return 10, 20 end,
  ImGui_SetCursorPos = function(_, x, y)
    rec("SetCursorPos")
    cursor_pos_now[1], cursor_pos_now[2] = x or 0, y or 0
  end,
  ImGui_GetTextLineHeightWithSpacing = function() return 18 end,
  ImGui_PushTextWrapPos = function() rec("PushTextWrapPos") end,
  ImGui_PopTextWrapPos = function() rec("PopTextWrapPos") end,
  ImGui_GetCursorScreenPos = function() return 10, 10 end,
  ImGui_TableFlags_None = function() return 0 end,
  ImGui_ChildFlags_None = function() return 0 end,
  ImGui_TableColumnFlags_WidthFixed = function() return 1 end,
  ImGui_TableColumnFlags_WidthStretch = function() return 2 end,
  ImGui_BeginTable = function() rec("BeginTable"); return true end,
  ImGui_EndTable = function() rec("EndTable") end,
  ImGui_TableSetupColumn = function() rec("TableSetupColumn") end,
  ImGui_TableNextRow = function() rec("TableNextRow") end,
  ImGui_TableNextColumn = function() rec("TableNextColumn") end,
  ImGui_IsRectVisible = function() rec("IsRectVisible"); return true end,
  ImGui_Dummy = function() rec("Dummy") end,
  ImGui_BeginPopupModal = function() return false end,
  ImGui_BeginPopup = function(_, name) rec("BeginPopup"); return popup_open end,
  ImGui_EndPopup = function() rec("EndPopup") end,
  ImGui_OpenPopup = function() rec("OpenPopup") end,
  ImGui_CloseCurrentPopup = function() rec("CloseCurrentPopup") end,
  ImGui_SetNextWindowSize = function() rec("SetNextWindowSize") end,
  ImGui_BeginPopupContextItem = function() return false end,
  ImGui_IsItemHovered = function() rec("IsItemHovered"); return true end,
  ImGui_IsItemActive = function() rec("IsItemActive"); return true end,
  ImGui_GetItemRectMin = function() return 0, 0 end,
  ImGui_GetItemRectMax = function() return 100, 60 end,
  ImGui_GetWindowDrawList = function() return {} end,
  ImGui_DrawFlags_RoundCornersAll = function() return 0x10 end,
  ImGui_SelectableFlags_None = function() return 0 end,
  ImGui_DrawList_AddRect = function(_, _, _, _, _, color, _, flags)
    assert(flags == nil or flags == 0x10, "AddRect flags must be a DrawFlags constant")
    rec("DrawRect")
    if color then drawn_colors[color] = true end
  end,
  ImGui_DrawList_AddRectFilled = function(_, _, _, _, _, color)
    rec("DrawRectFilled")
    if color then drawn_colors[color] = true end
  end,
  ImGui_DrawList_AddCircleFilled = function() rec("DrawCircle") end,
  ImGui_DrawList_AddText = function() rec("DrawText") end,
  ImGui_DrawList_PushClipRect = function(_, x0, y0, x1, y1)
    rec("PushClipRect")
    clip_depth = clip_depth + 1
    clip_rects[#clip_rects + 1] = { x0 = x0, y0 = y0, x1 = x1, y1 = y1 }
    return true
  end,
  ImGui_DrawList_PopClipRect = function()
    rec("PopClipRect")
    clip_depth = clip_depth - 1
  end,
  ImGui_DrawList_AddLine = function() rec("DrawLine") end,
  ImGui_ImageButton = function() rec("ImageButton"); return false end,
  ImGui_PushFont = function() rec("PushFont") end,
  ImGui_PopFont = function() rec("PopFont") end,
  TrackFX_AddByName = function() return 0 end,
  GetSelectedTrack = function() return nil end,
  CountTracks = function() return 0 end,
}

local style_counts = { color_push = 0, color_pop = 0, var_push = 0, var_pop = 0 }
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
for _, name in ipairs({
  "WindowRounding","ChildRounding","FrameRounding","GrabRounding","PopupRounding","ScrollbarRounding",
  "WindowBorderSize","FrameBorderSize","ChildBorderSize","PopupBorderSize",
  "WindowPadding","FramePadding","ItemSpacing","ItemInnerSpacing","CellPadding",
  "IndentSpacing","ScrollbarSize","ButtonTextAlign","SelectableTextAlign",
}) do
  reaper_mock["ImGui_StyleVar_" .. name] = function() return name end
end
reaper_mock.ImGui_PushStyleColor = function() style_counts.color_push = style_counts.color_push + 1 end
reaper_mock.ImGui_PopStyleColor = function(_, n)
  style_counts.color_pop = style_counts.color_pop + (n or 1)
end
reaper_mock.ImGui_PushStyleVar = function() style_counts.var_push = style_counts.var_push + 1 end
reaper_mock.ImGui_PopStyleVar = function(_, n)
  style_counts.var_pop = style_counts.var_pop + (n or 1)
end

reaper = reaper_mock

local Theme = require("fxthumb_theme")
local UI = require("fxthumb_ui")

local plugins = {
  { name = "VST3: AMEK EQ 200 (Plugin Alliance)", ident = "Plugin Alliance: AMEK EQ 200", base = "AMEK EQ 200", type = "VST3", vendor = "Plugin Alliance", kind = "EQ", kinds = { "EQ" }, alias = "", favorite = true, skipped = false },
  { name = "VST3: Ampeg B15N (Plugin Alliance)", ident = "Plugin Alliance: Ampeg B15N", base = "Ampeg B15N", type = "VST3", vendor = "Plugin Alliance", kind = "Saturator", kinds = { "Saturator", "Distortion" }, alias = "", favorite = false, skipped = false },
  { name = "VST3: ADA Flanger (Plugin Alliance)", ident = "Plugin Alliance: ADA Flanger", base = "ADA Flanger", type = "VST3", vendor = "Plugin Alliance", kind = "Modulation", kinds = { "Modulation" }, alias = "", favorite = false, skipped = false },
}

local state = {
  plugins = plugins, visible = plugins, search = "", type_filter = "All",
  kind_filter = "All", vendor_filter = "All", group_by = "none",
  favorites_only = false, cols = 4, message = "测试消息", refilter = false,
  hover_plugin = nil, alias_target = nil, alias_buf = "", open_alias_popup = false,
}

for _, mode in ipairs({ "none", "kind", "vendor" }) do
  state.group_by = mode
  local ok, err = pcall(function()
    local c, v = Theme.push_styled("ctx")
    UI.draw("ctx", state)
    Theme.pop_styled("ctx", c, v)
  end)
  print("draw mode=" .. mode .. " ok=" .. tostring(ok) .. (err and (" err=" .. err) or ""))
  assert(ok, err)
end

-- Settings popup: non-modal popup, tabs, and working toggle buttons.
popup_open = true
state.open_settings = true
state.settings_tab = "display"
state.tooltip_enabled = true
state.cols = 5
button_labels = {}
click_button = "✓ 悬停显示详情提示##tooltip_enabled"
local settings_ok, settings_err = pcall(function()
  local c, v = Theme.push_styled("ctx")
  UI.draw("ctx", state)
  Theme.pop_styled("ctx", c, v)
end)
assert(settings_ok, settings_err)
assert(state.tooltip_enabled == false, "settings toggle button did not work")
local saw_cols_3, saw_cols_4, saw_invalid_cols = false, false, false
for _, label in ipairs(button_labels) do
  if label:find("cols_3", 1, true) then saw_cols_3 = true end
  if label == "✓ 4 列##cols_4" then saw_cols_4 = true end
  if label:find("cols_5", 1, true) or label:find("cols_6", 1, true) then saw_invalid_cols = true end
end
assert(saw_cols_3 and saw_cols_4 and not saw_invalid_cols,
  "grid column settings should only offer 3 and 4 columns and clamp legacy 5-column state")
state.cols = 4

-- Switching UI language must not reopen the settings popup; reopening moved it.
state.language = "zh"
state.open_settings = true
state.settings_tab = "general"
click_button = "English##lang_en"
local lang_ok, lang_err = pcall(function()
  local c, v = Theme.push_styled("ctx")
  UI.draw("ctx", state)
  Theme.pop_styled("ctx", c, v)
end)
assert(lang_ok, lang_err)
assert(state.language == "en", "language switch did not apply")
assert(state.open_settings ~= true, "language switch must keep the settings popup in place")
local I18n = require("fxthumb_i18n")
I18n.set("zh")
state.language = "zh"

-- Skin selector: in-place palette mutation and persisted selection.
local theme_c, theme_r = Theme.C, Theme.R
click_button = "液态玻璃 · 浅色##skin_2"
state.open_settings = true
state.settings_tab = "display"
local skin_ok, skin_err = pcall(function()
  local c, v = Theme.push_styled("ctx")
  UI.draw("ctx", state)
  Theme.pop_styled("ctx", c, v)
end)
assert(skin_ok, skin_err)
assert(Theme.current == "glass_light", "skin button did not switch skin")
assert(Theme.C == theme_c and Theme.R == theme_r, "skin must mutate cached tables in place")
assert(Theme.mode == "glass", "glass skin mode")
for _, id in ipairs({ "glass_dark", "hardware", "hardware_dark", "protools" }) do
  Theme.set_skin(id)
  assert(Theme.current == id and Theme.C.window_bg ~= nil and Theme.R.card ~= nil,
    "skin palette failed to apply: " .. id)
end
Theme.set_skin("bold")
assert(Theme.current == "default" and Theme.mode == "default", "removed bold skin falls back to default")
Theme.set_skin("default")
assert(Theme.current == "default" and Theme.mode == "default", "default skin restore")

-- Crash tab must also list built-in quarantines (e.g. En-Space control).
frame_texts = {}
state.settings_tab = "crash"
state.open_settings = true
local crash_ok, crash_err = pcall(function()
  local c, v = Theme.push_styled("ctx")
  UI.draw("ctx", state)
  Theme.pop_styled("ctx", c, v)
end)
assert(crash_ok, crash_err)
local listed_builtin = false
for _, text in ipairs(frame_texts) do
  if tostring(text):find("En%-Space control") then listed_builtin = true end
end
assert(listed_builtin, "settings crash tab should list built-in quarantined plugins")
popup_open = false
state.open_settings = false
state.settings_tab = "display"

-- Command palette: non-modal popup should render without errors.
state.open_command_palette = true
state.command_query = ""
local palette_ok, palette_err = pcall(function()
  local c, v = Theme.push_styled("ctx")
  UI.draw("ctx", state)
  Theme.pop_styled("ctx", c, v)
end)
assert(palette_ok, palette_err)
popup_open = false
state.open_settings = false

-- GetTrackName returns (retval, name); track label must not concatenate the boolean retval.
reaper_mock.GetSelectedTrack = function() return "track-1" end
reaper_mock.GetTrackName = function() return true, "人声" end
popup_open = true
state.open_settings = true
state.settings_tab = "general"
state.target_track = "selected"
local track_label_ok, track_label_err = pcall(function()
  local c, v = Theme.push_styled("ctx")
  UI.draw("ctx", state)
  Theme.pop_styled("ctx", c, v)
end)
assert(track_label_ok, track_label_err)
popup_open = false
state.open_settings = false
reaper_mock.GetSelectedTrack = function() return nil end
reaper_mock.GetTrackName = nil

print("style colors push/pop:", style_counts.color_push, style_counts.color_pop)
print("style vars   push/pop:", style_counts.var_push, style_counts.var_pop)
print("TextColored calls:", calls.TextColored or 0)
print("BeginTable calls:", calls.BeginTable or 0, "TableSetupColumn:", calls.TableSetupColumn or 0)
print("Draw shapes:", calls.DrawRect or 0, calls.DrawRectFilled or 0, calls.DrawCircle or 0, calls.DrawText or 0)

assert(style_counts.color_push == style_counts.color_pop, "style color push/pop mismatch")
assert(style_counts.var_push == style_counts.var_pop, "style var push/pop mismatch")
assert((calls.BeginTable or 0) == 0 or (calls.TableSetupColumn or 0) > 0, "used tables must configure columns")
assert((calls.SetCursorPos or 0) > 0, "manual grid should position cards explicitly")
assert((calls.DrawRectFilled or 0) > 0, "sidebar/badge filled shapes must render")
assert(drawn_colors[Theme.C.pressed_bg], "pressed sidebar/card fill must render")
assert(drawn_colors[Theme.C.pressed_border], "pressed sidebar/card border must render")
assert((calls.Text or 0) + (calls.DrawText or 0) > 0, "card names must render on a single line")
assert((calls.SameLine or 0) > 0, "metadata columns must align at a fixed X")

-- Quarantined cards stay visible but must not insert from the browser.
local inserted = 0
reaper_mock.TrackFX_AddByName = function() inserted = inserted + 1; return 0 end
plugins[1].quarantined = true
plugins[1].quarantine_reason = "手动隔离：测试"
state.visible = plugins
state.plugins = plugins
state.message = ""
click_button = "暂无预览 · 点击插入##fx1"
local blocked_ok, blocked_err = pcall(function()
  local c, v = Theme.push_styled("ctx")
  UI.draw("ctx", state)
  Theme.pop_styled("ctx", c, v)
end)
assert(blocked_ok, blocked_err)
assert(inserted == 0, "quarantined card must not call TrackFX_AddByName")
assert(tostring(state.message):find("已隔离") ~= nil, "quarantined click should surface a message")
plugins[1].quarantined = false
plugins[1].quarantine_reason = nil

-- Grid virtualization: many plugins in a short viewport must not create every card.
reaper_mock.ImGui_GetWindowPos = function() return 0, 0 end
reaper_mock.ImGui_GetWindowSize = function() return 800, 400 end
local many = {}
for i = 1, 100 do
  many[i] = {
    name = "VST3: Virtualized Test " .. i .. " (Vendor)", ident = "Vendor: Virtualized Test " .. i,
    base = "Virtualized Test " .. i, type = "VST3", vendor = "Vendor",
    kind = "Other", kinds = { "Other" }, alias = "", favorite = false, skipped = false,
  }
end
state.plugins, state.visible = many, many
state.search, state.grid_row_h, state.grid_row_key = "", nil, nil
state.data_version = (state.data_version or 0) + 1
state.browse_mode, state.focus_index, state.scroll_to_focus = "browse", 1, false
local buttons_before = calls.Button or 0
local virtual_ok, virtual_err = pcall(function()
  local c, v = Theme.push_styled("ctx")
  UI.draw("ctx", state)
  Theme.pop_styled("ctx", c, v)
end)
assert(virtual_ok, virtual_err)
local virtual_buttons = (calls.Button or 0) - buttons_before
print("virtualized card buttons:", virtual_buttons)
assert(virtual_buttons < 90, "off-screen rows should not create cards")

-- Short card titles must use local cursor coordinates, not the DrawList screen coordinates.
local title_screen_x, title_screen_y = 300, 200
reaper_mock.ImGui_GetCursorScreenPos = function() return title_screen_x, title_screen_y end
local tiny = {
  name = "VST3: TinyTitle", ident = "Vendor: TinyTitle", base = "TinyTitle",
  type = "VST3", vendor = "Vendor", kind = "Other", kinds = { "Other" },
  alias = "", favorite = false, skipped = false,
}
state.plugins, state.visible = { tiny }, { tiny }
state.search, state.grid_row_h, state.grid_row_key = "", nil, nil
state.data_version = (state.data_version or 0) + 1
state.focus_index, state.scroll_to_focus = 1, false
text_logs = {}
local title_ok, title_err = pcall(function()
  local c2, v2 = Theme.push_styled("ctx")
  UI.draw("ctx", state)
  Theme.pop_styled("ctx", c2, v2)
end)
assert(title_ok, title_err)
local title_entry
for _, entry in ipairs(text_logs) do
  if entry.text:find("TinyTitle", 1, true) then title_entry = entry; break end
end
assert(title_entry, "short card title should be drawn")
assert(title_entry.x < title_screen_x and title_entry.y < title_screen_y,
  string.format("short title must use local coordinates, got %s,%s (screen %s,%s)",
    tostring(title_entry.x), tostring(title_entry.y), tostring(title_screen_x), tostring(title_screen_y)))
assert(clip_depth == 0, "draw-list clip pushes and pops must stay balanced")

print("UI SMOKE OK")
