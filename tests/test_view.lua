local H = dofile("tests/helpers.lua")
H.setup_path()
local tmp = H.resource_root("view")
reaper = {
  GetResourcePath = function() return tmp end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function(p) os.execute("mkdir -p '" .. p .. "'") end,
}
local Config = require("fxthumb_config")
local Usage = require("fxthumb_usage")
local View = require("fxthumb_view")
Config.ensure_dirs()

local plugins = {
  { name = "VST3: AMEK EQ 200 (Plugin Alliance)", ident = "Plugin Alliance: AMEK EQ 200", base = "AMEK EQ 200", type = "VST3", vendor = "Plugin Alliance", kind = "EQ", kinds = { "EQ" }, use_cases = { "Mixing" }, alias = "温暖均衡", favorite = true, skipped = false },
  { name = "VST3: Ampeg B15N (Plugin Alliance)", ident = "Plugin Alliance: Ampeg B15N", base = "Ampeg B15N", type = "VST3", vendor = "Plugin Alliance", kind = "Saturator", kinds = { "Saturator", "Distortion" }, use_cases = { "Guitar & Bass" }, alias = "", favorite = false, skipped = true },
  { name = "VST3: 频谱修复 (Acme)", ident = "Acme: 频谱修复", base = "频谱修复", type = "VST3", vendor = "Acme 中文", kind = "Restoration", kinds = { "Restoration" }, use_cases = { "Restoration" }, alias = "", favorite = false, skipped = false },
}

local function names(list)
  local out = {}
  for _, p in ipairs(list) do out[#out + 1] = p.base end
  return table.concat(out, ",")
end

assert(Config.search_norm("AMEK_EQ 200") == "amek eq 200", "search_norm punctuation/spacing")
assert(Config.search_norm("  Acme  中文  ") == "acme 中文", "search_norm keeps UTF-8")
local list = View.filter(plugins, { search = "amek 温暖", quick_filter = "all" })
assert(#list == 1 and list[1].base == "AMEK EQ 200", "multi-keyword AND + alias: " .. names(list))
list = View.filter(plugins, { search = "plugin alliance saturator", quick_filter = "all" })
assert(#list == 1 and list[1].base == "Ampeg B15N", "three-keyword AND: " .. names(list))
list = View.filter(plugins, { search = "中文", quick_filter = "all" })
assert(#list == 1 and list[1].base == "频谱修复", "UTF-8 vendor search: " .. names(list))
list = View.filter(plugins, { search = "amek missing", quick_filter = "all" })
assert(#list == 0, "missing keyword excludes all")

list = View.filter(plugins, { quick_filter = "favorites" })
assert(#list == 1 and list[1].favorite, "favorites quick filter")
list = View.filter(plugins, { skip_filter = "hide", quick_filter = "all" })
assert(#list == 2 and not list[1].skipped and not list[2].skipped, "hide skipped")
list = View.filter(plugins, { skip_filter = "only", quick_filter = "all" })
assert(#list == 1 and list[1].skipped, "only skipped")
list = View.filter(plugins, { type_filter = "VST3", kind_filter = "Saturator", quick_filter = "all" })
assert(#list == 1 and list[1].kind == "Saturator", "kind filter")

Usage.record(plugins[1].ident, 100)
Usage.record(plugins[1].ident, 110)
Usage.record(plugins[2].ident, 200)
local map = Usage.load()
assert(map[plugins[1].ident].count == 2 and map[plugins[1].ident].last == 110, "usage record count/last")
assert(map[plugins[2].ident].count == 1 and map[plugins[2].ident].last == 200, "usage record second")
local recent = View.filter(plugins, { quick_filter = "recent" })
assert(#recent == 2 and recent[1].base == "Ampeg B15N" and recent[2].base == "AMEK EQ 200", "recent order")
local freq = View.filter(plugins, { quick_filter = "frequent" })
assert(#freq == 2 and freq[1].base == "AMEK EQ 200" and freq[2].base == "Ampeg B15N", "frequent order")
local rcount, fcount = Usage.counts(plugins)
assert(rcount == 2 and fcount == 2, "usage counts")
local sorted = View.filter(plugins, { quick_filter = "all", sort_by = "vendor" })
assert(sorted[1].vendor == "Acme 中文", "vendor sort")

local f = assert(io.open(Config.usage_file, "a"))
f:write("garbage line\nbroken\tnotnum\tbad\n")
f:close()
local clean = Usage.load()
assert(clean[plugins[1].ident].count == 2 and #Usage.frequent_rank(plugins) == 2, "malformed usage ignored")
Usage.clear()
assert(#Usage.recent_rank(plugins) == 0, "usage clear")
print("VIEW + USAGE OK: " .. names(View.filter(plugins, { search = "plugin", quick_filter = "all" })))
