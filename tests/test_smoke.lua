local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()

local tmp = "/tmp/fxthumb_smoke_root"
os.execute("mkdir -p " .. tmp)

local fixtures = {
  {true, "VST3: Pro-Q 3 (FabFilter)", "/Library/Audio/Plug-Ins/VST3/FabFilter Pro-Q 3.vst3<123"},
  {true, "AU: Serum (Xfer Records)", "/Library/Audio/Plug-Ins/Components/Serum.component"},
  {false},
}

reaper = {
  GetResourcePath = function() return tmp end,
  ShowMessageBox = function() end,
  APIExists = function(name) return name == "EnumInstalledFX" or name == "ImGui_CreateContext" end,
  EnumInstalledFX = function(i) return table.unpack(fixtures[i + 1]) end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function(p) os.execute("mkdir -p '" .. p .. "'") end,
  EnumerateFiles = function() return nil end,
}

local Config = require("fxthumb_config")
local Catalog = require("fxthumb_catalog")
local Store = require("fxthumb_store")
local Capture = require("fxthumb_capture")
local UI = require("fxthumb_ui")

Config.ensure_dirs()
local plugins = Catalog.scan()
assert(#plugins == 2, "expected 2 plugins, got " .. tostring(#plugins))
local proq, serum
for _, p in ipairs(plugins) do
  if p.type == "VST3" then proq = p end
  if p.type == "AU" then serum = p end
end
assert(proq and proq.vendor == "FabFilter", "type/vendor detection failed")
assert(serum ~= nil, "AU detection failed")
assert(Config.clean_name("A!b C") == "abc", "clean_name returned multiple values or wrong result")
assert(Store.thumb_path(plugins[1]):match("%.png$"), "thumb path failed")
assert(Catalog.find_by_name(plugins, "AU: Serum (Xfer Records)").ident:find("Serum"), "find_by_name failed")
assert(Capture.is_batch_running() == false, "batch should be idle")
assert(type(UI.draw) == "function", "ui module failed")
print("SMOKE OK: " .. #plugins .. " plugins; modules loaded")
