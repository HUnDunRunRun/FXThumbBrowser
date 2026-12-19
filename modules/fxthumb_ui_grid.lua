local M = {}

local Config = require("fxthumb_config")
local Catalog = require("fxthumb_catalog")
local Store = require("fxthumb_store")
local Layout = require("fxthumb_layout")
local Usage = require("fxthumb_usage")
local Merges = require("fxthumb_merges")
local Theme = require("fxthumb_theme")
local Skin  = require("fxthumb_skin")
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
local sanitize = Common.sanitize
local content_width = Common.content_width
local content_height = Common.content_height
local cursor_pos = Common.cursor_pos
local cursor_screen_pos = Common.cursor_screen_pos
local set_cursor = Common.set_cursor
local get_scroll_y = Common.get_scroll_y
local shift_down = Common.shift_down
local add_rounded_rect = Common.add_rounded_rect
local push_colors = Common.push_colors
local pop_colors = Common.pop_colors
local push_draw_clip = Common.push_draw_clip
local pop_draw_clip = Common.pop_draw_clip
local push_window_clip = Common.push_window_clip
local pop_window_clip = Common.pop_window_clip

local ENV = {}
local TIP_DELAY = 0.30
local TIP_W = 360
local TIP_IMG_H = 210
local hover_state = { ident = nil, plugin = nil, since = 0, hovered = false, rect = nil }
local tooltip_state = { rect = nil }
local marquee_states = {}
local group_cache = {}
local badge_cache = {}
local last_marquee_version = nil

function M.configure(env)
  ENV = env or {}
end

M.hover_state = hover_state
M.tooltip_state = tooltip_state

local function badge_measure(ctx, label)
  local shown = trunc(label or "Other", 16)
  local key = tostring(Theme.current_font and Theme.current_font() or "normal")
    .. "|" .. tostring(Theme.scale or 1)
    .. "|" .. tostring(Theme.font_generation or 0) .. "|" .. shown
  local cached = badge_cache[key]
  if cached then return cached[1], cached[2], cached[3], cached[4] end
  local pushed = font(ctx, "small")
  local tw = text_width(ctx, shown)
  local th = line_height(ctx)
  unfont(ctx, pushed)
  local w = math.min(140, math.max(36, tw + 16))
  badge_cache[key] = { w, shown, tw, th }
  return w, shown, tw, th
end

local function draw_kind_badge(ctx, dl, minx, miny, kind)
  if not dl or not reaper.ImGui_DrawList_AddRectFilled then return end
  local label = kind or "Other"
  local w, shown, tw, th = badge_measure(ctx, label)
  local x0, y0 = minx + 8, miny + 8
  local x1, y1 = x0 + w, y0 + 22
  -- 深色不透明底 + 类型色描边：即使插件截图本身很亮，徽章文字也保持可读。
  reaper.ImGui_DrawList_AddRectFilled(dl, x0, y0, x1, y1, C.badge_bg, 6)
  add_rounded_rect(dl, x0, y0, x1, y1, Theme.with_alpha(Theme.kind_color(label), 0xD0), 6, 1)
  if reaper.ImGui_DrawList_AddText then
    local pushed = font(ctx, "small")
    local clip = push_draw_clip(ctx, dl, x0, y0, x1, y1)
    reaper.ImGui_DrawList_AddText(dl, x0 + (w - tw) / 2, y0 + (22 - th) / 2,
      Theme.kind_color(label), shown)
    pop_draw_clip(ctx, dl, clip)
    unfont(ctx, pushed)
  end
end

local function draw_inline_badge(ctx, label, color, w)
  if not reaper.ImGui_GetCursorScreenPos or not reaper.ImGui_GetWindowDrawList then
    text_colored(ctx, color, label)
    return w
  end
  local measured_w, shown, tw, th = badge_measure(ctx, label)
  w = w or measured_w
  local x, y = reaper.ImGui_GetCursorScreenPos(ctx)
  local dl = reaper.ImGui_GetWindowDrawList(ctx)
  if reaper.ImGui_DrawList_AddRectFilled then
    reaper.ImGui_DrawList_AddRectFilled(dl, x, y, x + w, y + 22, C.badge_bg, 6)
  end
  add_rounded_rect(dl, x, y, x + w, y + 22, Theme.with_alpha(color, 0xD0), 6, 1)
  if reaper.ImGui_DrawList_AddText then
    local pushed = font(ctx, "small")
    local clip = push_draw_clip(ctx, dl, x, y, x + w, y + 22)
    reaper.ImGui_DrawList_AddText(dl, x + (w - tw) / 2, y + (22 - th) / 2, color, shown)
    pop_draw_clip(ctx, dl, clip)
    unfont(ctx, pushed)
  end
  reaper.ImGui_Dummy(ctx, w, 22)
  return w
end

local function draw_preview(ctx, img)
  if reaper.ImGui_DrawList_AddImage and reaper.ImGui_GetCursorScreenPos
    and reaper.ImGui_GetWindowDrawList then
    local x, y = reaper.ImGui_GetCursorScreenPos(ctx)
    local dl = reaper.ImGui_GetWindowDrawList(ctx)
    if reaper.ImGui_DrawList_AddRectFilled then
      reaper.ImGui_DrawList_AddRectFilled(dl, x, y, x + TIP_W, y + TIP_IMG_H, C.surface, 8)
    end
    if img then
      -- 按原始比例缩放并居中，避免不同纵横比的截图被拉伸。
      local iw, ih = Store.image_size(img)
      local scale = math.min(TIP_W / iw, TIP_IMG_H / ih)
      local dw, dh = iw * scale, ih * scale
      local ix = x + (TIP_W - dw) / 2
      local iy = y + (TIP_IMG_H - dh) / 2
      reaper.ImGui_DrawList_AddImage(dl, img, ix, iy, ix + dw, iy + dh)
    elseif reaper.ImGui_DrawList_AddText then
      reaper.ImGui_DrawList_AddText(dl, x + 14, y + TIP_IMG_H / 2 - 8,
        C.text_dim, "暂无预览 · 右键卡片可抓取")
    end
    add_rounded_rect(dl, x, y, x + TIP_W, y + TIP_IMG_H, C.border, R.card, 1)
    reaper.ImGui_Dummy(ctx, TIP_W, TIP_IMG_H)
    return
  end
  if img and reaper.ImGui_Image then
    reaper.ImGui_Image(ctx, img, TIP_W, TIP_IMG_H)
  end
end

-- 卡片内完整显示截图（contain）：保持原始比例、居中，宁可有留白也不裁剪/拉伸。
local function draw_card_image(ctx, img, minx, miny, maxx, maxy, rounding)
  if not img or not reaper.ImGui_GetWindowDrawList then return end
  local iw, ih = Store.image_size(img)
  local bw, bh = maxx - minx, maxy - miny
  if iw <= 0 or ih <= 0 or bw <= 0 or bh <= 0 then return end
  -- 不放大超过原始像素尺寸。
  local scale = math.min(1, bw / iw, bh / ih)
  local dw, dh = iw * scale, ih * scale
  local x0 = minx + (bw - dw) / 2
  local y0 = miny + (bh - dh) / 2
  local dl = reaper.ImGui_GetWindowDrawList(ctx)
  local flags = reaper.ImGui_DrawFlags_RoundCornersAll and reaper.ImGui_DrawFlags_RoundCornersAll() or 0
  if reaper.ImGui_DrawList_AddImageRounded then
    reaper.ImGui_DrawList_AddImageRounded(dl, img, x0, y0, x0 + dw, y0 + dh,
      0, 0, 1, 1, 0xFFFFFFFF, rounding or R.card, flags)
  elseif reaper.ImGui_DrawList_AddImage then
    reaper.ImGui_DrawList_AddImage(dl, img, x0, y0, x0 + dw, y0 + dh, 0, 0, 1, 1, 0xFFFFFFFF)
  end
end

local function now_seconds(ctx)
  if reaper.ImGui_GetTime then
    local ok, t = pcall(reaper.ImGui_GetTime, ctx)
    if ok and type(t) == "number" then return t end
  end
  if reaper.time_precise then
    local ok, t = pcall(reaper.time_precise)
    if ok and type(t) == "number" then return t end
  end
  return 0
end

-- 单个标题的横向往返状态；key 变化、鼠标离开或标题不再溢出时回到起点。
local function marquee_offset(key, overflow, hovered, t)
  local s = marquee_states[key]
  if not s then
    s = { offset = 0, dir = 1, pause = 0, last = t }
    marquee_states[key] = s
  end
  local dt = t - s.last
  if not hovered or overflow <= 0 then
    s.offset, s.dir, s.pause = 0, 1, 0
  else
    if dt < 0 or dt > 0.5 then dt = 0.016 end
    if s.pause > 0 then
      s.pause = math.max(0, s.pause - dt)
    else
      s.offset = s.offset + s.dir * 42 * dt
      if s.offset >= overflow then
        s.offset, s.dir = overflow, -1
        s.pause = 0.55
      elseif s.offset <= 0 then
        s.offset, s.dir = 0, 1
        s.pause = 0.55
      end
    end
  end
  s.last = t
  return s.offset
end

local function draw_scrolled_text(ctx, key, text, x, y, avail, th, color, hovered)
  text = sanitize(text)
  local full_w = text_width(ctx, text)
  local dl = reaper.ImGui_GetWindowDrawList and reaper.ImGui_GetWindowDrawList(ctx)
  local can_marquee = dl and reaper.ImGui_DrawList_AddText
  local overflow = math.max(0, full_w - avail)
  if overflow <= 0 or not can_marquee then
    if can_marquee then
      reaper.ImGui_DrawList_AddText(dl, x, y, color, fit_text(ctx, text, avail))
    else
      reaper.ImGui_Text(ctx, fit_text(ctx, text, avail))
    end
    return false
  end
  -- 没有可用的 UTF-8 解码器时退回到普通省略显示，绝不能按字节切开字符。
  if not (utf8 and utf8.len and utf8.offset) then
    reaper.ImGui_DrawList_AddText(dl, x, y, color, fit_text(ctx, text, avail))
    return false
  end
  local offset = marquee_offset(key, overflow, hovered, now_seconds(ctx))
  local clip = push_draw_clip(ctx, dl, x, y, x + avail, y + th)
  if offset <= 0 and not hovered then
    reaper.ImGui_DrawList_AddText(dl, x, y, color, fit_text(ctx, text, avail))
    pop_draw_clip(ctx, dl, clip)
    return false
  end
  -- 完整绘制整串文字并交给 ImGui 裁剪，避免逐字符测量和按字节切片造成的
  -- 乱码/性能问题；裁剪 API 不可用时仍只画省略后的开头。
  if not clip then
    reaper.ImGui_DrawList_AddText(dl, x, y, color, fit_text(ctx, text, avail))
    pop_draw_clip(ctx, dl, clip)
    return false
  end
  reaper.ImGui_DrawList_AddText(dl, x - offset, y, color, text)
  pop_draw_clip(ctx, dl, clip)
  return true
end

-- 过长的详情标题：悬停在标题行上时自动左右往返，离开标题立即回到开头。
local function draw_detail_title(ctx, p, full_name)
  local avail = TIP_W
  local pushed = font(ctx, "title")
  full_name = sanitize(full_name)
  local full_w = text_width(ctx, full_name)
  local th = line_height(ctx)
  local can_marquee = full_w > avail
    and reaper.ImGui_DrawList_AddText and reaper.ImGui_GetCursorScreenPos
    and reaper.ImGui_GetWindowDrawList and reaper.ImGui_GetMousePos
  if not can_marquee then
    reaper.ImGui_Text(ctx, fit_text(ctx, full_name, avail))
    unfont(ctx, pushed)
    return
  end

  local x, y = cursor_screen_pos(ctx)
  local hovered = false
  local mx, my = reaper.ImGui_GetMousePos(ctx)
  if type(mx) == "number" and type(my) == "number" then
    hovered = mx >= x and mx <= x + avail and my >= y and my <= y + th
  end
  local overflow = math.max(0, full_w - avail)
  draw_scrolled_text(ctx, (p.ident or full_name) .. ":detail", full_name,
    x, y, avail, th, C.text, hovered and overflow > 0)
  reaper.ImGui_Dummy(ctx, avail, th)
  unfont(ctx, pushed)
end

-- 卡片标题：完整名称超出列宽时，鼠标移到卡片或标题行上自动左右滚动。
local function draw_card_title(ctx, p, text, local_x, local_y, x, y, avail, th, hovered_card)
  text = sanitize(text)
  local full_w = text_width(ctx, text)
  local can_marquee = reaper.ImGui_GetWindowDrawList and reaper.ImGui_DrawList_AddText
  if full_w <= avail or not can_marquee then
    -- ImGui_Text 使用窗口局部游标；不能把 DrawList 使用的屏幕坐标传给它。
    set_cursor(ctx, local_x, local_y)
    reaper.ImGui_Text(ctx, fit_text(ctx, text, avail))
    return
  end
  local hovered = hovered_card
  if reaper.ImGui_GetMousePos then
    local mx, my = reaper.ImGui_GetMousePos(ctx)
    if type(mx) == "number" and type(my) == "number" then
      hovered = hovered
        or (mx >= x and mx <= x + avail and my >= y and my <= y + th)
    end
  end
  draw_scrolled_text(ctx, (p.ident or text) .. ":card", text,
    x, y, avail, th, C.text, hovered)
  reaper.ImGui_Dummy(ctx, avail, th)
end

local function draw_detail_tooltip(ctx, p)
  local can_begin_window = reaper.ImGui_Begin and reaper.ImGui_End
  local can_tooltip = reaper.ImGui_BeginTooltip and reaper.ImGui_EndTooltip
  if not can_begin_window and not can_tooltip then return end
  local ncol, nvar = 0, 0

  ncol = push_colors(ctx, {
    { reaper.ImGui_Col_WindowBg, C.surface_raised },
    { reaper.ImGui_Col_PopupBg, C.surface_raised },
    { reaper.ImGui_Col_Border, C.border_strong },
    { reaper.ImGui_Col_Text, C.text },
    { reaper.ImGui_Col_TextDisabled, C.text_dim },
  })

  if reaper.ImGui_PushStyleVar then
    local function var(idx, a, b)
      if idx then reaper.ImGui_PushStyleVar(ctx, idx(), a, b); nvar = nvar + 1 end
    end
    var(reaper.ImGui_StyleVar_WindowPadding, S.lg, S.md)
    var(reaper.ImGui_StyleVar_WindowRounding, R.card)
    var(reaper.ImGui_StyleVar_ItemSpacing, S.md, S.sm)
  end

  local opened
  local tip_win_w = TIP_W + S.lg * 2
  local tip_x, tip_y = 0, 0
  if can_begin_window then
    -- 用固定宽度的普通无输入窗口代替 ImGui 自动定位 Tooltip：
    -- 宽度/高度稳定，不会因为自动换行或定位每帧变化而"长条/闪烁"。
    local flags = 0
    for _, name in ipairs({
      "NoTitleBar", "NoResize", "NoMove", "NoSavedSettings", "NoInputs",
      "NoFocusOnAppearing", "NoNav", "AlwaysAutoResize",
    }) do
      local f = reaper["ImGui_WindowFlags_" .. name]
      if type(f) == "function" then
        local ok, v = pcall(f)
        if ok and tonumber(v) then flags = flags | tonumber(v) end
      end
    end
    local r = hover_state.rect or { 0, 0, 0, 0 }
    tip_x, tip_y = r[3] + S.sm, r[2]
    local root_x, root_y, root_w = 0, 0, 0
    if reaper.ImGui_GetWindowPos then
      local x, y = reaper.ImGui_GetWindowPos(ctx)
      root_x, root_y = x or 0, y or 0
    end
    if reaper.ImGui_GetWindowSize then
      local w = select(1, reaper.ImGui_GetWindowSize(ctx))
      root_w = w or 0
    end
    if root_w > 0 and tip_x + tip_win_w > root_x + root_w then
      tip_x = r[1] - tip_win_w - S.sm
    end
    if tip_x < root_x + 4 then tip_x = root_x + 4 end
    if tip_y < root_y + 4 then tip_y = root_y + 4 end
    if reaper.ImGui_SetNextWindowPos then
      reaper.ImGui_SetNextWindowPos(ctx, tip_x, tip_y, 0)
    end
    if reaper.ImGui_SetNextWindowSizeConstraints then
      reaper.ImGui_SetNextWindowSizeConstraints(ctx, tip_win_w, 0, tip_win_w, 10000)
    end
    opened = reaper.ImGui_Begin(ctx, "##fx_detail_tooltip", nil, flags)
  else
    opened = reaper.ImGui_BeginTooltip(ctx)
  end
  if opened then
    local pk = font(ctx, "micro")
    text_colored(ctx, C.text_muted, "PLUGIN DETAIL")
    unfont(ctx, pk)

    local full_name = Catalog.display_name(p)
    draw_detail_title(ctx, p, full_name)

    reaper.ImGui_Spacing(ctx)
    local kind = p.kind or "Other"
    local badge_w = badge_measure(ctx, kind)
    local meta_x, meta_y = cursor_screen_pos(ctx)
    local meta_local_x = select(1, cursor_pos(ctx))
    draw_inline_badge(ctx, kind, Theme.kind_color(kind), badge_w)
    local sub = p.type or ""
    if p.vendor and p.vendor ~= "" then sub = sub .. " · " .. p.vendor end
    local ps = font(ctx, "small")
    local meta_text = fit_text(ctx, sub, math.max(12, TIP_W - badge_w - S.md))
    local meta_h = line_height(ctx)
    local dl = reaper.ImGui_GetWindowDrawList and reaper.ImGui_GetWindowDrawList(ctx)
    if dl and reaper.ImGui_DrawList_AddText then
      reaper.ImGui_DrawList_AddText(dl, meta_x + badge_w + S.md,
        meta_y + (22 - meta_h) / 2, C.text_dim, meta_text)
    else
      reaper.ImGui_SameLine(ctx, meta_local_x + badge_w + S.md, 0)
      text_colored(ctx, C.text_dim, meta_text)
    end
    unfont(ctx, ps)

    local use_cases = table.concat(p.use_cases or {}, " / ")
    if use_cases == "" then use_cases = "—" end
    local pu2 = font(ctx, "small")
    text_colored(ctx, C.text_dim, "使用场景：" .. fit_text(ctx, use_cases,
      math.max(60, TIP_W - 80)))
    unfont(ctx, pu2)
    local source_text = ({
      custom = "手动指定", online = "联网校对公司官网", metadata = "REAPER 元数据",
      rule = "本地规则", fallback = "待识别", auto = "自动",
    })[p.kind_source or "auto"] or tostring(p.kind_source or "自动")
    if p.online_checked and p.online_provider and p.online_provider ~= "" then
      source_text = source_text .. " · " .. p.online_provider
    end
    local pv = font(ctx, "micro")
    text_colored(ctx, C.text_muted, "识别：" .. fit_text(ctx, source_text,
      math.max(60, TIP_W - 50)))
    unfont(ctx, pv)
    if p.quarantined then
      local pq = font(ctx, "micro")
      text_colored(ctx, C.red, "已隔离：" .. fit_text(ctx,
        p.quarantine_reason or "加载时崩溃", math.max(60, TIP_W - 60)))
      unfont(ctx, pq)
    end

    reaper.ImGui_Spacing(ctx)
    reaper.ImGui_Separator(ctx)

    local img = Store.get_image(ctx, p)
    draw_preview(ctx, img)

    reaper.ImGui_Spacing(ctx)
    local ph = font(ctx, "micro")
    text_colored(ctx, C.text_muted,
      p.quarantined and "已隔离，禁止浏览器加载 · 右键解除" or "单击插入 · 右键管理")
    unfont(ctx, ph)
    if can_begin_window then
      if reaper.ImGui_GetWindowPos and reaper.ImGui_GetWindowSize then
        local wx, wy = reaper.ImGui_GetWindowPos(ctx)
        local ww, wh = reaper.ImGui_GetWindowSize(ctx)
        if wx and wy and ww and wh then
          tooltip_state.rect = { wx, wy, wx + ww, wy + wh }
        end
      end
      if not tooltip_state.rect then
        tooltip_state.rect = { tip_x, tip_y, tip_x + tip_win_w, tip_y + 360 }
      end
      reaper.ImGui_End(ctx)
    else
      if reaper.ImGui_GetWindowPos and reaper.ImGui_GetWindowSize then
        local wx, wy = reaper.ImGui_GetWindowPos(ctx)
        local ww, wh = reaper.ImGui_GetWindowSize(ctx)
        if wx and wy and ww and wh then
          tooltip_state.rect = { wx, wy, wx + ww, wy + wh }
        end
      end
      reaper.ImGui_EndTooltip(ctx)
    end
  else
    tooltip_state.rect = nil
  end

  if nvar > 0 and reaper.ImGui_PopStyleVar then reaper.ImGui_PopStyleVar(ctx, nvar) end
  if ncol > 0 and reaper.ImGui_PopStyleColor then reaper.ImGui_PopStyleColor(ctx, ncol) end
end

local function draw_card(ctx, p, i, card_w, img_h, visible, state, usage_map)
  if not visible then
    reaper.ImGui_Dummy(ctx, card_w, img_h + S.xl + S.md)
    return
  end

  local start_x, start_y = cursor_pos(ctx)
  -- 整张卡片（缩略图 + 标题 + 元信息）都是同一个悬停/点击区域，避免鼠标
  -- 停在文字上时详情提示不出现或点击无反应。
  local p_bold = font(ctx, "bold")
  local name_h = line_height(ctx)
  unfont(ctx, p_bold)
  local p_small = font(ctx, "small")
  local meta_h = line_height(ctx)
  unfont(ctx, p_small)
  local card_h = img_h + S.sm + name_h + S.xxs + meta_h + S.sm

  local img = Store.get_image(ctx, p)
  local clicked = false
  local custom_image = false
  if img then
    if reaper.ImGui_InvisibleButton then
      clicked = reaper.ImGui_InvisibleButton(ctx, "##fx" .. i, card_w, card_h)
      custom_image = true
    else
      clicked = reaper.ImGui_ImageButton(ctx, "##fx" .. i, img, card_w, card_h,
        0, 0, 1, 1, C.surface, 0xFFFFFFFF)
      custom_image = true
    end
  else
    local n = push_colors(ctx, {
      { reaper.ImGui_Col_Button, C.surface },
      { reaper.ImGui_Col_ButtonHovered, C.hover_bg },
      { reaper.ImGui_Col_ButtonActive, C.pressed_bg },
    })
    clicked = reaper.ImGui_Button(ctx, "暂无预览 · 点击插入##fx" .. i, card_w, card_h)
    pop_colors(ctx, n)
  end
  local hovered = reaper.ImGui_IsItemHovered and reaper.ImGui_IsItemHovered(ctx) or false
  local pressed = reaper.ImGui_IsItemActive and reaper.ImGui_IsItemActive(ctx) or false
  if hovered then
    state.hover_plugin = p
    local now = reaper.ImGui_GetTime and reaper.ImGui_GetTime(ctx) or 0
    if hover_state.ident ~= p.ident then
      hover_state.ident = p.ident
      hover_state.plugin = p
      hover_state.since = now
    end
    hover_state.hovered = true
  end

  if reaper.ImGui_GetItemRectMin and reaper.ImGui_GetWindowDrawList then
    local minx, miny = reaper.ImGui_GetItemRectMin(ctx)
    local maxx, maxy = reaper.ImGui_GetItemRectMax(ctx)
    local img_bottom = miny + img_h
    if hovered then
      hover_state.rect = { minx, miny, maxx, img_bottom }
    end
    local dl = reaper.ImGui_GetWindowDrawList(ctx)
    if clicked then
      state.keyboard_focus = false
      local mx, my = nil, nil
      if reaper.ImGui_GetMousePos then mx, my = reaper.ImGui_GetMousePos(ctx) end
      local star_click = mx and my and mx >= maxx - 28 and mx <= maxx
        and my >= miny and my <= miny + 28
      if star_click then
        ENV.set_favorite(p, not p.favorite)
        ENV.invalidate_data(state)
        state.message = (p.favorite and "已收藏：" or "已取消收藏：") .. Catalog.display_name(p)
      elseif state.browse_mode == "manage" then
        ENV.toggle_selected(state, p)
      else
        local ok, msg = ENV.insert_plugin(p, state, shift_down(ctx))
        state.message = msg
      end
    end
    if custom_image then
      if reaper.ImGui_DrawList_AddRectFilled then
        reaper.ImGui_DrawList_AddRectFilled(dl, minx, miny, maxx, img_bottom,
          C.surface, R.card)
      end
      draw_card_image(ctx, img, minx, miny, maxx, img_bottom, R.card)
    end
    if p.quarantined and reaper.ImGui_DrawList_AddRectFilled then
      -- 隔离卡片保留预览，但明显压暗并加红框，避免被误认为可正常加载。
      reaper.ImGui_DrawList_AddRectFilled(dl, minx, miny, maxx, img_bottom,
        Theme.with_alpha(C.surface, 0xB8), R.card)
    end
    if pressed and reaper.ImGui_DrawList_AddRectFilled then
      reaper.ImGui_DrawList_AddRectFilled(dl, minx, miny, maxx, img_bottom,
        Theme.with_alpha(C.pressed_bg, 0x38), R.card)
    end
    local is_selected = state.selected and state.selected[p.ident]
    local is_focus = state.keyboard_focus == true and state.focus_index == i
    Skin.card(ctx, dl, minx, miny, maxx, img_bottom, {
      hovered = hovered, selected = is_selected, focus = is_focus, pressed = pressed,
    })
    local border = p.quarantined and C.red
      or (is_selected and C.gold)
      or (is_focus and C.accent)
      or (pressed and C.pressed_border)
      or (hovered and C.hover_border or C.border)
    add_rounded_rect(dl, minx, miny, maxx, img_bottom, border, R.card,
      (p.quarantined or is_selected or is_focus or pressed or hovered) and 2 or 1)
    draw_kind_badge(ctx, dl, minx, miny, p.kind)

    if p.quarantined and reaper.ImGui_DrawList_AddRectFilled then
      local qw, qshown, qtw, qth = badge_measure(ctx, "已隔离")
      local qx, qy = minx + 8, img_bottom - 30
      reaper.ImGui_DrawList_AddRectFilled(dl, qx, qy, qx + qw, qy + 22,
        C.badge_bg, 6)
      add_rounded_rect(dl, qx, qy, qx + qw, qy + 22, C.red, 6, 1)
      if reaper.ImGui_DrawList_AddText then
        local pushed = font(ctx, "small")
        local qclip = push_draw_clip(ctx, dl, qx, qy, qx + qw, qy + 22)
        reaper.ImGui_DrawList_AddText(dl, qx + (qw - qtw) / 2, qy + (22 - qth) / 2,
          C.red, qshown)
        pop_draw_clip(ctx, dl, qclip)
        unfont(ctx, pushed)
      end
    end

    if is_selected and reaper.ImGui_DrawList_AddCircleFilled then
      reaper.ImGui_DrawList_AddCircleFilled(dl, maxx - 12, miny + 12, 5, C.accent, 12)
    end
    if p.favorite and reaper.ImGui_DrawList_AddCircleFilled then
      reaper.ImGui_DrawList_AddCircleFilled(dl, maxx - 12,
        miny + (is_selected and 26 or 12), 5, C.gold, 12)
    end
    if hovered and reaper.ImGui_DrawList_AddCircle and reaper.ImGui_GetMousePos then
      local mx, my = reaper.ImGui_GetMousePos(ctx)
      if mx and my and mx >= maxx - 28 and my <= miny + 28
        and reaper.ImGui_DrawList_AddCircle then
        reaper.ImGui_DrawList_AddCircle(dl, maxx - 12,
          miny + (is_selected and 26 or 12), 8, C.gold, 12, 1)
      end
    end
    if reaper.ImGui_DrawList_AddLine then
      reaper.ImGui_DrawList_AddLine(dl, minx + S.sm, img_bottom - 1, maxx - S.sm, img_bottom - 1, C.divider, 1)
    end
    if reaper.ImGui_DrawList_AddCircleFilled then
      local badges = {}
      for _, id in ipairs(p.collections or {}) do
        badges[#badges + 1] = Theme.tag_color(id)
      end
      for _, tag in ipairs(p.tags or {}) do
        badges[#badges + 1] = Theme.tag_color(tag)
      end
      for i = 1, math.min(#badges, 5) do
        reaper.ImGui_DrawList_AddCircleFilled(dl, maxx - 10 - (i - 1) * 10,
          img_bottom - 10, 4, badges[i], 10)
      end
    end
  end

  ENV.draw_context_menu(ctx, p, state)

  -- 卡片内文字必须重新指定 X/Y：ImGui 在 InvisibleButton 之后会把下一个
  -- 文字项重置到窗口左边缘，之前因此出现三张卡片文字全部叠在左侧的问题。
  local name = Catalog.display_name(p)
  if p.merge_members and #p.merge_members > 0 then
    name = name .. " +" .. tostring(#p.merge_members)
  end
  local pu = font(ctx, "bold")
  local name_h = line_height(ctx)
  local title_y = start_y + img_h + S.sm
  set_cursor(ctx, start_x, title_y)
  -- DrawList 使用屏幕坐标，而卡片坐标是当前子窗口的局部坐标；
  -- 两者混用会把标题画到错误的列/行（表现为多张卡片标题叠在一起）。
  local title_sx, title_sy = start_x, title_y
  if reaper.ImGui_GetCursorScreenPos then
    title_sx, title_sy = cursor_screen_pos(ctx)
  end
  draw_card_title(ctx, p, name, start_x, title_y, title_sx, title_sy,
    math.max(20, card_w - S.sm * 2), name_h, hovered)
  local ps = font(ctx, "small")
  local meta_h = line_height(ctx)
  unfont(ctx, pu)

  -- 元信息固定在两个列起点：类型列固定宽，厂商列从同一个 X 开始。
  local type_w = math.min(78, card_w * 0.42)
  local sub = p.type or ""
  if p.vendor and p.vendor ~= "" then sub = sub .. " · " .. p.vendor end
  if state.browse_mode == "manage" then
    local rec = usage_map and usage_map[p.ident]
    local bits = { p.type or "?" }
    if p.skipped then bits[#bits + 1] = "跳过" end
    if p.quarantined then bits[#bits + 1] = "已隔离" end
    if rec and (rec.count or 0) > 0 then
      bits[#bits + 1] = "用" .. tostring(rec.count) .. "次"
      if (rec.last or 0) > 0 then
        bits[#bits + 1] = "最近 " .. os.date("%m-%d", rec.last)
      end
    else
      bits[#bits + 1] = "未使用"
    end
    sub = table.concat(bits, " · ")
  elseif p.quarantined then
    sub = sub .. " · 已隔离"
  end

  local meta_y = title_y + name_h + S.xxs
  set_cursor(ctx, start_x, meta_y)
  local meta_clip = push_window_clip(ctx, title_sx, title_sy + name_h + S.xxs,
    title_sx + card_w, title_sy + name_h + S.xxs + meta_h + 2)
  text_colored(ctx, Theme.kind_color(p.kind),
    fit_text(ctx, p.kind or "Other", math.max(20, type_w - S.xs)))
  set_cursor(ctx, start_x + type_w, meta_y)
  text_colored(ctx, C.text_dim,
    fit_text(ctx, sub, math.max(20, card_w - type_w - S.xs)))
  pop_window_clip(ctx, meta_clip)
  unfont(ctx, ps)
  return math.max(0, meta_y + meta_h - start_y + S.sm)
end

-- 卡片网格完全由脚本定位，不依赖 ImGui 表格。
-- 左右留同样的边距，并把滚动条余量算进可用宽度，保证最后一列不会被裁切。
local function draw_grid(ctx, state, list, first, last, table_id)
  if last < first then return end
  local avail_w = content_width(ctx)
  if avail_w <= 0 then return end
  local gap = S.md
  local inset = S.md
  local gl = Layout.grid(avail_w, { gap = gap, inset = inset, max_cols = math.max(3, math.min(4, tonumber(state.cols) or 4)) })
  local grid_w, cols, card_w, img_h = gl.grid_w, gl.cols, gl.card_w, gl.img_h
  local base_x, base_y = cursor_pos(ctx)
  local usage_map = state.browse_mode == "manage" and Usage.load() or nil
  local origin_x = base_x + inset
  local rows = math.ceil((last - first + 1) / cols)

  local key = string.format("%.1f:%.1f", card_w, img_h)
  local row_h = (state.grid_row_key == key) and state.grid_row_h or nil
  if not row_h then
    local name_h, meta_h = 18, 16
    if reaper.ImGui_GetTextLineHeight then
      local p1 = font(ctx, "bold"); name_h = line_height(ctx); unfont(ctx, p1)
      local p2 = font(ctx, "small"); meta_h = line_height(ctx); unfont(ctx, p2)
    end
    row_h = img_h + name_h + meta_h + S.xl + S.md
  end
  local measured_h = nil
  local measured_once = false
  local row_gap = S.md
  local stride = row_h + row_gap

  -- 只遍历当前视口附近的行。非可见行完全不创建 ImGui 项，
  -- 只根据总行数结算内容高度，滚动条和布局尺寸保持不变。
  local first_visible, last_visible = 0, rows - 1
  local view_top, view_bottom
  if reaper.ImGui_GetWindowPos and reaper.ImGui_GetWindowSize
      and reaper.ImGui_GetCursorScreenPos then
    local wx, wy = reaper.ImGui_GetWindowPos(ctx)
    local ww, wh = reaper.ImGui_GetWindowSize(ctx)
    local _, sy = reaper.ImGui_GetCursorScreenPos(ctx)
    if type(wx) == "number" and type(wy) == "number"
        and type(ww) == "number" and type(wh) == "number" and type(sy) == "number" then
      view_top, view_bottom = wy, wy + wh
      local stride0 = math.max(1, stride)
      first_visible = math.max(0, math.floor((view_top - sy) / stride0) - 1)
      last_visible = math.min(rows - 1, math.ceil((view_bottom - sy) / stride0) + 1)
    end
  end

  local focus_row = nil
  if state.focus_index and state.focus_index >= first and state.focus_index <= last then
    focus_row = math.floor((state.focus_index - first) / cols)
    if state.scroll_to_focus then
      set_cursor(ctx, origin_x, base_y + focus_row * stride)
      if reaper.ImGui_Dummy then reaper.ImGui_Dummy(ctx, 1, row_h) end
      if reaper.ImGui_SetScrollHereY then pcall(reaper.ImGui_SetScrollHereY, ctx, 0.5) end
      state.scroll_to_focus = false
    end
  end

  for row = first_visible, last_visible do
    local row_y = base_y + row * (row_h + row_gap)
    -- 视口范围已经过滤；保留 IsRectVisible 只是为了防止分组标题/精确
    -- 行高变化时在边缘多画一行不完整的卡片。
    local visible = true
    if reaper.ImGui_IsRectVisible then
      set_cursor(ctx, origin_x, row_y)
      visible = reaper.ImGui_IsRectVisible(ctx, grid_w, row_h)
    end
    if visible then
      for c = 0, cols - 1 do
        local idx = first + row * cols + c
        if idx > last then break end
        set_cursor(ctx, origin_x + c * (card_w + gap), row_y)
        local h = draw_card(ctx, list[idx], idx, card_w, img_h, true, state, usage_map)
        if idx == (state.focus_index or 0) and state.scroll_to_focus and not focus_row then
          if reaper.ImGui_SetScrollHereY then
            pcall(reaper.ImGui_SetScrollHereY, ctx, 0.5)
          end
          state.scroll_to_focus = false
        end
        if h and h > 0 and not measured_h then measured_h = h end
      end
      if measured_h and not measured_once then
        measured_once = true
        row_h = measured_h
        stride = row_h + row_gap
      end
    end
  end
  local bottom = base_y + rows * row_h + (rows - 1) * row_gap
  if measured_h then
    state.grid_row_h = measured_h
    state.grid_row_key = key
  elseif state.grid_row_key ~= key then
    state.grid_row_h = row_h
    state.grid_row_key = key
  end
  set_cursor(ctx, base_x, math.max(bottom, base_y + row_h))
  if reaper.ImGui_Dummy then reaper.ImGui_Dummy(ctx, 1, 1) end
end

local function draw_group_header(ctx, group, count)
  if reaper.ImGui_GetCursorScreenPos and reaper.ImGui_GetWindowDrawList then
    local x, y = reaper.ImGui_GetCursorScreenPos(ctx)
    local dl = reaper.ImGui_GetWindowDrawList(ctx)
    if reaper.ImGui_DrawList_AddRectFilled then
      reaper.ImGui_DrawList_AddRectFilled(dl, x, y + 2, x + 4, y + 22, C.accent, 2)
    end
  end
  if reaper.ImGui_SetCursorPosX and reaper.ImGui_GetCursorPosX then
    reaper.ImGui_SetCursorPosX(ctx, (reaper.ImGui_GetCursorPosX(ctx) or 0) + S.sm)
  end
  local pu = font(ctx, "title")
  text_colored(ctx, C.text, group)
  unfont(ctx, pu)
  reaper.ImGui_SameLine(ctx, 0, S.sm)
  local ps = font(ctx, "small")
  text_colored(ctx, C.text_muted, count .. " 项")
  unfont(ctx, ps)
  reaper.ImGui_Spacing(ctx)
  reaper.ImGui_Separator(ctx)
end

function M.draw_area(ctx, state)
  if last_marquee_version ~= state.data_version then
    marquee_states = {}
    last_marquee_version = state.data_version
  end
  if state.group_by and state.group_by ~= "none" then
    local cache_key = tostring(state.group_by) .. ":" .. tostring(state.data_version or 0)
    local cached = group_cache[state]
    local groups
    if cached and cached.key == cache_key then
      groups = cached.groups
    else
      groups = {}
      local i = 1
      while i <= #state.visible do
        local group = Catalog.group_key(state.visible[i], state.group_by) or "Other"
        local j = i + 1
        while j <= #state.visible
          and (Catalog.group_key(state.visible[j], state.group_by) or "Other") == group do
          j = j + 1
        end
        groups[#groups + 1] = { name = group, first = i, last = j - 1 }
        i = j
      end
      group_cache[state] = { key = cache_key, groups = groups }
    end
    for _, g in ipairs(groups) do
      draw_group_header(ctx, g.name, g.last - g.first + 1)
      draw_grid(ctx, state, state.visible, g.first, g.last, "fxgrid_g" .. g.first)
      reaper.ImGui_Spacing(ctx)
    end
  else
    draw_grid(ctx, state, state.visible, 1, #state.visible, "fxgrid")
  end
end

M.draw_detail_tooltip = draw_detail_tooltip

return M
