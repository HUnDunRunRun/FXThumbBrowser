-- Shared ImGui helpers: text fitting/measurement, cursor helpers, small
-- toolbar/dropdown widgets and button styles. Keep this module dependency-light
-- so sidebar/toolbar/grid code can use it without requiring the main UI state.
local M = {}

local Theme = require("fxthumb_theme")
local Text = require("fxthumb_text")
local I18n = require("fxthumb_i18n")
local S = Theme.S
local R = Theme.R
local C = Theme.C

M.S = S
M.R = R
M.C = C
M.CONTROL_H = 28
M.control_h = function() return (Theme.metrics and Theme.metrics.control_h) or M.CONTROL_H end

M.sel_flags = 0
M.table_flags = 0

function M.sync_flags()
  M.sel_flags = reaper.ImGui_SelectableFlags_None and reaper.ImGui_SelectableFlags_None() or 0
  M.table_flags = reaper.ImGui_TableFlags_None and reaper.ImGui_TableFlags_None() or 0
end

function M.text_colored(ctx, color, s)
  s = I18n.t(s)
  if reaper.ImGui_TextColored then reaper.ImGui_TextColored(ctx, color, s)
  else reaper.ImGui_Text(ctx, s) end
end

function M.font(ctx, name)
  return Theme.push_font(ctx, name)
end

function M.unfont(ctx, pushed)
  Theme.pop_font(ctx, pushed)
end

function M.sanitize(s)
  return Text.sanitize(s)
end

function M.trunc(s, n)
  return Text.trunc(I18n.t(s), n)
end

local TEXT_CACHE_MAX = 2048
local text_cache = {}
local text_order = {}

local function text_cache_key(ctx, kind, s, max_w)
  local font = Theme.current_font and Theme.current_font() or "normal"
  return tostring(ctx) .. "|" .. kind .. "|" .. tostring(font)
    .. "|" .. tostring(Theme.scale or 1)
    .. "|" .. tostring(Theme.font_generation or 0)
    .. "|" .. tostring(max_w or "") .. "|" .. s
end

local function text_cache_put(key, value)
  if text_cache[key] == nil then text_order[#text_order + 1] = key end
  text_cache[key] = value
  if #text_order > TEXT_CACHE_MAX then
    local old = table.remove(text_order, 1)
    text_cache[old] = nil
  end
end

function M.clear_text_cache()
  text_cache = {}
  text_order = {}
end

function M.line_height(ctx)
  if reaper.ImGui_GetTextLineHeight then
    return reaper.ImGui_GetTextLineHeight(ctx) or 14
  end
  return 14
end

function M.text_width(ctx, s)
  s = Text.sanitize(I18n.t(s))
  local key = text_cache_key(ctx, "w", s)
  local hit = text_cache[key]
  if hit ~= nil then return hit end
  local w
  if reaper.ImGui_CalcTextSize then
    w = select(1, reaper.ImGui_CalcTextSize(ctx, s))
  end
  if not w then w = #s * 7 end
  text_cache_put(key, w)
  return w
end

-- 按当前字体测量并截断，保证侧栏名称不挤占右侧计数。
function M.fit_text(ctx, s, max_w)
  s = Text.sanitize(I18n.t(s))
  if max_w <= 0 then return "" end
  local key = text_cache_key(ctx, "fit", s, max_w)
  local hit = text_cache[key]
  if hit ~= nil then return hit end
  if M.text_width(ctx, s) <= max_w then return s end
  local ell = "…"
  local total = Text.strlen(s)
  local lo, hi = 1, math.max(0, total - 1)
  local best = 0
  while lo <= hi do
    local mid = math.floor((lo + hi) / 2)
    local candidate = Text.prefix(s, mid) .. ell
    if M.text_width(ctx, candidate) <= max_w then
      best = mid
      lo = mid + 1
    else
      hi = mid - 1
    end
  end
  local result = best > 0 and (Text.prefix(s, best) .. ell) or ell
  text_cache_put(key, result)
  return result
end

function M.content_width(ctx)
  if not reaper.ImGui_GetContentRegionAvail then return 0 end
  return select(1, reaper.ImGui_GetContentRegionAvail(ctx)) or 0
end

function M.content_height(ctx)
  if not reaper.ImGui_GetContentRegionAvail then return 0 end
  return select(2, reaper.ImGui_GetContentRegionAvail(ctx))
end

function M.cursor_screen_pos(ctx)
  if reaper.ImGui_GetCursorScreenPos then
    local x, y = reaper.ImGui_GetCursorScreenPos(ctx)
    return x or 0, y or 0
  end
  return 0, 0
end

function M.get_scroll_y(ctx)
  if reaper.ImGui_GetScrollY then
    return reaper.ImGui_GetScrollY(ctx) or 0
  end
  return 0
end

function M.now(ctx)
  if reaper.ImGui_GetTime then
    local ok, t = pcall(reaper.ImGui_GetTime, ctx)
    if ok and type(t) == "number" then return t end
  end
  if reaper.time_precise then
    local ok, t = pcall(reaper.time_precise)
    if ok and type(t) == "number" then return t end
  end
  return os.clock()
end

function M.push_draw_clip(ctx, dl, x0, y0, x1, y1)
  if not dl or not reaper.ImGui_DrawList_PushClipRect then return false end
  if x1 <= x0 or y1 <= y0 then return false end
  local ok = pcall(reaper.ImGui_DrawList_PushClipRect, dl, x0, y0, x1, y1, true)
  return ok
end

function M.pop_draw_clip(ctx, dl, pushed)
  if pushed and dl and reaper.ImGui_DrawList_PopClipRect then
    pcall(reaper.ImGui_DrawList_PopClipRect, dl)
  end
end

function M.push_window_clip(ctx, x0, y0, x1, y1)
  if not reaper.ImGui_PushClipRect then return false end
  if x1 <= x0 or y1 <= y0 then return false end
  local ok = pcall(reaper.ImGui_PushClipRect, ctx, x0, y0, x1, y1, true)
  return ok
end

function M.pop_window_clip(ctx, pushed)
  if pushed and reaper.ImGui_PopClipRect then
    pcall(reaper.ImGui_PopClipRect, ctx)
  end
end

function M.cursor_pos(ctx)
  if reaper.ImGui_GetCursorPos then
    local x, y = reaper.ImGui_GetCursorPos(ctx)
    return x or 0, y or 0
  end
  return 0, 0
end

function M.set_cursor(ctx, x, y)
  if reaper.ImGui_SetCursorPos then
    reaper.ImGui_SetCursorPos(ctx, x, y)
  elseif reaper.ImGui_SetCursorPosX and reaper.ImGui_SetCursorPosY then
    reaper.ImGui_SetCursorPosX(ctx, x)
    reaper.ImGui_SetCursorPosY(ctx, y)
  end
end

function M.key_down_early(ctx, name)
  local v = reaper["ImGui_Key_" .. name]
  if type(v) == "function" then
    local ok, result = pcall(v)
    v = ok and result or nil
  end
  if not v or not reaper.ImGui_IsKeyDown then return false end
  local ok, result = pcall(reaper.ImGui_IsKeyDown, ctx, v)
  return ok and result == true
end

function M.shift_down(ctx)
  return M.key_down_early(ctx, "LeftShift") or M.key_down_early(ctx, "RightShift")
end

function M.begin_table(ctx, id, columns, width)
  if not reaper.ImGui_BeginTable then return false end
  return reaper.ImGui_BeginTable(ctx, id, columns, M.table_flags, width or 0, 0)
end

function M.add_rounded_rect(dl, minx, miny, maxx, maxy, color, rounding, thickness)
  if not dl or not reaper.ImGui_DrawList_AddRect then return end
  local flags = reaper.ImGui_DrawFlags_RoundCornersAll and reaper.ImGui_DrawFlags_RoundCornersAll() or nil
  if flags then
    reaper.ImGui_DrawList_AddRect(dl, minx, miny, maxx, maxy, color, rounding or R.card, flags, thickness or 1)
  else
    reaper.ImGui_DrawList_AddRect(dl, minx, miny, maxx, maxy, color, rounding or R.card)
  end
end

function M.push_colors(ctx, pairs)
  local n = 0
  if not reaper.ImGui_PushStyleColor then return 0 end
  for _, item in ipairs(pairs) do
    if item[1] then
      reaper.ImGui_PushStyleColor(ctx, item[1](), item[2])
      n = n + 1
    end
  end
  return n
end

function M.pop_colors(ctx, n)
  if n > 0 and reaper.ImGui_PopStyleColor then reaper.ImGui_PopStyleColor(ctx, n) end
end

function M.accent_button(ctx, label, w, h)
  local n = M.push_colors(ctx, {
    { reaper.ImGui_Col_Button, C.accent_soft },
    { reaper.ImGui_Col_ButtonHovered, C.accent },
    { reaper.ImGui_Col_ButtonActive, C.accent_pressed or C.accent_muted },
  })
  local clicked = reaper.ImGui_Button(ctx, label, w, h)
  M.pop_colors(ctx, n)
  return clicked
end

function M.ghost_button(ctx, label, w, h)
  local n = M.push_colors(ctx, {
    { reaper.ImGui_Col_Button, C.surface },
    { reaper.ImGui_Col_ButtonHovered, C.hover_bg },
    { reaper.ImGui_Col_ButtonActive, C.pressed_bg },
  })
  local clicked = reaper.ImGui_Button(ctx, label, w, h)
  M.pop_colors(ctx, n)
  return clicked
end

function M.reset_filters(state)
  state.search = ""
  state.search_pending = false
  state.search_at = nil
  state.type_filter = "All"
  state.kind_filter = "All"
  state.use_case_filter = "All"
  state.vendor_filter = "All"
  state.vendor_filter_search = ""
  state.favorites_only = false
  state.quick_filter = "all"
  state.thumb_filter = "all"
  state.collection_filter = "All"
  state.tag_filter = ""
  state.group_by = "none"
  state.sort_by = "name"
  state.refilter = true
end

function M.label_width(ctx, label)
  local pu = M.font(ctx, "small")
  local w = M.text_width(ctx, label)
  M.unfont(ctx, pu)
  return w
end

-- 工具栏标签：把文字垂直居中到控件高度，再在同一行画控件。
function M.draw_toolbar_label(ctx, label, x, y)
  local pu = M.font(ctx, "small")
  local lh = M.line_height(ctx)
  M.set_cursor(ctx, x, y + (M.control_h() - lh) / 2)
  M.text_colored(ctx, C.text_muted, label)
  M.unfont(ctx, pu)
end

-- 带小标签的下拉框；BeginCombo + Selectable 避开 ImGui_Combo 的 \0 字符串坑
function M.labeled_combo(ctx, label, current, items, combo_w, x, y)
  local lw = M.label_width(ctx, label)
  M.draw_toolbar_label(ctx, label, x, y)
  M.set_cursor(ctx, x + lw + S.sm, y)
  if combo_w and reaper.ImGui_SetNextItemWidth then reaper.ImGui_SetNextItemWidth(ctx, combo_w) end
  if not reaper.ImGui_BeginCombo then return current, false end
  if reaper.ImGui_BeginCombo(ctx, "##" .. label, current or "") then
    for _, item in ipairs(items) do
      if reaper.ImGui_Selectable(ctx, item, item == current, M.sel_flags) then
        current = item
        reaper.ImGui_EndCombo(ctx)
        return current, true
      end
    end
    reaper.ImGui_EndCombo(ctx)
  end
  return current, false
end

function M.draw_input_hint(ctx, current, hint)
  if (current or "") ~= "" then return end
  if not (reaper.ImGui_GetItemRectMin and reaper.ImGui_GetItemRectMax
    and reaper.ImGui_GetWindowDrawList and reaper.ImGui_DrawList_AddText) then
    return
  end
  if reaper.ImGui_IsItemActive and reaper.ImGui_IsItemActive(ctx) then return end
  local minx, miny = reaper.ImGui_GetItemRectMin(ctx)
  local maxx, maxy = reaper.ImGui_GetItemRectMax(ctx)
  local dl = reaper.ImGui_GetWindowDrawList(ctx)
  local pu = M.font(ctx, "small")
  local lh = M.line_height(ctx)
  local pad_x = (Theme.metrics and Theme.metrics.pad_x) or S.sm
  reaper.ImGui_DrawList_AddText(dl, minx + pad_x, miny + ((maxy - miny) - lh) / 2,
    C.text_muted, hint)
  M.unfont(ctx, pu)
end

function M.section_label(ctx, label)
  local pu = M.font(ctx, "micro")
  M.text_colored(ctx, C.text_muted, label)
  M.unfont(ctx, pu)
  reaper.ImGui_Spacing(ctx)
end

return M
