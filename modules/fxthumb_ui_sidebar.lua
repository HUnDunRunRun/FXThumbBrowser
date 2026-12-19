local M = {}

local Config = require("fxthumb_config")
local Store = require("fxthumb_store")
local Layout = require("fxthumb_layout")
local Theme = require("fxthumb_theme")
local Usage = require("fxthumb_usage")
local Common = require("fxthumb_ui_common")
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
local content_height = Common.content_height
local cursor_screen_pos = Common.cursor_screen_pos
local get_scroll_y = Common.get_scroll_y
local cursor_pos = Common.cursor_pos
local set_cursor = Common.set_cursor
local add_rounded_rect = Common.add_rounded_rect
local accent_button = Common.accent_button
local ghost_button = Common.ghost_button
local labeled_combo = Common.labeled_combo
local section_label = Common.section_label
local function control_h()
  return (Theme.metrics and Theme.metrics.control_h) or Common.control_h()
end
local SIDEBAR_HEADER_H = 32
local SIDEBAR_ROW_H = 30
local SIDEBAR_SEARCH_H = 30

local function push_row_spacing(ctx)
  local idx = reaper.ImGui_StyleVar_ItemSpacing
  if idx and reaper.ImGui_PushStyleVar then
    reaper.ImGui_PushStyleVar(ctx, idx(), S.sm, S.xxs)
    return true
  end
  return false
end

local function pop_row_spacing(ctx, pushed)
  if pushed and reaper.ImGui_PopStyleVar then reaper.ImGui_PopStyleVar(ctx, 1) end
end

-- 自绘侧栏行：左侧名称、右侧计数，选中态用左侧强调条 + 柔和底色。
local function sidebar_row(ctx, id, label, count, selected, opts)
  opts = opts or {}
  local w = content_width(ctx)
  if w <= 0 then w = 180 end
  local h = opts.height or SIDEBAR_ROW_H
  local clicked = false
  if reaper.ImGui_InvisibleButton then
    clicked = reaper.ImGui_InvisibleButton(ctx, "##" .. id, w, h)
    local hovered = reaper.ImGui_IsItemHovered and reaper.ImGui_IsItemHovered(ctx) or false
    local pressed = reaper.ImGui_IsItemActive and reaper.ImGui_IsItemActive(ctx) or false
    if reaper.ImGui_GetItemRectMin and reaper.ImGui_GetItemRectMax and reaper.ImGui_GetWindowDrawList then
      local minx, miny = reaper.ImGui_GetItemRectMin(ctx)
      local maxx, maxy = reaper.ImGui_GetItemRectMax(ctx)
      local dl = reaper.ImGui_GetWindowDrawList(ctx)
      local bg
      if pressed then bg = C.pressed_bg
      elseif selected then bg = C.selected_bg
      elseif hovered then bg = C.hover_bg end
      if bg and reaper.ImGui_DrawList_AddRectFilled then
        reaper.ImGui_DrawList_AddRectFilled(dl, minx, miny, maxx, maxy, bg, R.control)
      end
      local border_col = pressed and C.pressed_border
        or (selected and C.selected_border or (hovered and C.hover_border or nil))
      if border_col then
        add_rounded_rect(dl, minx, miny, maxx, maxy, border_col, R.control,
          pressed and 2 or 1)
      end
      if selected and reaper.ImGui_DrawList_AddRectFilled then
        reaper.ImGui_DrawList_AddRectFilled(dl, minx, miny, minx + 3, maxy,
          pressed and C.pressed_border or C.selected_border, 1)
      end
      local label_col = pressed and C.pressed_text
        or (selected and C.selected_text
          or (opts.reset and C.text_muted or (hovered and C.hover_text or C.text_dim)))
      local count_col = pressed and C.pressed_text
        or (selected and C.accent or C.text_muted)
      local pad = (Theme.metrics and Theme.metrics.pad_x) or S.sm
      local count_s = count ~= nil and tostring(count) or ""
      local lp = font(ctx, "small")
      local lh = line_height(ctx)
      local cp = font(ctx, "micro")
      local cw = count_s ~= "" and text_width(ctx, count_s) or 0
      local ch = line_height(ctx)
      unfont(ctx, cp)
      local avail_w = w - pad * 2 - (cw > 0 and (cw + S.sm) or 0)
      local shown = fit_text(ctx, label, avail_w)
      local ty = miny + (h - lh) / 2
      if reaper.ImGui_DrawList_AddText then
        reaper.ImGui_DrawList_AddText(dl, minx + pad + (selected and 2 or 0), ty, label_col, shown)
      end
      unfont(ctx, lp)
      if count_s ~= "" and reaper.ImGui_DrawList_AddText then
        local cp2 = font(ctx, "micro")
        local cw2 = text_width(ctx, count_s)
        reaper.ImGui_DrawList_AddText(dl, maxx - pad - cw2, miny + (h - ch) / 2,
          count_col, count_s)
        unfont(ctx, cp2)
      end
    end
  elseif reaper.ImGui_Selectable then
    local full = label .. (count ~= nil and ("  " .. tostring(count)) or "")
    clicked = reaper.ImGui_Selectable(ctx, full .. "##" .. id, selected, sel_flags)
  end
  return clicked
end

local function sidebar_chip(ctx, id, label, count, selected, w, h)
  local clicked = false
  if reaper.ImGui_InvisibleButton then
    clicked = reaper.ImGui_InvisibleButton(ctx, "##" .. id, w, h)
    local hovered = reaper.ImGui_IsItemHovered and reaper.ImGui_IsItemHovered(ctx) or false
    local pressed = reaper.ImGui_IsItemActive and reaper.ImGui_IsItemActive(ctx) or false
    if reaper.ImGui_GetItemRectMin and reaper.ImGui_GetItemRectMax and reaper.ImGui_GetWindowDrawList then
      local minx, miny = reaper.ImGui_GetItemRectMin(ctx)
      local maxx, maxy = reaper.ImGui_GetItemRectMax(ctx)
      local dl = reaper.ImGui_GetWindowDrawList(ctx)
      local bg = pressed and C.pressed_bg
        or (selected and C.selected_bg
          or (hovered and C.hover_bg or C.surface))
      if reaper.ImGui_DrawList_AddRectFilled then
        reaper.ImGui_DrawList_AddRectFilled(dl, minx, miny, maxx, maxy, bg, R.control)
      end
      add_rounded_rect(dl, minx, miny, maxx, maxy,
        pressed and C.pressed_border
          or (selected and C.selected_border
            or (hovered and C.hover_border or C.border)),
        R.control, pressed and 2 or 1)
      local label_col = pressed and C.pressed_text
        or (selected and C.selected_text or (hovered and C.hover_text or C.text_dim))
      local count_col = pressed and C.pressed_text
        or (selected and C.accent or C.text_muted)
      local pad = S.sm
      local count_s = count ~= nil and tostring(count) or ""
      local lp = font(ctx, "small")
      local lh = line_height(ctx)
      local cp = font(ctx, "micro")
      local cw = count_s ~= "" and text_width(ctx, count_s) or 0
      local ch = line_height(ctx)
      unfont(ctx, cp)
      local avail_w = w - pad * 2 - (cw > 0 and (cw + S.xs) or 0)
      local shown = fit_text(ctx, label, avail_w)
      if reaper.ImGui_DrawList_AddText then
        reaper.ImGui_DrawList_AddText(dl, minx + pad, miny + (h - lh) / 2, label_col, shown)
      end
      unfont(ctx, lp)
      if count_s ~= "" and reaper.ImGui_DrawList_AddText then
        local cp2 = font(ctx, "micro")
        local cw2 = text_width(ctx, count_s)
        reaper.ImGui_DrawList_AddText(dl, maxx - pad - cw2, miny + (h - ch) / 2,
          count_col, count_s)
        unfont(ctx, cp2)
      end
    end
  elseif reaper.ImGui_Button then
    clicked = reaper.ImGui_Button(ctx, label .. "##" .. id, w, h)
  end
  return clicked
end

local function sidebar_section(ctx, state, key, label, open, count, h, sticky)
  local w = content_width(ctx)
  if w <= 0 then w = 180 end
  h = h or SIDEBAR_HEADER_H
  local clicked = false
  if reaper.ImGui_InvisibleButton then
    clicked = reaper.ImGui_InvisibleButton(ctx, "##sec_" .. key, w, h)
    local hovered = reaper.ImGui_IsItemHovered and reaper.ImGui_IsItemHovered(ctx) or false
    local pressed = reaper.ImGui_IsItemActive and reaper.ImGui_IsItemActive(ctx) or false
    if reaper.ImGui_GetItemRectMin and reaper.ImGui_GetItemRectMax and reaper.ImGui_GetWindowDrawList then
      local minx, miny = reaper.ImGui_GetItemRectMin(ctx)
      local maxx, maxy = reaper.ImGui_GetItemRectMax(ctx)
      local dl = reaper.ImGui_GetWindowDrawList(ctx)
      if reaper.ImGui_DrawList_AddRectFilled then
        if pressed then
          reaper.ImGui_DrawList_AddRectFilled(dl, minx, miny, maxx, maxy, C.pressed_bg, R.control)
        elseif sticky then
          reaper.ImGui_DrawList_AddRectFilled(dl, minx, miny, maxx, maxy, C.header_bg, 0)
        elseif hovered then
          reaper.ImGui_DrawList_AddRectFilled(dl, minx, miny, maxx, maxy, C.hover_bg, R.control)
        end
      end
      if pressed or hovered then
        add_rounded_rect(dl, minx, miny, maxx, maxy,
          pressed and C.pressed_border or C.hover_border, R.control,
          pressed and 2 or 1)
      end
      if sticky and reaper.ImGui_DrawList_AddLine then
        reaper.ImGui_DrawList_AddLine(dl, minx, maxy - 0.5, maxx, maxy - 0.5, C.border, 1)
      end
      local col = pressed and C.pressed_text
        or ((hovered and C.hover_text) or (sticky and C.text_dim or C.text_muted))
      local cy = miny + h / 2
      local drew_triangle = false
      if reaper.ImGui_DrawList_AddTriangleFilled then
        -- 直接画三角形，避免字体缺字时折叠状态显示成问号。
        if open then
          reaper.ImGui_DrawList_AddTriangleFilled(dl,
            minx + S.sm, cy - 3, minx + S.sm + 6, cy - 3, minx + S.sm + 3, cy + 2, col)
        else
          reaper.ImGui_DrawList_AddTriangleFilled(dl,
            minx + S.sm + 1, cy - 4, minx + S.sm + 1, cy + 4, minx + S.sm + 6, cy, col)
        end
        drew_triangle = true
      end
      local lp = font(ctx, "bold")
      local lh = line_height(ctx)
      if reaper.ImGui_DrawList_AddText then
        if not drew_triangle then
          reaper.ImGui_DrawList_AddText(dl, minx + S.sm, miny + (h - lh) / 2,
            col, open and "v" or ">")
        end
        reaper.ImGui_DrawList_AddText(dl, minx + S.sm + 14, miny + (h - lh) / 2, col, label)
      end
      unfont(ctx, lp)
      if count ~= nil then
        local cp = font(ctx, "micro")
        local count_s = tostring(count)
        local cw = text_width(ctx, count_s)
        local ch = line_height(ctx)
        if reaper.ImGui_DrawList_AddText then
          reaper.ImGui_DrawList_AddText(dl, maxx - S.sm - cw, miny + (h - ch) / 2,
            pressed and C.pressed_text or C.text_muted, count_s)
        end
        unfont(ctx, cp)
      end
    end
  elseif reaper.ImGui_Selectable then
    clicked = reaper.ImGui_Selectable(ctx, (open and "v " or "> ") .. label .. "##sec_" .. key,
      open, sel_flags)
  end
  if clicked then
    open = not open
    state[key] = open
    Config.set_ext(key, open and "1" or "0")
  end
  return open
end

local function sidebar_search(ctx, state)
  if not reaper.ImGui_InputText then return end
  if reaper.ImGui_SetNextItemWidth then reaper.ImGui_SetNextItemWidth(ctx, -1) end
  local changed, txt = reaper.ImGui_InputText(ctx, "##vendor_search", state.vendor_search or "")
  if changed then state.vendor_search = txt end
  if (state.vendor_search or "") == ""
    and reaper.ImGui_GetItemRectMin and reaper.ImGui_GetWindowDrawList then
    local active = reaper.ImGui_IsItemActive and reaper.ImGui_IsItemActive(ctx) or false
    if not active then
      local minx, miny = reaper.ImGui_GetItemRectMin(ctx)
      local maxx, maxy = reaper.ImGui_GetItemRectMax(ctx)
      local dl = reaper.ImGui_GetWindowDrawList(ctx)
      local lp = font(ctx, "small")
      local lh = line_height(ctx)
      if reaper.ImGui_DrawList_AddText then
        reaper.ImGui_DrawList_AddText(dl, minx + S.sm, miny + ((maxy - miny) - lh) / 2,
          C.text_muted, "搜索厂商…")
      end
      unfont(ctx, lp)
    end
  end
end

local function build_sidebar_layout(state, kinds, kind_counts, use_cases,
  use_case_counts, vendors, vendor_counts, q)
  local entries, headers = {}, {}
  local y = 0
  local mode = state.sidebar_mode or "all"
  local show_all = mode == "all"
  local show_kind = show_all or mode == "kind"
  local show_use_case = show_all or mode == "use_case"
  local show_vendor = show_all or mode == "vendor"
  local function add_header(key, label, open, count)
    if #entries > 0 then y = y + S.sm end
    local e = { kind = "header", key = key, label = label, open = open,
      count = count, y = y, h = SIDEBAR_HEADER_H }
    entries[#entries + 1] = e
    headers[#headers + 1] = e
    y = y + SIDEBAR_HEADER_H + S.xs
  end
  local function add_row(id, label, count, selected, filter, value, reset)
    entries[#entries + 1] = { kind = "row", id = id, label = label, count = count,
      selected = selected, reset = reset, filter = filter, value = value,
      y = y, h = SIDEBAR_ROW_H }
    y = y + SIDEBAR_ROW_H
  end

  local kind_open = state.kind_open ~= false
  if show_kind then
    add_header("kind_open", "功能类型", kind_open, #kinds - 1)
  end
  if show_kind and kind_open then
    add_row("kind_All", "全部类型", #state.plugins,
      (state.kind_filter or "All") == "All", "kind", "All", true)
    for _, k in ipairs(kinds) do
      if k ~= "All" then
        add_row("kind_" .. k, k, kind_counts[k] or 0,
          state.kind_filter == k, "kind", k, false)
      end
    end
  end

  local use_case_open = state.use_case_open ~= false
  if show_use_case then
    add_header("use_case_open", "使用场景", use_case_open, #use_cases - 1)
  end
  if show_use_case and use_case_open then
    add_row("use_case_All", "全部用途", #state.plugins,
      (state.use_case_filter or "All") == "All", "use_case", "All", true)
    for _, u in ipairs(use_cases) do
      if u ~= "All" then
        add_row("use_case_" .. u, u, use_case_counts[u] or 0,
          state.use_case_filter == u, "use_case", u, false)
      end
    end
  end

  local vendor_open = state.vendor_open ~= false
  if show_vendor then
    add_header("vendor_open", "厂商", vendor_open, #vendors - 1)
  end
  if show_vendor and vendor_open then
    entries[#entries + 1] = { kind = "search", y = y, h = SIDEBAR_SEARCH_H }
    y = y + SIDEBAR_SEARCH_H + S.xs
    add_row("vendor_All", "全部厂商", #state.plugins,
      (state.vendor_filter or "All") == "All", "vendor", "All", true)
    local shown = 0
    for idx, v in ipairs(vendors) do
      if v ~= "All" and (q == "" or Config.search_norm(v):find(q, 1, true)) then
        shown = shown + 1
        add_row("vendor_" .. idx, v, vendor_counts[v] or 0,
          state.vendor_filter == v, "vendor", v, false)
      end
    end
    if shown == 0 and q ~= "" then
      entries[#entries + 1] = { kind = "empty", label = "没有匹配的厂商",
        y = y, h = SIDEBAR_ROW_H }
      y = y + SIDEBAR_ROW_H
    end
  end
  y = y + S.sm
  return entries, headers, y
end

local function active_sidebar_header(headers, scroll_y)
  local active = nil
  for _, h in ipairs(headers) do
    if h.y <= scroll_y + 0.5 then active = h else break end
  end
  return active
end

function M.draw(ctx, state, env)
  if ghost_button(ctx, "‹ 收起侧栏", 96, 24) then
    state.sidebar_collapsed = true
    Config.set_ext("sidebar_collapsed", "1")
  end
  reaper.ImGui_Spacing(ctx)
  local pt = font(ctx, "hero")
  text_colored(ctx, C.text, "插件库")
  unfont(ctx, pt)
  local pm = font(ctx, "micro")
  text_colored(ctx, C.text_muted, "BROWSE BY VISUAL MEMORY")
  unfont(ctx, pm)
  reaper.ImGui_Spacing(ctx)
  if reaper.ImGui_Separator then reaper.ImGui_Separator(ctx) end
  reaper.ImGui_Spacing(ctx)

  local quick_open = sidebar_section(ctx, state, "quick_access_open", "快速访问",
    state.quick_access_open == true, nil, nil, false)
  local inner = content_width(ctx)
  if inner <= 0 then inner = 180 end
  local kinds, kind_counts, vendors, vendor_counts, fav_count,
    use_cases, use_case_counts = env.collect_filter_data(state)
  if quick_open then
    local missing_count, other_count = 0, 0
    for _, p in ipairs(state.plugins or {}) do
      if not Store.thumb_exists(p) then missing_count = missing_count + 1 end
      if p.kind == "Other" then other_count = other_count + 1 end
    end
    local quick = state.quick_filter or "all"
    local all_selected = state.kind_filter == "All" and state.vendor_filter == "All"
      and state.use_case_filter == "All" and not state.favorites_only
      and (state.thumb_filter or "all") == "all"
      and quick == "all" and (state.collection_filter or "All") == "All"
      and (state.tag_filter or "") == ""
    local chip_h = 30
    local recent_count, frequent_count = Usage.counts(state.plugins)
    local recent_active = quick == "recent"
    local frequent_active = quick == "frequent"
    local missing_active = quick == "missing" or state.thumb_filter == "missing"
    local other_active = quick == "other"
    local all_clicked, recent_clicked, frequent_clicked
    local missing_clicked, other_clicked
    local chips = {
      { id = "chip_all", label = "全部插件", count = #state.plugins, sel = all_selected, kind = "all" },
      { id = "chip_recent", label = "最近", count = recent_count, sel = recent_active, kind = "recent" },
      { id = "chip_frequent", label = "常用", count = frequent_count, sel = frequent_active, kind = "frequent" },
      { id = "chip_missing", label = "待补图", count = missing_count, sel = missing_active, kind = "missing" },
      { id = "chip_other", label = "待分类", count = other_count, sel = other_active, kind = "other" },
    }
    local results = {}
    if inner < 190 then
      for _, c in ipairs(chips) do
        results[c.kind] = sidebar_chip(ctx, c.id, c.label, c.count, c.sel, inner, chip_h)
      end
    else
      local gap = S.xs
      local w = math.max(54, math.floor((inner - gap) / 2))
      for r = 0, math.ceil(#chips / 2) - 1 do
        local rx, ry = cursor_pos(ctx)
        local cx = rx
        for j = 1, 2 do
          local c = chips[r * 2 + j]
          if c then
            set_cursor(ctx, cx, ry)
            results[c.kind] = sidebar_chip(ctx, c.id, c.label, c.count, c.sel, w, chip_h)
            cx = cx + w + gap
          end
        end
        set_cursor(ctx, rx, ry + chip_h + S.xs)
      end
    end
    all_clicked, recent_clicked = results.all, results.recent
    frequent_clicked = results.frequent
    missing_clicked, other_clicked = results.missing, results.other
    if all_clicked then
      state.kind_filter, state.vendor_filter, state.use_case_filter = "All", "All", "All"
      state.favorites_only = false
      state.quick_filter = "all"
      state.collection_filter = "All"
      state.tag_filter = ""
      state.refilter = true
    end
    if recent_clicked then
      state.favorites_only = false
      state.quick_filter = recent_active and "all" or "recent"
      state.refilter = true
    end
    if frequent_clicked then
      state.favorites_only = false
      state.quick_filter = frequent_active and "all" or "frequent"
      state.refilter = true
    end
    if missing_clicked then
      state.favorites_only = false
      state.quick_filter = "all"
      state.thumb_filter = missing_active and "all" or "missing"
      state.refilter = true
    end
    if other_clicked then
      state.favorites_only = false
      state.quick_filter = other_active and "all" or "other"
      state.kind_filter = "All"
      state.refilter = true
    end
    reaper.ImGui_Spacing(ctx)
  end

  local sidebar_labels = { "全部", "类型", "厂商", "用途" }
  local sidebar_values = { all = "全部", kind = "类型", vendor = "厂商", use_case = "用途" }
  local cur_mode = sidebar_values[state.sidebar_mode or "all"] or "全部"
  local q = Config.search_norm(state.vendor_search or "")
  local sx, sy = cursor_pos(ctx)
  local entries, headers, total_h
  local new_mode, mode_changed = labeled_combo(ctx, "侧栏", cur_mode, sidebar_labels,
    math.max(64, inner - 46), sx, sy)
  if mode_changed then
    for value, label in pairs(sidebar_values) do
      if label == new_mode then state.sidebar_mode = value end
    end
    Config.set_ext("sidebar_mode", state.sidebar_mode)
    entries, headers, total_h = build_sidebar_layout(state, kinds, kind_counts,
      use_cases, use_case_counts, vendors, vendor_counts, q)
  end
  set_cursor(ctx, sx, sy + control_h() + S.xs)
  entries, headers, total_h = build_sidebar_layout(state, kinds, kind_counts,
    use_cases, use_case_counts, vendors, vendor_counts, q)

  local scroll_open = reaper.ImGui_BeginChild(ctx, "fx_sidebar_scroll", 0, 0, child_flags)
  if not scroll_open then
    reaper.ImGui_EndChild(ctx)
    return
  end
  local scroll_y = get_scroll_y(ctx)
  local view_h = content_height(ctx)
  if not view_h or view_h <= 0 then view_h = 100000 end
  if view_h < 40 then view_h = 40 end
  local view_x, start_sy = cursor_screen_pos(ctx)
  local view_top = start_sy + scroll_y
  local view_w = content_width(ctx)

  if reaper.ImGui_Dummy then
    set_cursor(ctx, 0, 0)
    reaper.ImGui_Dummy(ctx, 1, total_h)
  end

  local active = active_sidebar_header(headers, scroll_y)
  local function mouse_in_sticky()
    if not active or not reaper.ImGui_GetMousePos then return false end
    local mx, my = reaper.ImGui_GetMousePos(ctx)
    return mx and my and mx >= view_x and mx <= view_x + view_w
      and my >= view_top and my < view_top + active.h
  end
  local i = 1
  while i <= #entries do
    local e = entries[i]
    local visible = (e.y + e.h > scroll_y) and (e.y < scroll_y + view_h)
    local hidden = active and e.y < scroll_y + active.h and e.y + e.h > scroll_y
    if e == active then
      -- 当前分组的标题由顶部吸顶层绘制，正文里不再重复。
    elseif visible and (e.kind == "row" or not hidden) then
      if e.kind == "header" then
        set_cursor(ctx, 0, e.y)
        sidebar_section(ctx, state, e.key, e.label, e.open, e.count, e.h, false)
      elseif e.kind == "row" then
        set_cursor(ctx, 0, e.y)
        local clicked = sidebar_row(ctx, e.id, e.label, e.count, e.selected,
          { height = e.h, reset = e.reset })
        if clicked and not mouse_in_sticky() then
          if e.filter == "kind" then state.kind_filter = e.value
          elseif e.filter == "use_case" then state.use_case_filter = e.value
          elseif e.filter == "vendor" then state.vendor_filter = e.value end
          state.refilter = true
        end
      elseif e.kind == "search" then
        set_cursor(ctx, 0, e.y)
        sidebar_search(ctx, state)
        local new_q = Config.search_norm(state.vendor_search or "")
        if new_q ~= q then
          q = new_q
          entries, headers, total_h = build_sidebar_layout(state, kinds, kind_counts,
            use_cases, use_case_counts, vendors, vendor_counts, q)
          if reaper.ImGui_Dummy then
            set_cursor(ctx, 0, 0)
            reaper.ImGui_Dummy(ctx, 1, total_h)
          end
          active = active_sidebar_header(headers, scroll_y)
          local seen_search, next_index = false, nil
          for j, ne in ipairs(entries) do
            if seen_search then next_index = j; break end
            if ne.kind == "search" then seen_search = true end
          end
          i = (next_index or (#entries + 1)) - 1
        end
      elseif e.kind == "empty" then
        local pf = font(ctx, "small")
        local lh = line_height(ctx)
        set_cursor(ctx, S.sm, e.y + (e.h - lh) / 2)
        text_colored(ctx, C.text_muted, e.label)
        unfont(ctx, pf)
      end
    end
    i = i + 1
  end

  active = active_sidebar_header(headers, scroll_y)
  if active then
    -- 将吸顶标题作为滚动内容的最后一个 item 画出来，层级高于正文，
    -- 同时 InvisibleButton 仍能接收折叠点击。
    set_cursor(ctx, 0, scroll_y)
    sidebar_section(ctx, state, active.key, active.label, active.open, active.count,
      active.h, true)
  end
  reaper.ImGui_EndChild(ctx)
end

function M.draw_collapsed(ctx, state, env)
  reaper.ImGui_Spacing(ctx)
  if ghost_button(ctx, "»", 34, 26) then
    state.sidebar_collapsed = false
    Config.set_ext("sidebar_collapsed", "0")
  end
  reaper.ImGui_Spacing(ctx)
  local pm = font(ctx, "micro")
  text_colored(ctx, C.text_muted, "插件库")
  unfont(ctx, pm)
end

local function draw_search_clear(ctx, state, x, y, w, h)
  if (state.search or "") == "" then return end
  if not reaper.ImGui_InvisibleButton then return end
  local side = 22
  local bx = x + w - side - 4
  local by = y + (h - side) / 2
  set_cursor(ctx, bx, by)
  local sx, sy = bx, by
  if reaper.ImGui_GetCursorScreenPos then
    sx, sy = reaper.ImGui_GetCursorScreenPos(ctx)
    sx, sy = sx or bx, sy or by
  end
  local clicked = reaper.ImGui_InvisibleButton(ctx, "##search_clear", side, side)
  local hovered = false
  if reaper.ImGui_IsItemHovered then
    hovered = reaper.ImGui_IsItemHovered(ctx) and true or false
  end
  local pressed = reaper.ImGui_IsItemActive and reaper.ImGui_IsItemActive(ctx) or false
  local dl = reaper.ImGui_GetWindowDrawList and reaper.ImGui_GetWindowDrawList(ctx)
  if dl and (hovered or pressed) then
    if reaper.ImGui_DrawList_AddRectFilled then
      reaper.ImGui_DrawList_AddRectFilled(dl, sx, sy, sx + side, sy + side,
        pressed and C.pressed_bg or C.hover_bg, R.control)
    end
    add_rounded_rect(dl, sx, sy, sx + side, sy + side,
      pressed and C.pressed_border or C.hover_border, R.control, pressed and 2 or 1)
  end
  if dl and reaper.ImGui_DrawList_AddText then
    local pu = font(ctx, "small")
    local lh = line_height(ctx)
    local tw = text_width(ctx, "×")
    -- DrawList 使用屏幕坐标；搜索框布局坐标是窗口内坐标，必须先转换。
    reaper.ImGui_DrawList_AddText(dl, sx + (side - tw) / 2, sy + (side - lh) / 2,
      pressed and C.pressed_text or (hovered and C.hover_text or C.text_muted), "×")
    unfont(ctx, pu)
  end
  if clicked then
    state.search = ""
    state.search_pending = false
    state.search_at = nil
    state.refilter = true
  end
end

M.draw_search_clear = draw_search_clear

return M
