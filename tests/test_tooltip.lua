-- Hover detail card test: timing, reset-on-new-card, full name, aspect-fit preview, placeholder.
local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_tooltip")

local calls = {}
local function rec(name, ...) calls[name] = (calls[name] or 0) + 1 end

local mock_time = 0
local hover_index = 0
local hover_calls = 0
local tooltip_open = 0
local tooltip_opened_frame = false
local window_begin = 0
local tooltip_begin = 0
local frame_texts = {}
local image_rects = {}
local mock_img_size = { 480, 300 }
local mouse_x, mouse_y = 0, 0
local draw_x = {}
local draw_entries = {}

local reaper_mock = {
  GetResourcePath = function() return MOCK_RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  EnumerateFiles = function() return nil end,
  SetExtState = function() end,
  APIExists = function() return false end,
  ImGui_SetNextItemWidth = function() rec("SetNextItemWidth") end,
  ImGui_BeginCombo = function() rec("BeginCombo"); return false end,
  ImGui_EndCombo = function() rec("EndCombo") end,
  ImGui_Selectable = function() rec("Selectable"); return false end,
  ImGui_InputText = function(_, _, v) rec("InputText"); return false, v end,
  ImGui_Button = function() rec("Button"); return false end,
  ImGui_SameLine = function() rec("SameLine") end,
  ImGui_NewLine = function() rec("NewLine") end,
  ImGui_Text = function(_, s) rec("Text"); frame_texts[#frame_texts + 1] = s end,
  ImGui_TextWrapped = function(_, s) rec("TextWrapped"); frame_texts[#frame_texts + 1] = s end,
  ImGui_TextColored = function(_, _, s) rec("TextColored"); frame_texts[#frame_texts + 1] = s end,
  ImGui_Separator = function() rec("Separator") end,
  ImGui_Spacing = function() rec("Spacing") end,
  ImGui_BeginChild = function() rec("BeginChild"); return true end,
  ImGui_EndChild = function() rec("EndChild") end,
  ImGui_GetContentRegionAvail = function() rec("GetContentRegionAvail"); return 900 end,
  ImGui_GetCursorPosX = function() rec("GetCursorPosX"); return 16 end,
  ImGui_SetCursorPosX = function() rec("SetCursorPosX") end,
  ImGui_GetCursorPos = function() rec("GetCursorPos"); return 10, 20 end,
  ImGui_SetCursorPos = function() rec("SetCursorPos") end,
  ImGui_GetTextLineHeightWithSpacing = function() return 18 end,
  ImGui_PushTextWrapPos = function() rec("PushTextWrapPos") end,
  ImGui_PopTextWrapPos = function() rec("PopTextWrapPos") end,
  ImGui_GetCursorScreenPos = function() return 100, 100 end,
  ImGui_GetMousePos = function() return mouse_x, mouse_y end,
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
  ImGui_OpenPopup = function() end,
  ImGui_BeginPopupContextItem = function() return false end,
  ImGui_IsItemHovered = function()
    rec("IsItemHovered")
    hover_calls = hover_calls + 1
    return hover_calls == hover_index
  end,
  ImGui_GetItemRectMin = function() return 0, 0 end,
  ImGui_GetItemRectMax = function() return 100, 60 end,
  ImGui_GetWindowDrawList = function() return {} end,
  ImGui_GetForegroundDrawList = function() return {} end,
  ImGui_DrawFlags_RoundCornersAll = function() return 0x10 end,
  ImGui_SelectableFlags_None = function() return 0 end,
  ImGui_DrawList_AddRect = function(_, _, _, _, _, _, _, flags)
    assert(flags == nil or flags == 0x10, "AddRect flags must be a DrawFlags constant")
    rec("DrawRect")
  end,
  ImGui_DrawList_AddRectFilled = function() rec("DrawRectFilled") end,
  ImGui_DrawList_AddCircleFilled = function() rec("DrawCircle") end,
  ImGui_DrawList_AddText = function(_, x, _, _, s)
    rec("DrawText")
    frame_texts[#frame_texts + 1] = s
    draw_x[s] = x
    draw_entries[#draw_entries + 1] = { x = x, s = s }
  end,
  ImGui_DrawList_PushClipRect = function() return true end,
  ImGui_DrawList_PopClipRect = function() end,
  ImGui_DrawList_AddLine = function() rec("DrawLine") end,
  ImGui_ImageButton = function() rec("ImageButton"); return false end,
  ImGui_PushFont = function() rec("PushFont") end,
  ImGui_PopFont = function() rec("PopFont") end,
  TrackFX_AddByName = function() return 0 end,
  GetSelectedTrack = function() return nil end,
  CountTracks = function() return 0 end,
  ImGui_GetTime = function() return mock_time end,
  ImGui_Begin = function() rec("BeginWindow"); window_begin = window_begin + 1; return true end,
  ImGui_End = function() rec("EndWindow") end,
  ImGui_GetWindowPos = function() return 0, 0 end,
  ImGui_GetWindowSize = function() return 1000, 800 end,
  ImGui_BeginTooltip = function()
    rec("BeginTooltip")
    tooltip_open = tooltip_open + 1
    tooltip_begin = tooltip_begin + 1
    return true
  end,
  ImGui_EndTooltip = function() rec("EndTooltip") end,
  ImGui_CreateImage = function() return "fake_img" end,
  ImGui_Attach = function() end,
  ImGui_DestroyImage = function() end,
  ImGui_Image_GetSize = function() return mock_img_size[1], mock_img_size[2] end,
  ImGui_Image = function() rec("Image") end,
  ImGui_DrawList_AddImage = function(_, _, x0, y0, x1, y1)
    rec("DrawListImage")
    image_rects[#image_rects + 1] = { x0, y0, x1, y1 }
  end,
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
reaper_mock.ImGui_PopStyleColor = function(_, n) style_counts.color_pop = style_counts.color_pop + (n or 1) end
reaper_mock.ImGui_PushStyleVar = function() style_counts.var_push = style_counts.var_push + 1 end
reaper_mock.ImGui_PopStyleVar = function(_, n) style_counts.var_pop = style_counts.var_pop + (n or 1) end

reaper = reaper_mock

local Theme = require("fxthumb_theme")
local UI = require("fxthumb_ui")
local Store = require("fxthumb_store")

local plugins = {
  { name = "VST3: AMEK EQ 200 (Plugin Alliance)", ident = "Plugin Alliance: AMEK EQ 200", base = "AMEK EQ 200", type = "VST3", vendor = "Plugin Alliance", kind = "EQ", kinds = { "EQ" }, alias = "", favorite = true, skipped = false },
  { name = "VST3: Ampeg B15N (Plugin Alliance)", ident = "Plugin Alliance: Ampeg B15N", base = "Ampeg B15N", type = "VST3", vendor = "Plugin Alliance", kind = "Saturator", kinds = { "Saturator", "Distortion" }, alias = "", favorite = false, skipped = false },
  { name = "VST3: ADA Flanger (Plugin Alliance)", ident = "Plugin Alliance: ADA Flanger", base = "ADA Flanger", type = "VST3", vendor = "Plugin Alliance", kind = "Modulation", kinds = { "Modulation" }, alias = "", favorite = false, skipped = false },
  { name = "VST3: Extremely Long Plugin Name For Horizontal Marquee Testing (Plugin Alliance)", ident = "Plugin Alliance: Extremely Long Plugin Name For Horizontal Marquee Testing", base = "Extremely Long Plugin Name For Horizontal Marquee Testing", type = "VST3", vendor = "Plugin Alliance", kind = "Compressor", kinds = { "Compressor" }, alias = "", favorite = false, skipped = false },
}
local thumb_dir = Store.thumb_path(plugins[1]):match("(.*/)") or "."
os.execute("mkdir -p " .. H.shell_quote(thumb_dir))
local tf = assert(io.open(Store.thumb_path(plugins[1]), "w"))
tf:write("placeholder")
tf:close()
local state = {
  plugins = plugins, visible = plugins, search = "", type_filter = "All",
  kind_filter = "All", vendor_filter = "All", group_by = "none",
  favorites_only = false, cols = 5, message = "测试消息", refilter = false,
  hover_plugin = nil, alias_target = nil, alias_buf = "", open_alias_popup = false,
}

local function frame(t, hover)
  mock_time = t
  hover_index = hover
  hover_calls = 0
  frame_texts = {}
  draw_entries = {}
  image_rects = {}
  local c0, cp0 = style_counts.color_push, style_counts.color_pop
  local v0, vp0 = style_counts.var_push, style_counts.var_pop
  local ok, err = pcall(function()
    local c, v = Theme.push_styled("ctx")
    UI.draw("ctx", state)
    Theme.pop_styled("ctx", c, v)
  end)
  assert(ok, err)
  assert(style_counts.color_push - c0 == style_counts.color_pop - cp0, "color push/pop unbalanced in frame")
  assert(style_counts.var_push - v0 == style_counts.var_pop - vp0, "var push/pop unbalanced in frame")
  tooltip_opened_frame = false
  for _, s in ipairs(frame_texts) do
    if s == "PLUGIN DETAIL" then tooltip_opened_frame = true end
  end
  return tooltip_opened_frame
end

local function has_text(sub)
  for _, s in ipairs(frame_texts) do
    if tostring(s):find(sub, 1, true) then return true end
  end
  return false
end

-- 1) 悬停延迟：0.30s 内不弹，到时弹出完整名称。
assert(frame(0.00, 1) == false, "tooltip must not open immediately")
assert(frame(0.15, 1) == false, "tooltip must not open before 0.30s")
assert(frame(0.31, 1) == true, "tooltip must open after 0.30s hover")
assert(has_text("VST3: AMEK EQ 200 (Plugin Alliance)"), "full plugin name must be shown wrapped")
assert(has_text("Plugin DETAIL") or has_text("PLUGIN DETAIL"), "header label missing")
assert(has_text("单击插入 · 右键管理"), "footer hint missing")

-- 2) 始终悬停同一张卡片：计时不被重置。
assert(frame(0.60, 1) == true, "tooltip must stay open during continuous hover")

-- 3) 移到新卡片：重新计时。
assert(frame(0.62, 2) == false, "tooltip must close when switching card")
assert(frame(0.80, 2) == false, "new card needs its own 0.30s delay")
assert(frame(0.94, 2) == true, "tooltip must open on new card after 0.30s")
assert(has_text("VST3: Ampeg B15N (Plugin Alliance)"), "new card's full name missing")

-- 4) 移出卡片：不显示。
assert(frame(1.05, 0) == false, "tooltip must not show without hover")

-- 5) 再次进入老卡片：计时重置。
assert(frame(1.07, 1) == false, "re-entering a card must restart the timer")
assert(frame(1.38, 1) == true, "tooltip must open again after re-hover delay")

-- 6) 预览图按比例居中（480x300 在 360x210 框内 → 336x210，x=112..448）。
local rect = image_rects[#image_rects]
assert(rect, "preview image was not drawn")
assert(math.abs(rect[1] - 36) < 0.01 and math.abs(rect[2] - 139) < 0.01, "preview x/y wrong")
assert(math.abs(rect[3] - 372) < 0.01 and math.abs(rect[4] - 349) < 0.01, "preview w/h wrong (aspect not preserved)")

-- 7) 无预览图时显示占位文案。
local orig_get = Store.get_image
Store.get_image = function() return nil end
assert(frame(1.50, 1) == true, "tooltip should stay open for same hovered card")
Store.get_image = orig_get
assert(has_text("暂无预览 · 右键卡片可抓取"), "placeholder text missing without image")

-- 8) 长标题在鼠标悬停标题行时开始左右滚动。
local long_name = plugins[4].name
assert(frame(1.60, 4) == false, "long-title tooltip needs its own delay")
assert(frame(1.93, 4) == true, "long-title tooltip should open")
assert(has_text(long_name:sub(1, 12)), "long title should still be drawn")
mouse_x, mouse_y = 150, 110
assert(frame(2.02, 4) == true, "long title should stay open while hovering")
local moved = nil
for _, item in ipairs(draw_entries) do
  if item.x < 100 and item.s and #item.s >= 4 and long_name:find(item.s, 1, true) then moved = item end
end
assert(moved and moved.x < 100, "title should scroll under hover")

-- 9) 卡片标题本身在悬停卡片时也会横向滚动（不依赖详情提示）。
local function card_title_entry()
  local found = nil
  for _, item in ipairs(draw_entries) do
    if item.x < 160 and item.s and #item.s >= 4 and long_name:find(item.s, 1, true) then found = item end
  end
  return found
end
assert(frame(3.10, 4) == true, "long card hover should stay on the long plugin")
local first_card = card_title_entry()
assert(frame(3.20, 4) == true, "long card hover should persist")
local second_card = card_title_entry()
assert(first_card and second_card and (second_card.x < first_card.x or second_card.s ~= first_card.s),
  "card title should scroll under hover")

-- 9b) 卡片按钮覆盖整张卡片（含标题/元信息），悬停提示应正常出现。
mouse_x, mouse_y = 150, 150
assert(frame(3.50, 1) == false, "full-card hover needs its own tooltip delay")
assert(frame(3.81, 1) == true, "tooltip should open when hovering the card text area")
mouse_x, mouse_y = 0, 0

-- 10) 切换到英文后详情提示仍然出现。
local I18n = require("fxthumb_i18n")
I18n.set("en")
I18n.install()
assert(frame(4.00, 2) == false, "English tooltip needs hover delay")
assert(frame(4.31, 2) == true, "English tooltip should open after switching language")

assert(style_counts.color_push == style_counts.color_pop, "style color push/pop mismatch")
assert(style_counts.var_push == style_counts.var_pop, "style var push/pop mismatch")
assert(window_begin == 0, "overlay must not create a second ImGui window")
assert(tooltip_begin == 0, "overlay must not use ImGui tooltip windows")
print("overlay opens:", tooltip_open, "image rects:", #image_rects)
print("TOOLTIP SMOKE OK")
