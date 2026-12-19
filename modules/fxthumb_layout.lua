-- Pure layout math for the browser; kept separate so narrow-width behavior can
-- be tested without an ImGui context.

local M = {}

function M.sidebar_width(avail)
  avail = tonumber(avail) or 0
  if avail < 600 then return 156 end
  if avail < 780 then return 182 end
  return 214
end

function M.header(avail, metrics)
  metrics = metrics or {}
  avail = math.max(0, tonumber(avail) or 0)
  local gap = metrics.gap or 12
  local control_h = metrics.control_h or 30
  local title_h = metrics.title_h or 24
  local micro_h = metrics.micro_h or 12
  local lh_small = metrics.lh_small or 16
  local stats_w = metrics.stats_w or 88
  local stats_box = math.max(88, stats_w)
  local fav_w = metrics.fav_w or 88
  local icons_w = metrics.icons_w or 0
  local icons_gap = icons_w > 0 and gap or 0
  local top_block = title_h + micro_h + 2
  local row_h = metrics.row_h or 50

  local threshold = (metrics.threshold or 460)
    + (icons_w > 0 and icons_w + icons_gap or 0)
  if avail < threshold then
    local top_h = math.max(top_block, lh_small)
    local second_y = top_h + 8
    local narrow_fav = math.max(60, math.min(fav_w, math.floor(avail * 0.32)))
    local search_w = math.max(60, avail - narrow_fav - gap)
    local total_h = math.ceil(second_y + control_h)
    return {
      narrow = true,
      row_h = total_h,
      brand_w = 0,
      brand_x = 0,
      brand_y = 0,
      stats_x = math.max(0, avail - icons_w - icons_gap - stats_w),
      stats_y = (top_h - lh_small) / 2,
      search_x = 0,
      search_y = second_y,
      search_w = search_w,
      fav_x = avail - narrow_fav,
      fav_y = second_y,
      fav_w = narrow_fav,
      icons_x = math.max(0, avail - icons_w),
      icons_y = (top_h - control_h) / 2,
      icons_w = icons_w,
    }
  end

  local brand_w = math.max(148, math.min(210, math.floor(avail * 0.24)))
  local search_x = brand_w + gap
  local fav_x = avail - icons_w - icons_gap - stats_box - gap - fav_w
  local search_w = math.max(90, fav_x - gap - search_x)
  return {
    narrow = false,
    row_h = row_h,
    brand_w = brand_w,
    brand_x = 0,
    brand_y = math.max(0, (row_h - top_block) / 2),
    stats_x = avail - icons_w - icons_gap - stats_w,
    stats_y = (row_h - lh_small) / 2,
    search_x = search_x,
    search_y = (row_h - control_h) / 2,
    search_w = search_w,
    fav_x = fav_x,
    fav_y = (row_h - control_h) / 2,
    fav_w = fav_w,
    icons_x = avail - icons_w,
    icons_y = (row_h - control_h) / 2,
    icons_w = icons_w,
  }
end

function M.grid(avail_w, opts)
  opts = opts or {}
  avail_w = math.max(0, tonumber(avail_w) or 0)
  local gap = opts.gap or 10
  local inset = opts.inset or 10
  local min_card = opts.min_card or 188
  local max_cols = opts.max_cols or 4
  local grid_w = math.max(120, avail_w - inset * 2)
  local cols = math.max(1, math.min(max_cols, math.floor((grid_w + gap) / (min_card + gap))))
  local card_w = math.max(96, (grid_w - gap * (cols - 1)) / cols)
  local img_h = math.max(100, math.min(210, card_w * 0.60))
  return { grid_w = grid_w, cols = cols, card_w = card_w, img_h = img_h }
end

return M
