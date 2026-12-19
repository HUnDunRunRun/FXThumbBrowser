-- Sidebar + contained-card smoke test with InvisibleButton/DrawList APIs present (real REAPER path).
local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_features")

local calls = {}
local function rec(name, ...) calls[name] = (calls[name] or 0) + 1 end
local frame_texts = {}
local invisible_ids = {}
local click_id = nil
local click_button = nil
local click_menu = nil
local popup_open = {}
local inject_search = nil
local last_rect = { 0, 0, 0, 0 }
local current_avail = 900
local ext = {}
local rounded_rects = {}
local vendor_popup = false
local mock_img_size = { 463, 480 }
local card_rect = nil

local reaper_mock = {
  GetResourcePath = function() return MOCK_RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function(_, k) return ext[k] or "" end,
  SetExtState = function(_, k, v) ext[k] = v end,
  APIExists = function() return false end,
  GetPlayState = function() return 0 end,
  GetSelectedTrack = function() return nil end,
  CountTracks = function() return 0 end,
  TrackFX_AddByName = function() return 0 end,
  ImGui_SetNextItemWidth = function() rec("SetNextItemWidth") end,
  ImGui_BeginCombo = function(_, label) rec("BeginCombo"); if label == "##vendor_filter" then vendor_popup = true; return true end; return false end,
  ImGui_EndCombo = function() rec("EndCombo") end,
  ImGui_Selectable = function(_, label) rec("Selectable"); if vendor_popup and label:find("Plugin Alliance", 1, true) then vendor_popup = false; return true end; return false end,
  ImGui_Button = function(_, label, w, h)
    rec("Button")
    frame_texts[#frame_texts + 1] = label
    last_rect = { 0, 0, w or 0, h or 0 }
    if click_button and label == click_button then click_button = nil; return true end
    return false
  end,
  ImGui_InvisibleButton = function(_, id, w, h)
    rec("InvisibleButton")
    invisible_ids[#invisible_ids + 1] = id
    last_rect = { 0, 0, w or 0, h or 0 }
    if id == "##fx1" then card_rect = { 0, 0, w or 0, h or 0 } end
    if click_id and id == click_id then click_id = nil; return true end
    return false
  end,
  ImGui_InputText = function(_, label, value)
    rec("InputText")
    if inject_search then
      local v = inject_search
      inject_search = nil
      return true, v
    end
    return false, value
  end,
  ImGui_SameLine = function() rec("SameLine") end,
  ImGui_NewLine = function() rec("NewLine") end,
  ImGui_Text = function(_, s) rec("Text"); frame_texts[#frame_texts + 1] = s end,
  ImGui_TextWrapped = function(_, s) rec("TextWrapped"); frame_texts[#frame_texts + 1] = s end,
  ImGui_TextColored = function(_, _, s) rec("TextColored"); frame_texts[#frame_texts + 1] = s end,
  ImGui_Separator = function() rec("Separator") end,
  ImGui_Spacing = function() rec("Spacing") end,
  ImGui_BeginChild = function(_, id)
    rec("BeginChild")
    if id == "fx_sidebar" then current_avail = 182 else current_avail = 900 end
    return true
  end,
  ImGui_EndChild = function() rec("EndChild"); current_avail = 900 end,
  ImGui_GetContentRegionAvail = function() rec("GetContentRegionAvail"); return current_avail end,
  ImGui_GetCursorPosX = function() return 10 end,
  ImGui_SetCursorPosX = function() rec("SetCursorPosX") end,
  ImGui_GetCursorPos = function() return 10, 20 end,
  ImGui_SetCursorPos = function() rec("SetCursorPos") end,
  ImGui_GetTextLineHeight = function() return 14 end,
  ImGui_GetTextLineHeightWithSpacing = function() return 18 end,
  ImGui_CalcTextSize = function(_, s)
    s = tostring(s or "")
    return (utf8 and utf8.len(s) or #s) * 8, 14
  end,
  ImGui_PushTextWrapPos = function() rec("PushTextWrapPos") end,
  ImGui_PopTextWrapPos = function() rec("PopTextWrapPos") end,
  ImGui_GetCursorScreenPos = function() return 100, 100 end,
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
  ImGui_Dummy = function(_, w, h) rec("Dummy"); last_rect = { 0, 0, w or 0, h or 0 } end,
  ImGui_BeginPopupModal = function() return false end,
  ImGui_OpenPopup = function(_, id) popup_open[id] = true end,
  ImGui_BeginPopup = function(_, id) return popup_open[id] == true end,
  ImGui_EndPopup = function() end,
  ImGui_MenuItem = function(_, label)
    label = tostring(label)
    if click_menu and label:find(click_menu, 1, true) then
      click_menu = nil
      return true
    end
    return false
  end,
  ImGui_BeginPopupContextItem = function() return false end,
  ImGui_IsItemHovered = function() return false end,
  ImGui_IsItemActive = function() return false end,
  ImGui_GetItemRectMin = function() return last_rect[1], last_rect[2] end,
  ImGui_GetItemRectMax = function() return last_rect[3], last_rect[4] end,
  ImGui_GetWindowDrawList = function() return {} end,
  ImGui_DrawFlags_RoundCornersAll = function() return 0x10 end,
  ImGui_SelectableFlags_None = function() return 0 end,
  ImGui_DrawList_AddRect = function(_, _, _, _, _, _, _, flags)
    assert(flags == nil or flags == 0x10, "AddRect flags must be a DrawFlags constant")
    rec("DrawRect")
  end,
  ImGui_DrawList_AddRectFilled = function() rec("DrawRectFilled") end,
  ImGui_DrawList_AddCircleFilled = function() rec("DrawCircle") end,
  ImGui_DrawList_AddText = function(_, _, _, _, s) rec("DrawText"); frame_texts[#frame_texts + 1] = s end,
  ImGui_DrawList_AddLine = function() rec("DrawLine") end,
  ImGui_DrawList_AddImageRounded = function(_, img, x0, y0, x1, y1, u0, v0, u1, v1, col, rounding, flags)
    rec("DrawListImageRounded")
    rounded_rects[#rounded_rects + 1] = { x0, y0, x1, y1, rounding, flags }
  end,
  ImGui_DrawList_AddLine = function() rec("DrawLine") end,
  ImGui_ImageButton = function() rec("ImageButton"); return false end,
  ImGui_PushFont = function() rec("PushFont") end,
  ImGui_PopFont = function() rec("PopFont") end,
  ImGui_GetTime = function() return 0 end,
  ImGui_BeginTooltip = function() return false end,
  ImGui_EndTooltip = function() end,
  ImGui_CreateImage = function() return "fake_img" end,
  ImGui_Attach = function() end,
  ImGui_DestroyImage = function() end,
  ImGui_Image_GetSize = function() return mock_img_size[1], mock_img_size[2] end,
  ImGui_Image = function() rec("Image") end,
  ImGui_DrawList_AddImage = function() rec("DrawListImage") end,
  ImGui_GetStyle = function() return {} end,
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
  { name = "AU: Big Brain (Brainworx)", ident = "Brainworx: Big Brain", base = "Big Brain", type = "AU", vendor = "Brainworx", kind = "EQ", kinds = { "EQ" }, alias = "", favorite = false, skipped = false },
  { name = "VST3: FabFilter Pro-Q 4", ident = "FabFilter: Pro-Q 4", base = "Pro-Q 4", type = "VST3", vendor = "FabFilter", kind = "EQ", kinds = { "EQ" }, alias = "", favorite = false, skipped = false },
}
local state = {
  plugins = plugins, visible = { plugins[1] }, search = "", type_filter = "All",
  kind_filter = "All", vendor_filter = "All", group_by = "none",
  favorites_only = false, kind_open = true, vendor_open = true, vendor_search = "",
  cols = 4, message = "测试消息", refilter = false,
  hover_plugin = nil, alias_target = nil, alias_buf = "", open_alias_popup = false,
}

Store.get_image = function() return "fake_img" end
Store.thumb_exists = function() return false end

local function frame()
  frame_texts = {}
  invisible_ids = {}
  rounded_rects = {}
  card_rect = nil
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
  state.refilter = false
end

local function has_text(sub)
  for _, s in ipairs(frame_texts) do
    if tostring(s):find(sub, 1, true) then return true end
  end
  return false
end
local function has_id(sub)
  for _, s in ipairs(invisible_ids) do
    if tostring(s):find(sub, 1, true) then return true end
  end
  return false
end
local function count_id(sub)
  local n = 0
  for _, s in ipairs(invisible_ids) do
    if tostring(s):find(sub, 1, true) then n = n + 1 end
  end
  return n
end

-- 1) Baseline: sidebar labels/chips/rows, contained card image.
frame()
assert(has_text("功能类型"), "kind section missing")
assert(has_text("厂商"), "vendor section missing")
  assert(not has_text("全部插件"), "quick access should be collapsed by default")
  assert(not has_id("##chip_fav"), "favorite chip should be removed")
  assert(has_text("搜索厂商…"), "search placeholder missing")
  assert(has_text("抓取"), "capture menu button missing")
  assert(has_text("视图"), "view menu button missing")
assert(has_text("EQ") and has_text("Distortion"), "kind rows missing")
assert(has_text("AMEK EQ 200"), "card name missing")
assert(count_id("##vendor_") == 4, "expected All + 3 vendor rows, got " .. count_id("##vendor_"))
assert(#rounded_rects == 1, "expected 1 contained image, got " .. #rounded_rects)
local r = rounded_rects[1]
local iw, ih = mock_img_size[1], mock_img_size[2]
assert(r[3] > r[1] and r[4] > r[2], "empty image rect")
assert(math.abs((r[3] - r[1]) / (r[4] - r[2]) - iw / ih) < 0.01,
  "card image aspect not preserved: " .. (r[3] - r[1]) .. "x" .. (r[4] - r[2]))
assert(card_rect, "card rect not recorded")
assert(r[1] >= -0.01 and r[2] >= -0.01 and r[3] <= card_rect[3] + 0.01
  and r[4] <= card_rect[4] + 0.01,
  "card image outside card bounds")

-- 1b) Top vendor combo selects a vendor and status text preserves UTF-8.
state.message = "重新抓取完成：成功 1，失败 0"
vendor_popup = false
frame()
assert(has_text("重新抓取完成：成功 1，失败 0"), "status message missing/truncated in status bar")
assert(state.vendor_filter == "Plugin Alliance", "top vendor combo did not set vendor filter: " .. tostring(state.vendor_filter))
state.vendor_filter = "All"
for _, t in ipairs(frame_texts) do
  if utf8 and utf8.len then assert(utf8.len(tostring(t)), "invalid UTF-8 rendered: " .. tostring(t)) end
end
plugins[1].name = "VST3: 这是一个非常非常非常非常非常非常非常非常长的中文插件名称用于测试截断（Plugin Alliance）"
frame()
for _, t in ipairs(frame_texts) do
  if utf8 and utf8.len then assert(utf8.len(tostring(t)), "invalid UTF-8 rendered after long name: " .. tostring(t)) end
end
plugins[1].name = "VST3: AMEK EQ 200 (Plugin Alliance)"
state.message = "测试消息"

-- 2) Expand quick access; favorite chip should not exist.
click_id = "##sec_quick_access_open"
frame()
assert(state.quick_access_open == true, "quick access did not expand")
assert(has_text("全部插件"), "all chip missing after expanding quick access")
assert(not has_id("##chip_fav"), "favorite chip should not exist in quick access")
click_id = "##sec_quick_access_open"
frame()
assert(state.quick_access_open == false, "quick access did not collapse")

-- 3) Click kind row.
click_id = "##kind_EQ"
frame()
assert(state.kind_filter == "EQ", "kind row did not set EQ filter")
state.kind_filter = "All"
state.favorites_only = false

-- 4) Collapse kind section.
click_id = "##sec_kind_open"
frame()
assert(state.kind_open == false, "kind section did not collapse")
assert(ext["kind_open"] == "0", "kind_open not persisted")
frame()
assert(not has_text("全部类型"), "collapsed kind section should not draw rows")
click_id = "##sec_kind_open"
frame()
assert(state.kind_open == true, "kind section did not reopen")

-- 5) Vendor search filters rows.
inject_search = "Brain"
frame()
assert(state.vendor_search == "Brain", "search input did not update state")
assert(count_id("##vendor_") == 2, "search should keep All + Brainworx rows, got " .. count_id("##vendor_"))
assert(has_text("没有匹配的厂商") == false, "unexpected empty state")

-- 6) Recapture button reports no thumbs.
click_button = "抓取 ▾##capture_button"
click_menu = "重抓已有缩略图"
frame()
assert(state.message == "没有已抓取的缩略图", "unexpected recapture message: " .. tostring(state.message))
popup_open["##capture_popup"] = false

-- 7) Very long labels still render without crashing.
state.vendor_search = ""
plugins[1].vendor = "A Very Long Vendor Name That Should Be Truncated In Sidebar"
frame()
assert(has_text("AMEK EQ 200"), "card vanished after long vendor")

assert(style_counts.color_push == style_counts.color_pop, "style color push/pop mismatch")
assert(style_counts.var_push == style_counts.var_pop, "style var push/pop mismatch")
print("SIDEBAR SMOKE OK")

-- ---- New feature smoke: custom kind menu, online action, ListClipper ----
local Config = require("fxthumb_config")
local tmpdata = "/tmp/fxthumb_features_test_data"
os.execute("rm -rf '" .. tmpdata .. "' && mkdir -p '" .. tmpdata .. "'")
Config.data_dir = tmpdata
Config.kind_overrides_file = tmpdata .. "/kind_overrides.txt"
Config.online_kinds_file = tmpdata .. "/online_kinds.txt"

local OnlineModule = package.loaded["fxthumb_online"] or require("fxthumb_online")
local online_single_called = nil
OnlineModule.start_single = function(p, cb)
  online_single_called = p
  return true, "联网识别测试"
end
OnlineModule.is_running = function() return false end

local menu_click = nil
local menu_opened = false
reaper_mock.ImGui_BeginPopupContextItem = function() return true end
reaper_mock.ImGui_EndPopup = function() rec("EndPopup") end
reaper_mock.ImGui_BeginMenu = function(_, label) rec("BeginMenu"); menu_opened = true; return true end
reaper_mock.ImGui_EndMenu = function() rec("EndMenu") end
reaper_mock.ImGui_MenuItem = function(_, label)
  rec("MenuItem")
  label = tostring(label)
  if menu_click and label:find(menu_click, 1, true) then
    menu_click = nil
    return true
  end
  return false
end

state.plugins = plugins
state.visible = { plugins[1] }
state.group_by = "kind"
state.group_by = "none"
state.data_version = (state.data_version or 0) + 1
plugins[1].auto_kind = plugins[1].kind
plugins[1].auto_kinds = { plugins[1].kind }
local before_kind = plugins[1].kind
menu_click = "Saturator"
frame()
assert(menu_opened, "context menu did not open")
assert(plugins[1].kind_custom == "Saturator", "custom kind not set")
assert(plugins[1].kind == "Saturator", "effective kind not updated: " .. tostring(plugins[1].kind))
menu_click = "恢复自动识别"
frame()
assert(plugins[1].kind_custom == nil, "custom kind not cleared")
assert(plugins[1].kind == before_kind, "kind not restored after clear: " .. tostring(plugins[1].kind))
menu_click = "联网识别类型"
frame()
assert(online_single_called == plugins[1], "online single lookup not dispatched")

-- Manual grid: all cards same width, rows aligned, and the last column fits inside the panel.
local many = {}
for i = 1, 40 do
  many[#many + 1] = { name = "VST3: Plugin " .. i, ident = "Vendor: Plugin " .. i,
    base = "Plugin " .. i, type = "VST3", vendor = "Vendor", kind = "Other",
    kinds = { "Other" }, alias = "", favorite = false, skipped = false }
end
state.plugins = many
state.visible = many
state.cols = 4
state.data_version = (state.data_version or 0) + 1
state.clipper = nil
state.grid_row_h = nil
state.grid_row_key = nil
local layout_ws = {}
local card_xs, card_ws = {}, {}
local current_x = 0
local old_set_cursor = reaper_mock.ImGui_SetCursorPos
reaper_mock.ImGui_SetCursorPos = function(ctx, x, y)
  current_x = x
  return old_set_cursor(ctx, x, y)
end
local old_invisible = reaper_mock.ImGui_InvisibleButton
reaper_mock.ImGui_InvisibleButton = function(ctx, id, w, h)
  local r = old_invisible(ctx, id, w, h)
  if tostring(id):match("^##fx") then
    layout_ws[#layout_ws + 1] = w
    card_xs[#card_xs + 1] = current_x
    card_ws[#card_ws + 1] = w
  end
  return r
end
frame()
assert(#layout_ws >= 40, "all cards should be laid out, got " .. #layout_ws)
local max_x, min_w, max_w = -1e9, 1e9, -1e9
for i, x in ipairs(card_xs) do
  if x > max_x then max_x = x end
end
for _, w in ipairs(card_ws) do
  if w < min_w then min_w = w end
  if w > max_w then max_w = w end
end
assert(max_w - min_w < 0.01, "card widths must be identical: " .. min_w .. " vs " .. max_w)
assert(max_x + max_w <= 10 + 900 + 0.01, "last column exceeds panel: " .. (max_x + max_w))
reaper_mock.ImGui_SetCursorPos = old_set_cursor
reaper_mock.ImGui_InvisibleButton = old_invisible

os.execute("rm -rf '" .. tmpdata .. "'")
print("FEATURES SMOKE OK")
