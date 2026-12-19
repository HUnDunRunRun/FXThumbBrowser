local M = {}
M.scale = 1
local Config = require("fxthumb_config")
local SkinPalettes = require("fxthumb_skin_palettes")

-- ReaImGui 的颜色参数是 0xRRGGBBAA
local function rgba(r, g, b, a)
  return ((r * 0x10000) + (g * 0x100) + b) * 0x100 + (a == nil and 0xFF or a)
end

-- 保留 RGB，替换 Alpha，用于徽章底色、 hover 蒙层
function M.with_alpha(color, a)
  return math.floor(color / 0x100) * 0x100 + (a or 0xFF)
end

-- 内容优先的深色系统：界面退入中性石墨色，缩略图与类型色才是视觉中心。
-- 参考：Apple HIG（不纯黑、降低长时注视疲劳）、Spotify 暗色（内容优先）、
-- Material 3 / Fluent（语义色 + 统一圆角与间距）、大厂设计 Skill 的 4pt 网格。
local DEFAULT_C = {
  window_bg      = rgba(16, 19, 24),
  child_bg       = rgba(19, 23, 29),
  sidebar_bg     = rgba(22, 26, 33),
  header_bg      = rgba(24, 29, 36),
  surface        = rgba(27, 32, 40),
  surface_raised = rgba(34, 40, 50),
  surface_hover  = rgba(40, 48, 59),
  popup_bg       = rgba(31, 37, 46, 0xF5),

  text           = rgba(234, 238, 244),
  text_dim       = rgba(146, 156, 171),
  text_muted     = rgba(104, 114, 129),
  text_bright    = rgba(255, 255, 255),

  frame_bg       = rgba(35, 42, 52),
  frame_hover    = rgba(45, 54, 66),
  frame_active   = rgba(55, 66, 81),
  button         = rgba(38, 45, 56),
  button_hover   = rgba(49, 58, 71),
  button_active  = rgba(67, 82, 101),
  hover_bg       = rgba(53, 65, 83),
  hover_border   = rgba(91, 165, 255, 0x9A),
  hover_text     = rgba(255, 255, 255),
  pressed_bg     = rgba(71, 96, 130),
  pressed_border = rgba(120, 184, 255),
  pressed_text   = rgba(255, 255, 255),
  selected_bg    = rgba(35, 67, 104),
  selected_border = rgba(91, 165, 255),
  selected_text  = rgba(255, 255, 255),
  focus_ring     = rgba(91, 165, 255),
  menu_hover     = rgba(53, 65, 83),
  menu_pressed   = rgba(76, 101, 137),
  scrollbar_hover = rgba(100, 122, 150),
  scrollbar_active = rgba(140, 190, 255),

  accent         = rgba(91, 165, 255),
  accent_pressed = rgba(53, 112, 190),
  accent_soft    = rgba(44, 92, 150),
  accent_muted   = rgba(35, 67, 104),
  gold           = rgba(245, 196, 88),
  green          = rgba(92, 205, 142),
  red            = rgba(255, 112, 112),
  warning        = rgba(240, 176, 72),

  divider        = rgba(43, 50, 60),
  border         = rgba(50, 59, 72),
  border_strong  = rgba(66, 77, 92),
  scrollbar      = rgba(58, 68, 82),
  badge_bg       = rgba(10, 13, 17, 0xF2),
}
M.C = {}
for k, v in pairs(DEFAULT_C) do M.C[k] = v end

-- 类型徽章：降低饱和度，避免 1800 个插件把界面变成彩虹。
local DEFAULT_KIND = {
  EQ             = rgba(91, 165, 255),
  Compressor     = rgba(255, 151, 107),
  Dynamics       = rgba(240, 176, 72),
  Saturator      = rgba(198, 135, 242),
  Distortion     = rgba(238, 110, 145),
  Reverb         = rgba(110, 190, 240),
  Delay          = rgba(96, 205, 205),
  Modulation     = rgba(139, 205, 126),
  Filter         = rgba(205, 180, 96),
  ["Channel Strip"] = rgba(158, 145, 238),
  Mastering      = rgba(245, 196, 88),
  Analyzer       = rgba(145, 164, 184),
  Pitch          = rgba(176, 135, 238),
  Spatial        = rgba(100, 190, 178),
  Other          = rgba(146, 156, 171),
}
M.C.kind = {}
for k, v in pairs(DEFAULT_KIND) do M.C.kind[k] = v end

function M.kind_color(kind)
  return M.C.kind[kind or ""] or M.C.text_dim
end

function M.kind_bg(kind)
  return M.with_alpha(M.kind_color(kind), 0x38)
end

local DEFAULT_TAGS = {
  rgba(91, 165, 255), rgba(198, 135, 242), rgba(92, 205, 142), rgba(245, 196, 88),
  rgba(255, 151, 107), rgba(238, 110, 145), rgba(96, 205, 205), rgba(176, 135, 238),
}
M.tag_palette = {}
for i, v in ipairs(DEFAULT_TAGS) do M.tag_palette[i] = v end

function M.tag_color(text)
  local s = tostring(text or "")
  local h = 0
  for i = 1, #s do h = (h * 31 + string.byte(s, i)) % 997 end
  return M.tag_palette[(h % #M.tag_palette) + 1]
end

-- 4pt 网格；UI 里所有间距都走这里，保证节奏一致。
M.S = {
  xxs = 2,
  xs  = 4,
  sm  = 8,
  md  = 12,
  lg  = 16,
  xl  = 24,
  xxl = 32,
}

local DEFAULT_R = {
  control = 6,
  card    = 10,
  panel   = 14,
  pill    = 999,
}
M.R = {}
for k, v in pairs(DEFAULT_R) do M.R[k] = v end

-- 布局受控的控件尺寸。只有皮肤可以覆盖自己的控件高度/控件间距；网格、侧栏
-- 宽度和窗口结构调整仍由 Layout 与固定常量决定，避免换肤打乱整体布局。
local DEFAULT_METRICS = {
  control_h = 28,
  gap = 12,
  pad_x = 8,
  pad_y = 4,
  row_h = 50,
  sidebar_item_h = 30,
}
M.DEFAULT_METRICS = DEFAULT_METRICS
M.metrics = {}
for k, v in pairs(DEFAULT_METRICS) do M.metrics[k] = v end

M.DEFAULT_DECO = {
  glass_hi = rgba(255, 255, 255, 0x40), glass_lo = rgba(255, 255, 255, 0x08),
  shadow = rgba(0, 0, 0, 0x80), ambient1 = rgba(91, 165, 255, 0x18),
  ambient2 = rgba(198, 135, 242, 0x12), ambient3 = rgba(245, 196, 88, 0x10),
  sheen = rgba(255, 255, 255, 0x30), rim = rgba(255, 255, 255, 0x30),
  metal_hi = rgba(150, 150, 150, 0x40), metal_lo = rgba(0, 0, 0, 0x40),
  metal_mid = rgba(90, 90, 90, 0x30), lamp = rgba(245, 196, 88, 0xE0),
  lamp_glow = rgba(245, 196, 88, 0x20), rivet = rgba(0, 0, 0, 0x80),
  rivet_hi = rgba(255, 255, 255, 0x50), neon1 = rgba(255, 79, 216, 0),
  neon2 = rgba(65, 220, 255, 0), neon3 = rgba(255, 211, 77, 0),
  glow = rgba(255, 79, 216, 0),
}
M.deco = {}
for k, v in pairs(M.DEFAULT_DECO) do M.deco[k] = v end
M.mode = "default"
M.current = "default"
M.skin_label = "默认"
M.border = 1

local function copy_defaults(dst, defaults, override)
  for k, v in pairs(defaults) do dst[k] = (override and override[k]) or v end
  if override then
    for k, v in pairs(override) do
      if defaults[k] == nil then dst[k] = v end
    end
  end
end

-- 原地更新 Theme.C/Theme.R，避免模块缓存的 local C/R 失效。
function M.apply_skin(name, persist)
  local skin = SkinPalettes[name]
  if not skin then name, skin = "default", nil end
  copy_defaults(M.C, DEFAULT_C, skin and skin.colors or nil)
  for k in pairs(M.C.kind) do M.C.kind[k] = nil end
  copy_defaults(M.C.kind, DEFAULT_KIND, skin and skin.kind or nil)
  for i in ipairs(M.tag_palette) do M.tag_palette[i] = nil end
  local tags = (skin and skin.tags) or DEFAULT_TAGS
  for i, v in ipairs(tags) do M.tag_palette[i] = v end
  copy_defaults(M.R, DEFAULT_R, skin and skin.radii or nil)
  copy_defaults(M.deco, M.DEFAULT_DECO, skin and skin.deco or nil)
  copy_defaults(M.metrics, DEFAULT_METRICS, skin and skin.metrics or nil)
  M.mode = (skin and skin.mode) or "default"
  M.current = name
  M.skin_label = (skin and skin.label) or "默认"
  M.border = (skin and skin.border) or 1
  if persist then Config.set_ext("ui_skin", name) end
end

function M.set_skin(name)
  M.apply_skin(name, true)
end

function M.load_skin()
  M.apply_skin(Config.get_ext("ui_skin", "default"), false)
end

-- 每个 defer 周期 Begin 之前调用 push_styled，End 之后调用 pop_styled。
-- 记录 push 数量，保证 Begin 返回 false 时栈也平衡。
function M.push_styled(ctx)
  local colors, vars = 0, 0
  local function color(idx, value)
    if reaper.ImGui_PushStyleColor and idx then
      reaper.ImGui_PushStyleColor(ctx, idx(), value)
      colors = colors + 1
    end
  end
  local function var(idx, a, b)
    if reaper.ImGui_PushStyleVar and idx then
      reaper.ImGui_PushStyleVar(ctx, idx(), a, b)
      vars = vars + 1
    end
  end

  color(reaper.ImGui_Col_WindowBg, M.C.window_bg)
  color(reaper.ImGui_Col_ChildBg, M.C.child_bg)
  color(reaper.ImGui_Col_PopupBg, M.C.popup_bg)
  color(reaper.ImGui_Col_TitleBg, M.C.header_bg)
  color(reaper.ImGui_Col_TitleBgActive, M.C.surface_raised)
  color(reaper.ImGui_Col_TitleBgCollapsed, M.C.header_bg)
  color(reaper.ImGui_Col_Text, M.C.text)
  color(reaper.ImGui_Col_TextDisabled, M.C.text_dim)
  color(reaper.ImGui_Col_FrameBg, M.C.frame_bg)
  color(reaper.ImGui_Col_FrameBgHovered, M.C.hover_bg)
  color(reaper.ImGui_Col_FrameBgActive, M.C.pressed_bg)
  color(reaper.ImGui_Col_Button, M.C.button)
  color(reaper.ImGui_Col_ButtonHovered, M.C.hover_bg)
  color(reaper.ImGui_Col_ButtonActive, M.C.pressed_bg)
  color(reaper.ImGui_Col_Header, M.C.frame_bg)
  color(reaper.ImGui_Col_HeaderHovered, M.C.menu_hover)
  color(reaper.ImGui_Col_HeaderActive, M.C.menu_pressed)
  color(reaper.ImGui_Col_Separator, M.C.divider)
  color(reaper.ImGui_Col_SeparatorHovered, M.C.hover_border)
  color(reaper.ImGui_Col_SeparatorActive, M.C.accent)
  color(reaper.ImGui_Col_ScrollbarBg, M.C.child_bg)
  color(reaper.ImGui_Col_ScrollbarGrab, M.C.scrollbar)
  color(reaper.ImGui_Col_ScrollbarGrabHovered, M.C.scrollbar_hover)
  color(reaper.ImGui_Col_ScrollbarGrabActive, M.C.scrollbar_active)
  color(reaper.ImGui_Col_CheckMark, M.C.accent)
  color(reaper.ImGui_Col_SliderGrab, M.C.accent_soft)
  color(reaper.ImGui_Col_SliderGrabActive, M.C.accent)
  color(reaper.ImGui_Col_NavCursor, M.C.focus_ring)
  color(reaper.ImGui_Col_TableRowBg, M.C.window_bg)
  color(reaper.ImGui_Col_TableRowBgAlt, M.C.child_bg)
  color(reaper.ImGui_Col_TableBorderLight, M.C.divider)
  color(reaper.ImGui_Col_TableBorderStrong, M.C.border)

  var(reaper.ImGui_StyleVar_WindowRounding, M.R.panel)
  var(reaper.ImGui_StyleVar_ChildRounding, M.R.panel)
  var(reaper.ImGui_StyleVar_FrameRounding, M.R.control)
  var(reaper.ImGui_StyleVar_GrabRounding, M.R.control)
  var(reaper.ImGui_StyleVar_PopupRounding, M.R.card)
  var(reaper.ImGui_StyleVar_ScrollbarRounding, M.R.pill)
  var(reaper.ImGui_StyleVar_WindowBorderSize, M.border)
  var(reaper.ImGui_StyleVar_FrameBorderSize, M.border)
  var(reaper.ImGui_StyleVar_ChildBorderSize, M.border)
  var(reaper.ImGui_StyleVar_PopupBorderSize, M.border)
  var(reaper.ImGui_StyleVar_WindowPadding, M.S.lg, M.S.md)
  var(reaper.ImGui_StyleVar_FramePadding, M.S.sm + 2, M.S.xs + 3)
  var(reaper.ImGui_StyleVar_ItemSpacing, M.S.md, M.S.sm)
  var(reaper.ImGui_StyleVar_ItemInnerSpacing, M.S.sm, M.S.xs)
  var(reaper.ImGui_StyleVar_CellPadding, M.S.sm, M.S.md)
  var(reaper.ImGui_StyleVar_IndentSpacing, M.S.lg)
  var(reaper.ImGui_StyleVar_ScrollbarSize, 10)
  var(reaper.ImGui_StyleVar_ButtonTextAlign, 0.5, 0.5)
  var(reaper.ImGui_StyleVar_SelectableTextAlign, 0, 0.5)

  return colors, vars
end

function M.pop_styled(ctx, colors, vars)
  if reaper.ImGui_PopStyleColor and colors and colors > 0 then
    reaper.ImGui_PopStyleColor(ctx, colors)
  end
  if reaper.ImGui_PopStyleVar and vars and vars > 0 then
    reaper.ImGui_PopStyleVar(ctx, vars)
  end
end

local fonts = { normal = nil, bold = nil }
local FONT_SIZES = {
  micro  = 10,
  small  = 12,
  normal = 14,
  bold   = 14,
  title  = 16,
  hero   = 19,
}
local FAMILY_CANDIDATES = {
  "Hiragino Sans GB",
  "PingFang SC",
  "STHeiti Medium",
  "Heiti SC",
  "Helvetica Neue",
}

function M.init_fonts()
  if Config.get_ext("custom_font", "1") == "0" then return end
  if not reaper.ImGui_CreateFont then return end
  local flags_none = reaper.ImGui_FontFlags_None and reaper.ImGui_FontFlags_None() or 0
  local flags_bold = reaper.ImGui_FontFlags_Bold and reaper.ImGui_FontFlags_Bold() or flags_none

  local family, normal = nil, nil
  for _, candidate in ipairs(FAMILY_CANDIDATES) do
    local ok, f = pcall(reaper.ImGui_CreateFont, candidate, flags_none)
    if ok and f then family, normal = candidate, f; break end
  end
  if not family or not normal then return end

  local ok2, bold = pcall(reaper.ImGui_CreateFont, family, flags_bold)
  fonts.normal = normal
  if ok2 and bold then fonts.bold = bold end
  if not fonts.normal then fonts.normal = fonts.bold end
end

local attached = false
function M.attach_fonts(ctx)
  if attached then return end
  attached = true
  if not reaper.APIExists("ImGui_Attach") then return end
  for _, f in pairs(fonts) do
    if f then pcall(reaper.ImGui_Attach, ctx, f) end
  end
  M.font_generation = (M.font_generation or 0) + 1
end

local font_stack = {}
M.font_stack = font_stack
M.font_generation = M.font_generation or 0

function M.push_font(ctx, name)
  local key = name or "normal"
  local is_bold = (key == "bold" or key == "title" or key == "hero")
  local f = is_bold and (fonts.bold or fonts.normal) or fonts.normal
  local size = (FONT_SIZES[key] or FONT_SIZES.normal) * (M.scale or 1)
  if f and reaper.ImGui_PushFont then
    reaper.ImGui_PushFont(ctx, f, size)
    font_stack[#font_stack + 1] = key
    return true
  end
  return false
end

function M.pop_font(ctx, did_push)
  if did_push then
    if reaper.ImGui_PopFont then reaper.ImGui_PopFont(ctx) end
    font_stack[#font_stack] = nil
  end
end

function M.current_font()
  return font_stack[#font_stack] or "normal"
end

return M
