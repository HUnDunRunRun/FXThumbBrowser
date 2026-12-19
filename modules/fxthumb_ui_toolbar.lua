local M = {}

local Config = require("fxthumb_config")
local Catalog = require("fxthumb_catalog")
local Layout = require("fxthumb_layout")
local Capture = require("fxthumb_capture")
local Online = require("fxthumb_online")
local Merges = require("fxthumb_merges")
local Theme = require("fxthumb_theme")
local Skin  = require("fxthumb_skin")
local Common = require("fxthumb_ui_common")
local Sidebar = require("fxthumb_ui_sidebar")
local S = Theme.S
local R = Theme.R
local C = Theme.C

local text_colored = Common.text_colored
local font = Common.font
local unfont = Common.unfont
local trunc = Common.trunc
local line_height = Common.line_height
local text_width = Common.text_width
local fit_text = Common.fit_text
local content_width = Common.content_width
local cursor_pos = Common.cursor_pos
local cursor_screen_pos = Common.cursor_screen_pos
local set_cursor = Common.set_cursor
local draw_input_hint = Common.draw_input_hint
local labeled_combo = Common.labeled_combo
local accent_button = Common.accent_button
local ghost_button = Common.ghost_button
local label_width = Common.label_width
local draw_toolbar_label = Common.draw_toolbar_label
local push_colors = Common.push_colors
local pop_colors = Common.pop_colors
local draw_search_clear = Sidebar.draw_search_clear
local function control_h()
  return (Theme.metrics and Theme.metrics.control_h) or Common.control_h()
end
local TYPE_FILTERS = { "All", "VST3", "VST3i", "VST", "AU", "CLAP", "JS", "Other" }
local GROUP_MODES = {
  { value = "none",   label = "不分组" },
  { value = "kind",   label = "按类型分组" },
  { value = "vendor", label = "按厂商分组" },
}
local SORT_MODES = {
  { value = "name",     label = "名称" },
  { value = "vendor",   label = "厂商" },
  { value = "type",     label = "格式" },
  { value = "kind",     label = "类型" },
  { value = "recent",   label = "最近" },
  { value = "frequent", label = "常用" },
}

local function icon_button(ctx, id, kind, w, h)
  local clicked = ghost_button(ctx, id, w, h)
  if not (reaper.ImGui_GetItemRectMin and reaper.ImGui_GetItemRectMax
    and reaper.ImGui_GetWindowDrawList) then
    return clicked
  end
  local minx, miny = reaper.ImGui_GetItemRectMin(ctx)
  local maxx, maxy = reaper.ImGui_GetItemRectMax(ctx)
  local dl = reaper.ImGui_GetWindowDrawList(ctx)
  if not dl or not minx or not miny or not maxx or not maxy then return clicked end
  local cx, cy = (minx + maxx) / 2, (miny + maxy) / 2
  local col = C.text
  if kind == "gear" then
    -- Vector gear: outer segments + teeth + hub. Avoids relying on symbol
    -- glyphs that the REAPER font often lacks (the old "⚙" rendered as tofu).
    local r1, r2 = 5.2, 8.4
    for i = 0, 7 do
      local a = i * math.pi / 4
      local b = ((i + 1) % 8) * math.pi / 4
      if reaper.ImGui_DrawList_AddLine then
        reaper.ImGui_DrawList_AddLine(dl, cx + math.cos(a) * r1, cy + math.sin(a) * r1,
          cx + math.cos(b) * r1, cy + math.sin(b) * r1, col, 1.4)
        reaper.ImGui_DrawList_AddLine(dl, cx + math.cos(a) * r1, cy + math.sin(a) * r1,
          cx + math.cos(a) * r2, cy + math.sin(a) * r2, col, 1.4)
      end
    end
    if reaper.ImGui_DrawList_AddCircleFilled then
      reaper.ImGui_DrawList_AddCircleFilled(dl, cx, cy, 2.1, col, 12)
    end
  else
    -- Menu / command icon: three compact bars.
    if reaper.ImGui_DrawList_AddLine then
      for i = -1, 1 do
        reaper.ImGui_DrawList_AddLine(dl, cx - 7, cy + i * 4, cx + 7, cy + i * 4, col, 1.6)
      end
    end
  end
  return clicked
end

function M.header(ctx, state, env)
  local avail = content_width(ctx)
  local x0, y0 = cursor_pos(ctx)
  local sx0, sy0 = cursor_screen_pos(ctx)
  local gap = (Theme.metrics and Theme.metrics.gap) or S.md
  local stats = #state.visible .. " / " .. #state.plugins
  local ps = font(ctx, "small")
  local stats_w = text_width(ctx, stats)
  local lh_small = line_height(ctx)
  unfont(ctx, ps)

  local ph = font(ctx, "hero")
  local title_h = line_height(ctx)
  unfont(ctx, ph)
  local pm = font(ctx, "micro")
  local micro_h = line_height(ctx)
  unfont(ctx, pm)
  local icon_w = 28
  local icon_gap = S.sm
  local icons_w = icon_w * 2 + icon_gap
  local lay = Layout.header(avail, {
    gap = gap, control_h = control_h(), title_h = title_h,
    micro_h = micro_h, lh_small = lh_small, stats_w = stats_w,
    icons_w = icons_w,
  })
  local row_h = lay.row_h
  Skin.header(ctx, sx0, sy0, sx0 + avail, sy0 + row_h)
  local search_x, search_y, search_w = x0 + lay.search_x, y0 + lay.search_y, lay.search_w
  local fav_x, fav_y, fav_w = x0 + lay.fav_x, y0 + lay.fav_y, lay.fav_w
  local by = y0 + lay.brand_y
  set_cursor(ctx, x0 + lay.brand_x, by)
  ph = font(ctx, "hero")
  text_colored(ctx, C.text, "FX 浏览器")
  unfont(ctx, ph)
  set_cursor(ctx, x0 + lay.brand_x, by + title_h + 1)
  pm = font(ctx, "micro")
  text_colored(ctx, C.text_muted, "VISUAL PLUGIN LIBRARY")
  unfont(ctx, pm)

  set_cursor(ctx, search_x, search_y)
  if (state.search or "") ~= "" and reaper.ImGui_SetNextItemAllowOverlap then
    reaper.ImGui_SetNextItemAllowOverlap(ctx)
  end
  if reaper.ImGui_SetNextItemWidth then reaper.ImGui_SetNextItemWidth(ctx, search_w) end
  if state.focus_search then
    if reaper.ImGui_SetKeyboardFocusHere then
      pcall(reaper.ImGui_SetKeyboardFocusHere, ctx, 0)
    end
    state.focus_search = false
  end
  local changed, txt = reaper.ImGui_InputText(ctx, "##search", state.search or "")
  draw_input_hint(ctx, state.search or "", "搜索插件 / 厂商 / 类型")
  if changed then
    state.search = txt
    state.search_pending = true
    state.search_at = (Common.now and Common.now(ctx) or 0) + 0.12
  end
  draw_search_clear(ctx, state, search_x, search_y, search_w, control_h())

  set_cursor(ctx, fav_x, fav_y)
  local fav_clicked
  if state.favorites_only or state.quick_filter == "favorites" then
    fav_clicked = accent_button(ctx, "★ 收藏", fav_w, control_h())
  else
    fav_clicked = ghost_button(ctx, "☆ 收藏", fav_w, control_h())
  end
  if fav_clicked then
    local active = state.favorites_only or state.quick_filter == "favorites"
    state.favorites_only = not active
    state.quick_filter = active and "all" or "favorites"
    state.refilter = true
  end

  local pst = font(ctx, "small")
  set_cursor(ctx, x0 + lay.stats_x, y0 + lay.stats_y)
  text_colored(ctx, C.text_dim, stats)
  unfont(ctx, pst)

  local icon_x = x0 + lay.icons_x
  local icon_y = y0 + lay.icons_y
  set_cursor(ctx, icon_x, icon_y)
  if icon_button(ctx, "##settings_icon", "gear", icon_w, control_h()) then
    state.open_settings = true
  end
  set_cursor(ctx, icon_x + icon_w + icon_gap, icon_y)
  if icon_button(ctx, "##command_icon", "menu", icon_w, control_h()) then
    state.open_command_palette = true
  end
  state.command_anchor = {
    x = sx0 + lay.icons_x + icon_w * 2 + icon_gap,
    y = sy0 + lay.icons_y + control_h() + 6,
    left = sx0,
  }

  set_cursor(ctx, x0, y0 + row_h)
  reaper.ImGui_Separator(ctx)
end

local function labeled_vendor_combo(ctx, state, vendors, counts, x, y, combo_w)
  local label = "厂商"
  local lw = label_width(ctx, label)
  draw_toolbar_label(ctx, label, x, y)
  set_cursor(ctx, x + lw + S.sm, y)
  if reaper.ImGui_SetNextItemWidth then reaper.ImGui_SetNextItemWidth(ctx, combo_w) end
  if not reaper.ImGui_BeginCombo then return end
  local display = (state.vendor_filter == "All" or state.vendor_filter == "")
    and "全部厂商" or state.vendor_filter
  if not reaper.ImGui_BeginCombo(ctx, "##vendor_filter", display) then return end

  if reaper.ImGui_SetNextItemWidth then reaper.ImGui_SetNextItemWidth(ctx, -1) end
  local changed, txt = reaper.ImGui_InputText(ctx, "##vendor_filter_search",
    state.vendor_filter_search or "")
  if changed then state.vendor_filter_search = txt end
  draw_input_hint(ctx, state.vendor_filter_search or "", "搜索厂商…")
  reaper.ImGui_Spacing(ctx)

  if reaper.ImGui_Selectable(ctx, "全部厂商", state.vendor_filter == "All", Common.sel_flags) then
    state.vendor_filter = "All"
    state.refilter = true
  else
    local q = Config.search_norm(state.vendor_filter_search or "")
    local shown = 0
    for _, v in ipairs(vendors) do
      if v ~= "All" and (q == "" or Config.search_norm(v):find(q, 1, true)) then
        shown = shown + 1
        local row_label = v .. "  " .. tostring(counts[v] or 0)
        if reaper.ImGui_Selectable(ctx, row_label, state.vendor_filter == v, Common.sel_flags) then
          state.vendor_filter = v
          state.refilter = true
          break
        end
      end
    end
    if shown == 0 and q ~= "" then
      local pf = font(ctx, "small")
      text_colored(ctx, C.text_muted, "没有匹配的厂商")
      unfont(ctx, pf)
    end
  end
  reaper.ImGui_EndCombo(ctx)
end

local function popup_button(ctx, x, y, label, popup_id, w, accent, draw_items)
  set_cursor(ctx, x, y)
  local clicked
  if accent then clicked = accent_button(ctx, label, w, control_h())
  else clicked = ghost_button(ctx, label, w, control_h()) end
  if clicked and reaper.ImGui_OpenPopup then
    reaper.ImGui_OpenPopup(ctx, popup_id)
  end
  if reaper.ImGui_BeginPopup and reaper.ImGui_BeginPopup(ctx, popup_id) then
    Skin.popup(ctx)
    if draw_items and reaper.ImGui_MenuItem then draw_items() end
    if reaper.ImGui_EndPopup then reaper.ImGui_EndPopup(ctx) end
  end
end

function M.filters(ctx, state, env)
  local avail = content_width(ctx)
  if avail <= 0 then avail = 640 end
  local x0, y0 = cursor_pos(ctx)
  local _, _, vendors, vendor_counts, _, use_cases, use_case_counts =
    env.collect_filter_data(state)
  local gap = (Theme.metrics and Theme.metrics.gap) or S.md
  local label_gap = S.sm
  local lw = math.max(label_width(ctx, "格式"), label_width(ctx, "厂商"),
    label_width(ctx, "用途"))
  local reset_w, view_w = 72, 96
  -- 主筛选保持一行；分组、排序、浏览/管理模式收进“视图”菜单。
  local combo_w = math.max(84, math.min(140, math.floor(
    (avail - 3 * (lw + label_gap) - view_w - reset_w - 4 * gap) / 3)))

  local x, y = x0, y0
  local bottom = y0 + control_h()
  local right = x0 + avail
  local function ensure(w)
    if x + w > right and x > x0 then
      x = x0
      y = y + control_h() + S.sm
    end
    if y + control_h() > bottom then bottom = y + control_h() end
  end
  local function next_x(w)
    x = x + w + gap
    if y + control_h() > bottom then bottom = y + control_h() end
  end
  local function place_combo(label, current, items, w, on_change)
    local total = lw + label_gap + w
    ensure(total)
    local new_value, changed = labeled_combo(ctx, label, current, items, w, x, y)
    if changed and on_change then on_change(new_value) end
    next_x(total)
  end

  place_combo("格式", state.type_filter or "All", TYPE_FILTERS, combo_w, function(new_type)
    state.type_filter = new_type
    state.refilter = true
  end)

  local vendor_total = lw + label_gap + combo_w
  ensure(vendor_total)
  labeled_vendor_combo(ctx, state, vendors, vendor_counts, x, y, combo_w)
  next_x(vendor_total)

  local use_labels = { "全部用途" }
  local use_seen = {}
  for _, u in ipairs(use_cases) do
    if u ~= "All" and not use_seen[u] then
      use_seen[u] = true
      use_labels[#use_labels + 1] = u
    end
  end
  if state.use_case_filter ~= "All" and not use_seen[state.use_case_filter] then
    use_labels[#use_labels + 1] = state.use_case_filter
  end
  local use_current = state.use_case_filter == "All" and "全部用途"
    or state.use_case_filter
  place_combo("用途", use_current, use_labels, combo_w, function(new_label)
    state.use_case_filter = new_label == "全部用途" and "All" or new_label
    state.refilter = true
  end)

  ensure(view_w)
  popup_button(ctx, x, y, "视图 ▾##view_button", "##view_popup", view_w, false, function()
    for _, m in ipairs(GROUP_MODES) do
      if reaper.ImGui_MenuItem(ctx, m.label .. "##group_" .. m.value) then
        state.group_by = m.value
        state.refilter = true
      end
    end
    if reaper.ImGui_Separator then reaper.ImGui_Separator(ctx) end
    for _, s in ipairs(SORT_MODES) do
      if reaper.ImGui_MenuItem(ctx, "排序：" .. s.label .. "##sort_" .. s.value) then
        state.sort_by = s.value
        state.refilter = true
      end
    end
    if reaper.ImGui_Separator then reaper.ImGui_Separator(ctx) end
    if reaper.ImGui_MenuItem(ctx, "浏览模式##mode_browse") then
      state.browse_mode = "browse"
      state.refilter = true
    end
    if reaper.ImGui_MenuItem(ctx, "管理模式##mode_manage") then
      state.browse_mode = "manage"
      state.refilter = true
    end
  end)
  next_x(view_w)

  ensure(reset_w)
  set_cursor(ctx, x, y)
  if ghost_button(ctx, "重置", reset_w, control_h()) then
    Common.reset_filters(state)
  end
  next_x(reset_w)
  set_cursor(ctx, x0, bottom + S.xs)
  reaper.ImGui_Separator(ctx)
end

function M.actions(ctx, state, env)
  local avail = content_width(ctx)
  local x0, y0 = cursor_pos(ctx)
  local gap = S.sm
  local y = y0
  local bottom = y0 + control_h()
  local function progress(idx, total, p, ok)
    local err = Config.get_ext("last_capture_error", "")
    state.message = "抓取 " .. idx .. "/" .. total .. "：" .. (ok and "成功" or ("失败 " .. err))
  end
  local function recapture_progress(idx, total, p, ok)
    local err = Config.get_ext("last_capture_error", "")
    state.message = "重抓 " .. idx .. "/" .. total .. "：" .. (ok and "成功" or ("失败 " .. err))
  end

  local capture_w = 112
  local online_w = 96
  local right_x
  if Capture.is_batch_running() then
    set_cursor(ctx, x0, y)
    if accent_button(ctx, "暂停抓取", 96, control_h()) then
      Capture.stop()
      state.message = "批量抓取已暂停，可在“抓取”菜单继续"
    end
    set_cursor(ctx, x0 + 96 + gap, y)
    if ghost_button(ctx, "跳过当前", 84, control_h()) then
      local ok, msg = Capture.skip_current()
      state.message = msg
    end
    right_x = x0 + 96 + gap + 84 + gap
  else
    popup_button(ctx, x0, y, "抓取 ▾##capture_button", "##capture_popup", capture_w, true, function()
      if reaper.ImGui_MenuItem(ctx, "批量抓取缺失缩略图##cap_batch") then
        local ok, msg = Capture.start_batch(state.plugins, progress, function(done, skipped)
          state.message = "批量完成：成功 " .. done .. "，失败 " .. skipped
        end, false)
        state.message = msg
      end
      if reaper.ImGui_MenuItem(ctx, "继续抓取##cap_resume") then
        local ok, msg = Capture.start_batch(state.plugins, progress, function(done, skipped)
          state.message = "批量完成：成功 " .. done .. "，失败 " .. skipped
        end, true)
        state.message = msg
      end
      if reaper.ImGui_MenuItem(ctx, "抓取当前 FX##cap_current") then
        local ok, msg = Capture.capture_open_fx(state.plugins)
        state.message = msg
      end
      if reaper.ImGui_MenuItem(ctx, "重抓已有缩略图##cap_recapture") then
        local _, msg = Capture.recapture_existing(state.plugins, recapture_progress,
          function(done, skipped)
            state.message = "重抓完成：成功 " .. done .. "，失败 " .. skipped
          end)
        state.message = msg
      end
    end)
    right_x = x0 + capture_w + gap
  end

  -- 联网识别独立显示在抓取控件旁边，避免和抓取动作挤在同一个下拉里。
  set_cursor(ctx, right_x, y)
  if Online.is_running() then
    if accent_button(ctx, "停止联网##online_button", online_w, control_h()) then
      Online.stop()
      state.message = "已停止联网识别"
    end
  elseif ghost_button(ctx, "联网识别##online_button", online_w, control_h()) then
    if state.online_enabled == false then
      state.message = "联网识别已在设置中关闭"
    else
      local ok, msg = Online.start(state.plugins, env.online_callbacks(state))
      state.message = msg
    end
  end
  right_x = right_x + online_w + gap

  local refresh_w = 84
  local rx = x0 + math.max(0, avail - refresh_w)
  local min_x = right_x
  if rx < min_x then rx = min_x end
  set_cursor(ctx, rx, y)
  if ghost_button(ctx, "刷新##refresh_button", refresh_w, control_h()) then
    state.rescan = true
  end

  local sel_n = env.selected_count(state)
  if state.browse_mode == "manage" and sel_n >= 2 then
    y = y0 + control_h() + gap
    bottom = y + control_h()
    local bx = x0
    local function action(label, width, accent, on_click)
      if bx + width > x0 + avail and bx > x0 then
        bx = x0
        y = y + control_h() + gap
        bottom = y + control_h()
      end
      set_cursor(ctx, bx, y)
      local clicked = accent and accent_button(ctx, label, width, control_h())
        or ghost_button(ctx, label, width, control_h())
      bx = bx + width + gap
      if clicked and on_click then on_click() end
    end
    action("合并所选 (" .. tostring(sel_n) .. ")", 118, true, function()
      local idents = env.selected_idents(state)
      if #idents < 2 then
        state.message = "请至少选择两个插件"
      else
        env.push_undo(state, "合并插件")
        local group, err = Merges.merge(idents)
        if group then
          state.message = "已合并 " .. #group.members .. " 个插件"
          env.clear_selected(state)
          env.refresh_all(state)
        else
          state.message = err or "合并失败"
        end
      end
    end)
    action("批量加标签", 96, false, function()
      state.tags_target = nil
      state.tags_batch = true
      state.open_tags_popup = true
    end)
    action("加入集合", 88, false, function() state.open_collection_popup = true end)
    action("清除多选", 88, false, function()
      env.clear_selected(state)
      state.message = "已清除多选"
    end)
  end

  local msg = state.message or ""
  local status_y = bottom + S.xs
  if msg ~= "" then
    local col = C.text_dim
    local failed = tonumber(msg:match("失败%s*(%d+)"))
    if msg:find("错误", 1, true)
      or (msg:find("失败", 1, true) and failed ~= 0) then
      col = C.red
    elseif msg:find("完成", 1, true) or msg:find("成功", 1, true) then
      col = C.green
    end
    local pm = font(ctx, "small")
    local lh = line_height(ctx)
    local shown = fit_text(ctx, msg, avail)
    set_cursor(ctx, x0, status_y)
    text_colored(ctx, col, shown)
    unfont(ctx, pm)
    status_y = status_y + lh + S.xxs
  end
  set_cursor(ctx, x0, status_y)
end

return M
