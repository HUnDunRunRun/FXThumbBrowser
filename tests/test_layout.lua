local H = dofile("tests/helpers.lua")
H.setup_path()
local Layout = require("fxthumb_layout")

local widths = { 600, 760, 800, 1100, 1440 }
for _, width in ipairs(widths) do
  local sidebar = Layout.sidebar_width(width)
  local main_avail = width - sidebar - 24
  local h = Layout.header(main_avail, {
    gap = 10, control_h = 30, title_h = 24, micro_h = 12,
    lh_small = 16, stats_w = 70,
  })
  assert(h.search_x >= 0 and h.fav_x >= 0, "header x non-negative")
  if h.narrow then
    assert(h.search_x + h.search_w + 10 <= h.fav_x + 0.01,
      "narrow header search/fav overlap at width " .. width)
    assert(h.fav_x + h.fav_w <= main_avail + 0.01, "narrow fav fits at width " .. width)
    assert(h.stats_x + 70 <= main_avail + 0.01, "narrow stats fits at width " .. width)
    assert(h.row_h >= 30, "narrow header keeps control height")
  else
    assert(h.brand_x + h.brand_w + 10 <= h.search_x + 0.01, "brand/search gap at width " .. width)
    assert(h.search_x + h.search_w + 10 <= h.fav_x + 0.01,
      "wide header search/fav overlap at width " .. width)
    assert(h.fav_x + h.fav_w + 10 <= h.stats_x + 0.01,
      "wide header fav/stats overlap at width " .. width)
    assert(h.stats_x + 70 <= main_avail + 0.01, "wide stats fits at width " .. width)
  end

  local g = Layout.grid(main_avail, { gap = 10, inset = 10, max_cols = 5 })
  assert(g.cols >= 1 and g.cols <= 5, "grid cols at width " .. width)
  assert(g.card_w >= 96, "card min width at width " .. width)
  assert(g.card_w * g.cols + 10 * (g.cols - 1) <= g.grid_w + 0.01,
    "grid row fits at width " .. width)
  assert(g.img_h >= 100 and g.img_h <= 210, "img height at width " .. width)
end

for avail = 240, 1600, 20 do
  local h = Layout.header(avail, { gap = 10, control_h = 30, title_h = 24, micro_h = 12, lh_small = 16 })
  assert(h.fav_x + h.fav_w <= avail + 0.01, "fav outside header at " .. avail)
  assert(h.search_x + h.search_w + 10 <= h.fav_x + 0.01,
    "header overlap at avail " .. avail)
end

for avail = 240, 1600, 20 do
  local h = Layout.header(avail, {
    gap = 10, control_h = 30, title_h = 24, micro_h = 12, lh_small = 16,
    stats_w = 70, icons_w = 62,
  })
  assert(h.stats_x >= 0, "stats negative with icons at " .. avail)
  assert(h.stats_x + 70 <= h.icons_x + 0.01, "stats/icon overlap at " .. avail)
  assert(h.icons_x + h.icons_w <= avail + 0.01, "icons outside header at " .. avail)
  if not h.narrow then
    assert(h.fav_x + h.fav_w + 10 <= h.stats_x + 0.01,
      "fav/stats overlap with icons at " .. avail)
    assert(h.search_x + h.search_w + 10 <= h.fav_x + 0.01,
      "search/fav overlap with icons at " .. avail)
  else
    assert(h.search_x + h.search_w + 10 <= h.fav_x + 0.01,
      "narrow search/fav overlap with icons at " .. avail)
  end
end

print("LAYOUT OK: 600/760/800/1100/1440")
