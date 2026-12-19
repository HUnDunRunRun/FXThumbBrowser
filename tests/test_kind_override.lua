local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_kind_override")
local root = "/tmp/fxthumb_kind_override_test"
os.execute("rm -rf " .. root .. " && mkdir -p " .. root)
reaper = {
  GetResourcePath = function() return MOCK_RESOURCE end,
  RecursiveCreateDirectory = function(path) os.execute("mkdir -p '" .. tostring(path):gsub("'", "'\\''") .. "'") end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  APIExists = function() return false end,
}
local Config = require("fxthumb_config")
Config.data_dir = root
Config.kind_overrides_file = root .. "/kind_overrides.txt"
Config.online_kinds_file = root .. "/online_kinds.txt"
local Catalog = require("fxthumb_catalog")

local p = {
  name = "VST3: Weird Thing (Some Vendor)", ident = "Some Vendor: Weird Thing",
  base = "Weird Thing", type = "VST3", vendor = "Some Vendor",
  auto_kind = "Other", auto_kinds = { "Other" },
  kind = "Other", kinds = { "Other" },
}
assert(Catalog.set_custom_kind(p, "Tape-ish") == false, "invalid kind should be rejected")
assert(Catalog.set_custom_kind(p, "Saturator") == true)
assert(p.kind == "Saturator" and p.kind_custom == "Saturator" and p.kind_source == "custom")
local saved = Config.load_map(Config.kind_overrides_file)
assert(saved[p.ident] == "Saturator", "override not saved")
-- online result should be kept but custom still wins
Catalog.apply_online_result(p, "EQ", "https://example.com")
assert(p.online_checked and p.online_kind == "EQ")
assert(p.kind == "Saturator", "custom must override online")
assert(Catalog.clear_custom_kind(p))
assert(p.kind == "EQ", "clearing custom should fall back to online, got " .. tostring(p.kind))
Catalog.apply_effective_kind(p)
assert(p.kind_source == "online")
print("KIND OVERRIDE SMOKE OK")
