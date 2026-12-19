local H = dofile("tests/helpers.lua")
H.setup_path()
local tmp = H.resource_root("view_extra")
local ext = {}
reaper = {
  GetResourcePath = function() return tmp end,
  GetExtState = function(_, k) return ext[k] or "" end,
  SetExtState = function(_, k, v) ext[k] = v end,
  RecursiveCreateDirectory = function(p) os.execute("mkdir -p '" .. p .. "'") end,
  EnumerateFiles = function() return nil end,
  GetOS = function() return "macOS" end,
}
local Config = require("fxthumb_config")
local View = require("fxthumb_view")
local Merges = require("fxthumb_merges")
Config.ensure_dirs()

local plugins = {
  { name = "VST3: Test One (Vendor)", ident = "Vendor: Test One", base = "Test One", type = "VST3", vendor = "Vendor", kind = "Other", kinds = { "Other" }, use_cases = { "Mixing" } },
  { name = "AU: Test One (Vendor)", ident = "Vendor: Test One AU", base = "Test One", type = "AU", vendor = "Vendor", kind = "EQ", kinds = { "EQ" }, use_cases = { "Mixing" } },
  { name = "VST3: Unique (Vendor)", ident = "Vendor: Unique", base = "Unique", type = "VST3", vendor = "Vendor", kind = "Reverb", kinds = { "Reverb" }, use_cases = { "Mixing" } },
}
-- only the AU duplicate has a thumbnail; missing quick should still see the rep.
local d = Config.thumb_path(plugins[2].ident):match("(.*/)")
os.execute("mkdir -p '" .. d .. "'")
local f = assert(io.open(Config.thumb_path(plugins[2].ident), "w")); f:write("x"); f:close()

Merges.apply(plugins)
assert(plugins[2].merge_members and #plugins[2].merge_members == 1, "auto merge formats")
assert(plugins[1].merged_into == plugins[2].ident, "auto merged member hides")
local visible = View.filter(plugins, { quick_filter = "all" })
assert(#visible == 2, "merged list count")
local missing = View.filter(plugins, { quick_filter = "missing" })
assert(#missing == 2 and missing[1].base == "Test One", "missing quick across merge members")
local other = View.filter(plugins, { quick_filter = "other" })
assert(#other == 1 and other[1].base == "Test One", "other quick across merge members")

ext.merge_formats = "0"
Merges.apply(plugins)
assert(#View.filter(plugins, { quick_filter = "all" }) == 3, "auto merge disabled")
print("VIEW EXTRA OK")
