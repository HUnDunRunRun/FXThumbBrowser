local H = dofile("tests/helpers.lua")
H.setup_path()
local tmp = H.resource_root("phase3")
local ext = H.temp_dir("phase3_ext")
local ext_files = {
  "AMEK EQ 200.png",
  "Dup Plugin.png",
  "dup plugin.jpg",
  "readme.txt",
}
reaper = {
  GetResourcePath = function() return tmp end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function(p) os.execute("mkdir -p '" .. p .. "'") end,
  GetOS = function() return "macOS" end,
  EnumerateFiles = function(dir, idx)
    if dir ~= ext then return nil end
    return ext_files[idx + 1]
  end,
  EnumerateSubdirectories = function() return nil end,
}
local f = assert(io.open(ext .. "/AMEK EQ 200.png", "wb")); f:write("image"); f:close()
local f2 = assert(io.open(ext .. "/Dup Plugin.png", "wb")); f2:write("image"); f2:close()
local f3 = assert(io.open(ext .. "/dup plugin.jpg", "wb")); f3:write("image"); f3:close()

local Config = require("fxthumb_config")
local Store = require("fxthumb_store")
local Import = require("fxthumb_import")
local Platform = require("fxthumb_platform")
local Catalog = require("fxthumb_catalog")
local Overrides = require("fxthumb_catalog_overrides")
Config.ensure_dirs()
assert(Config.write_lines(Config.external_file, { ext }))

local plugins = {
  { name = "VST3: AMEK EQ 200 (Plugin Alliance)", ident = "Plugin Alliance: AMEK EQ 200", base = "AMEK EQ 200", type = "VST3", vendor = "Plugin Alliance", kind = "EQ", kinds = { "EQ" } },
  { name = "AU: AMEK EQ 200 (Plugin Alliance)", ident = "Plugin Alliance: AMEK EQ 200 AU", base = "AMEK EQ 200", type = "AU", vendor = "Plugin Alliance", kind = "EQ", kinds = { "EQ" } },
}
local report, msg = Import.import_all(plugins, { overwrite = false })
assert(report.imported == 2, "import should match both formats: " .. msg)
local f4 = assert(io.open(Store.thumb_path(plugins[1]), "rb"))
f4:close()
local report2 = Import.import_all(plugins, { overwrite = false })
assert(report2.skipped == 2, "existing local thumbs must not be overwritten")
local index = Import.scan_external()
local src, key, state = Import.match_plugin({ base = "Dup Plugin", vendor = "V" }, index)
assert(src == nil and state == "ambiguous", "duplicate external names are ambiguous")

assert(Platform.is_macos() and Platform.supports_capture(), "macOS capture enabled")
reaper.GetOS = function() return "Windows" end
assert(Platform.is_windows() and not Platform.supports_capture(), "Windows capture disabled")
assert(Platform.capture_unavailable_message():find("macOS", 1, true), "platform message")

local old = { ident = "Vendor: AMEK EQ", base = "AMEK EQ", vendor = "Vendor" }
local new = { ident = "Vendor: AMEK EQ AU", base = "AMEK EQ", vendor = "Vendor" }
local map = { ["Vendor: AMEK EQ"] = "Compressor" }
assert(Overrides.custom(map, new) == "Compressor", "shared override lookup")
Overrides.clear_matches(map, new)
assert(next(map) == nil, "shared override clear")

Catalog.store_online_result("vendor|amek", "EQ", "test", { confidence = 0.9, url = "u", provider = "p" })
local cache = Catalog.load_online_kinds()
assert(cache["vendor|amek"] and cache["vendor|amek"].kind == "EQ", "catalog online cache delegates")
print("PHASE 3 OK")
