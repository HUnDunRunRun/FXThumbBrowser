local H = dofile("tests/helpers.lua")
H.setup_path()
local mock = H.resource_root("skin_layout")
reaper = {
  GetResourcePath = function() return mock end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function() end,
  APIExists = function() return false end,
}
local Theme = require("fxthumb_theme")
local Layout = require("fxthumb_layout")
local Palettes = require("fxthumb_skin_palettes")

assert(Palettes.protools and Palettes.protools.mode == "protools", "Pro Tools skin exists")
assert(Palettes.bold == nil, "removed bold palette is gone")

local function header_sig(avail)
  local m = Theme.metrics
  local h = Layout.header(avail, {
    gap = m.gap, control_h = m.control_h, title_h = 24, micro_h = 12,
    lh_small = 16, stats_w = 88, icons_w = 64,
  })
  return table.concat({
    h.narrow and 1 or 0, h.row_h, h.brand_x, h.brand_y, h.brand_w,
    h.search_x, h.search_y, h.search_w, h.fav_x, h.fav_y, h.fav_w,
    h.icons_x, h.icons_y, h.stats_x, h.stats_y,
  }, ",")
end

local widths = { 1200, 1400, 1800 }
local baseline = {}
Theme.set_skin("default")
for _, width in ipairs(widths) do
  baseline[width] = header_sig(width - Layout.sidebar_width(width) - 24)
end

local function grid_sig(width)
  local g = Layout.grid(width - Layout.sidebar_width(width) - 24, {
    gap = 14, inset = 12, min_card = 210, max_cols = 4,
  })
  return table.concat({ g.grid_w, g.cols, g.card_w, g.img_h }, ",")
end
local grid_base = {}
for _, width in ipairs(widths) do grid_base[width] = grid_sig(width) end

for _, id in ipairs({ "glass_light", "glass_dark", "hardware", "hardware_dark" }) do
  Theme.set_skin(id)
  for _, key in ipairs({ "control_h", "gap", "pad_x", "pad_y", "row_h", "sidebar_item_h" }) do
    assert(Theme.metrics[key] == Theme.DEFAULT_METRICS[key],
      id .. " must keep layout metric " .. key)
  end
  for _, width in ipairs(widths) do
    assert(header_sig(width - Layout.sidebar_width(width) - 24) == baseline[width],
      id .. " changed header layout at width " .. width)
    assert(grid_sig(width) == grid_base[width],
      id .. " changed grid layout at width " .. width)
  end
end

Theme.set_skin("protools")
assert(Theme.mode == "protools", "Pro Tools mode")
assert(Theme.metrics.control_h == 26 and Theme.metrics.gap == 8,
  "Pro Tools control metrics")
assert(Theme.R.card == 4 and Theme.R.control == 3, "Pro Tools radii")
for _, width in ipairs(widths) do
  local sidebar = Layout.sidebar_width(width)
  local avail = width - sidebar - 24
  local h = Layout.header(avail, {
    gap = Theme.metrics.gap, control_h = Theme.metrics.control_h, title_h = 24,
    micro_h = 12, lh_small = 16, stats_w = 88, icons_w = 64,
  })
  assert(h.search_x >= 0 and h.fav_x >= 0 and h.stats_x >= 0, "PT header non-negative")
  assert(h.row_h >= Theme.metrics.control_h, "PT header height accommodates controls")
  if h.narrow then
    assert(h.search_x + h.search_w + Theme.metrics.gap <= h.fav_x + 0.01,
      "PT narrow header overlap at " .. width)
  else
    assert(h.brand_x + h.brand_w + Theme.metrics.gap <= h.search_x + 0.01,
      "PT brand/search overlap at " .. width)
    assert(h.search_x + h.search_w + Theme.metrics.gap <= h.fav_x + 0.01,
      "PT search/fav overlap at " .. width)
    assert(h.fav_x + h.fav_w + Theme.metrics.gap <= h.stats_x + 0.01,
      "PT fav/stats overlap at " .. width)
  end
  assert(h.fav_x + h.fav_w <= avail + 0.01, "PT fav fits at " .. width)
  assert(h.stats_x + 88 <= avail + 0.01, "PT stats fits at " .. width)
  assert(grid_sig(width) == grid_base[width],
    "PT must not change grid layout at width " .. width)
end

Theme.set_skin("default")
assert(Theme.metrics.control_h == Theme.DEFAULT_METRICS.control_h, "default metrics restore")
print("SKIN LAYOUT OK")
