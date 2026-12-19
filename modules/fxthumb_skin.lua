-- Skin-specific surfaces and lightweight motion. All calls are no-ops for the
-- default skin and degrade gracefully when an ImGui DrawList API is missing.
local M = {}

local Theme = require("fxthumb_theme")
local C = Theme.C
local R = Theme.R
local D = Theme.deco

local function set_c() C, R, D = Theme.C, Theme.R, Theme.deco end

function M.time(ctx)
  if reaper.ImGui_GetTime then
    local ok, v = pcall(reaper.ImGui_GetTime, ctx)
    if ok and type(v) == "number" then return v end
  end
  if reaper.time_precise then
    local ok, v = pcall(reaper.time_precise)
    if ok and type(v) == "number" then return v end
  end
  return 0
end

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function fill(dl, x0, y0, x1, y1, color, rounding)
  if reaper.ImGui_DrawList_AddRectFilled then
    reaper.ImGui_DrawList_AddRectFilled(dl, x0, y0, x1, y1, color, rounding or 0)
    return true
  end
  return false
end

local function line(dl, x0, y0, x1, y1, color, thickness)
  if reaper.ImGui_DrawList_AddLine then
    reaper.ImGui_DrawList_AddLine(dl, x0, y0, x1, y1, color, thickness or 1)
    return true
  end
  return false
end

local function gradient(dl, x0, y0, x1, y1, c1, c2, c3, c4)
  if reaper.ImGui_DrawList_AddRectFilledMultiColor then
    local ok = pcall(reaper.ImGui_DrawList_AddRectFilledMultiColor,
      dl, x0, y0, x1, y1, c1, c2, c3, c4)
    if ok then return true end
  end
  return fill(dl, x0, y0, x1, y1, c2 or c1, 0)
end

local function circle(dl, x, y, r, color)
  if reaper.ImGui_DrawList_AddCircleFilled then
    pcall(reaper.ImGui_DrawList_AddCircleFilled, dl, x, y, r, color, 20)
    return true
  end
  return false
end

local function window_rect(ctx)
  if not (reaper.ImGui_GetWindowPos and reaper.ImGui_GetWindowSize
      and reaper.ImGui_GetWindowDrawList) then
    return nil
  end
  local ok, x, y = pcall(reaper.ImGui_GetWindowPos, ctx)
  if not ok or not x then return nil end
  local ok2, w, h = pcall(reaper.ImGui_GetWindowSize, ctx)
  if not ok2 or not w then return nil end
  local ok3, dl = pcall(reaper.ImGui_GetWindowDrawList, ctx)
  if not ok3 or not dl then return nil end
  return dl, x, y, x + w, y + h
end

-- Low-frequency, low-contrast light pools. Only used by the glass skins and
-- deliberately slow (roughly 25s period, 2-4% drift) so the interface feels
-- alive without pulling attention away from the thumbnails.
local function glow(dl, x, y, radius, color, strength)
  for i = 1, 4 do
    local f = 1 - (i - 1) * 0.2
    local a = math.floor((strength or 0x24) * (1 - (i - 1) * 0.2))
    circle(dl, x, y, radius * f, Theme.with_alpha(color, a))
  end
end

-- Main window ambient layer. Called before the sidebar/main children so the
-- translucent glass child backgrounds reveal it.
function M.background(ctx)
  set_c()
  local mode = Theme.mode
  if mode == "default" then return end
  local dl, x0, y0, x1, y1 = window_rect(ctx)
  if not dl then return end
  local t = M.time(ctx)
  if mode == "glass" then
    fill(dl, x0, y0, x1, y1, C.window_bg, 0)
    local w, h = x1 - x0, y1 - y0
    local cx, cy = x0 + w * 0.5, y0 + h * 0.5
    local base = math.max(w, h)
    glow(dl, cx - w * 0.28 + math.sin(t * 0.24) * w * 0.035,
      cy - h * 0.32 + math.cos(t * 0.20) * h * 0.025,
      base * 0.36, D.ambient1, 0x24)
    glow(dl, cx + w * 0.30 + math.cos(t * 0.21 + 1.1) * w * 0.035,
      cy - h * 0.06 + math.sin(t * 0.18 + 0.7) * h * 0.025,
      base * 0.28, D.ambient2, 0x1C)
    glow(dl, cx + w * 0.04 + math.sin(t * 0.23 + 2.0) * w * 0.025,
      cy + h * 0.36 + math.cos(t * 0.19 + 0.4) * h * 0.02,
      base * 0.24, D.ambient3, 0x16)
  elseif mode == "hardware" then
    gradient(dl, x0, y0, x1, y1, D.metal_hi, C.window_bg, C.window_bg, D.metal_lo)
    -- Brushed faceplate lines, kept sparse for performance.
    for x = x0 + 12, x1, 28 do
      line(dl, x, y0, x, y1, Theme.with_alpha(D.metal_hi, 0x12), 1)
    end
    for y = y0 + 30, y1, 64 do
      line(dl, x0, y, x1, y, Theme.with_alpha(D.metal_lo, 0x18), 1)
    end
    local pulse = 0.55 + 0.45 * math.sin(t * 1.4)
    circle(dl, x1 - 26, y0 + 26, 4, Theme.with_alpha(D.lamp, 0xE0))
    circle(dl, x1 - 26, y0 + 26, 9 + pulse * 3, Theme.with_alpha(D.lamp_glow, 0x38))
  elseif mode == "protools" then
    -- Classic rack: static dark sheet with a shallow top bevel only.
    fill(dl, x0, y0, x1, y1, C.window_bg, 0)
    gradient(dl, x0, y0, x1, y0 + 44, Theme.with_alpha(D.metal_hi, 0x38),
      C.window_bg, C.window_bg, Theme.with_alpha(D.metal_lo, 0x30))
  end
end

-- Header strip decoration. x0..y1 are screen coordinates.
function M.header(ctx, x0, y0, x1, y1)
  set_c()
  local mode = Theme.mode
  if mode == "default" then return end
  local dl = reaper.ImGui_GetWindowDrawList and reaper.ImGui_GetWindowDrawList(ctx)
  if not dl then return end
  if mode == "glass" then
    fill(dl, x0, y0, x1, y1, Theme.with_alpha(D.glass_hi, 0x16), R.panel)
    line(dl, x0 + R.panel, y0 + 1, x1 - R.panel, y0 + 1, Theme.with_alpha(D.rim, 0x80), 1)
    line(dl, x0 + R.panel, y1 - 1, x1 - R.panel, y1 - 1, Theme.with_alpha(C.divider, 0x80), 1)
  elseif mode == "hardware" then
    gradient(dl, x0, y0, x1, y1, D.metal_hi, D.metal_mid, C.header_bg, D.metal_lo)
    line(dl, x0, y0 + 1, x1, y0 + 1, Theme.with_alpha(D.metal_hi, 0xB0), 1)
    line(dl, x0, y1 - 1, x1, y1 - 1, Theme.with_alpha(D.metal_lo, 0xC0), 2)
    for x = x0 + 18, x1 - 18, 30 do
      line(dl, x, y0 + 3, x, y1 - 3, Theme.with_alpha(D.metal_lo, 0x16), 1)
    end
  elseif mode == "protools" then
    gradient(dl, x0, y0, x1, y1, D.metal_hi, D.metal_mid, C.header_bg, D.metal_lo)
    line(dl, x0, y0 + 1, x1, y0 + 1, Theme.with_alpha(D.metal_hi, 0xC0), 1)
    line(dl, x0, y0 + 3, x1, y0 + 3, Theme.with_alpha(D.metal_lo, 0x30), 1)
    line(dl, x0, y1 - 1, x1, y1 - 1, Theme.with_alpha(D.metal_lo, 0xE0), 2)
  end
end

local card_anim = {}
local last_t = nil

-- Card surface decoration. Called after the thumbnail/base fill and before the
-- card border so the existing focus/selection border remains on top.
function M.card(ctx, dl, x0, y0, x1, y1, opts)
  set_c()
  opts = opts or {}
  local mode = Theme.mode
  if mode == "default" or not dl then return end
  local rounding = R.card
  if mode == "glass" then
    local now = M.time(ctx)
    local dt = 0.016
    if last_t then dt = clamp(now - last_t, 0, 0.05) end
    last_t = now
    local key = opts.key or (tostring(math.floor(x0)) .. ":" .. tostring(math.floor(y0)))
    local st = card_anim[key]
    if not st then
      st = { hover = opts.hovered and 1 or 0 }
      card_anim[key] = st
    end
    local target = opts.hovered and 1 or 0
    st.hover = st.hover + (target - st.hover) * clamp(dt * 10, 0, 1)
    local hov = clamp(st.hover, 0, 1)
    -- Static top-edge rim and a restrained local highlight that follows the
    -- pointer horizontally but never covers the thumbnail body.
    line(dl, x0 + rounding, y0 + 1, x1 - rounding, y0 + 1,
      Theme.with_alpha(D.rim, 0x70 + math.floor(hov * 0x40)), 1)
    line(dl, x0 + rounding, y1 - 1, x1 - rounding, y1 - 1,
      Theme.with_alpha(C.divider, 0x70), 1)
    if opts.selected or opts.focus then
      line(dl, x0 + rounding, y0 + 1, x1 - rounding, y0 + 1,
        Theme.with_alpha(C.accent, 0xD0), 2)
    end
    if hov > 0.02 then
      local mx = x0 + (x1 - x0) * 0.5
      if reaper.ImGui_GetMousePos then
        local ok, px, py = pcall(reaper.ImGui_GetMousePos, ctx)
        if ok and type(px) == "number" and py >= y0 and py <= y1 then
          mx = px
        end
      end
      local half = math.min((x1 - x0) * 0.32, 64) * hov
      local cx = clamp(mx, x0 + rounding + half, x1 - rounding - half)
      line(dl, cx - half, y0 + 1, cx + half, y0 + 1,
        Theme.with_alpha(D.glass_hi, math.floor(0x90 * hov)), 2)
    end
    if #card_anim > 512 then
      card_anim = {}
    end
  elseif mode == "hardware" then
    local t = M.time(ctx)
    -- Inset frame, bevel highlights and rivets.
    line(dl, x0 + 4, y0 + 2, x1 - 4, y0 + 2, Theme.with_alpha(D.metal_hi, 0xA0), 1)
    line(dl, x0 + 4, y1 - 2, x1 - 4, y1 - 2, Theme.with_alpha(D.metal_lo, 0xC0), 2)
    line(dl, x0 + 2, y0 + 5, x0 + 2, y1 - 5, Theme.with_alpha(D.metal_hi, 0x70), 1)
    line(dl, x1 - 2, y0 + 5, x1 - 2, y1 - 5, Theme.with_alpha(D.metal_lo, 0x80), 1)
    local r = 2.2
    for _, p in ipairs({ { x0 + 6, y0 + 6 }, { x1 - 6, y0 + 6 }, { x0 + 6, y1 - 6 }, { x1 - 6, y1 - 6 } }) do
      circle(dl, p[1], p[2], r, D.rivet)
      circle(dl, p[1] - 0.6, p[2] - 0.6, r * 0.45, D.rivet_hi)
    end
    if opts.hovered then
      local pulse = 0.6 + 0.4 * math.sin(t * 2.2)
      circle(dl, x1 - 14, y0 + 14, 5, Theme.with_alpha(D.lamp, 0xE0))
      circle(dl, x1 - 14, y0 + 14, 8 + pulse * 3, Theme.with_alpha(D.lamp_glow, 0x40))
    end
  elseif mode == "protools" then
    -- Early Pro Tools-style rack module: square corners, top highlight,
    -- bottom shadow, subtle inset frame. No motion, no large overlays.
    line(dl, x0 + 2, y0 + 2, x1 - 2, y0 + 2, Theme.with_alpha(D.metal_hi, 0xB0), 1)
    line(dl, x0 + 2, y1 - 2, x1 - 2, y1 - 2, Theme.with_alpha(D.metal_lo, 0xC0), 2)
    line(dl, x0 + 2, y0 + 4, x0 + 2, y1 - 4, Theme.with_alpha(D.metal_hi, 0x70), 1)
    line(dl, x1 - 2, y0 + 4, x1 - 2, y1 - 4, Theme.with_alpha(D.metal_lo, 0x90), 1)
    if opts.hovered or opts.selected or opts.focus then
      line(dl, x0 + 2, y0 + 1, x1 - 2, y0 + 1,
        opts.selected and Theme.with_alpha(C.gold, 0xD0)
        or Theme.with_alpha(C.accent, 0xD0), 1)
    end
  end
end

-- Popup top/edge decoration; call right after BeginPopup.
function M.popup(ctx)
  set_c()
  local mode = Theme.mode
  if mode == "default" then return end
  local dl, x0, y0, x1, y1 = window_rect(ctx)
  if not dl then return end
  if mode == "glass" then
    line(dl, x0 + R.panel, y0 + 1, x1 - R.panel, y0 + 1, Theme.with_alpha(D.rim, 0x90), 1)
    line(dl, x0 + R.panel, y1 - 1, x1 - R.panel, y1 - 1, Theme.with_alpha(C.divider, 0x80), 1)
  elseif mode == "hardware" then
    line(dl, x0 + 6, y0 + 2, x1 - 6, y0 + 2, Theme.with_alpha(D.metal_hi, 0xA0), 1)
    line(dl, x0 + 4, y1 - 3, x1 - 4, y1 - 3, Theme.with_alpha(D.metal_lo, 0xB0), 2)
    for _, p in ipairs({ { x0 + 8, y0 + 8 }, { x1 - 8, y0 + 8 } }) do
      circle(dl, p[1], p[2], 2, D.rivet)
    end
  elseif mode == "protools" then
    line(dl, x0 + 2, y0 + 2, x1 - 2, y0 + 2, Theme.with_alpha(D.metal_hi, 0xB0), 1)
    line(dl, x0 + 2, y1 - 2, x1 - 2, y1 - 2, Theme.with_alpha(D.metal_lo, 0xC0), 2)
  end
end

return M
