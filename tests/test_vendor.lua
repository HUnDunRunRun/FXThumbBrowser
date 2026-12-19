local H = dofile("tests/helpers.lua")
H.setup_path()
local RESOURCE = H.resource_root("test_vendor")

local list = {
  { true, "JS: Bad Buss Mojo Waveshaper", "JS: Bad Buss Mojo Waveshaper" },
  { true, "JS: De-esser", "JS: De-esser" },
  { true, "VST3: Q10 Mono (Waves)", "Waves: Q10 Mono" },
  { true, "VST3: GTR Solo Tool Rack (Waves)", "Waves: GTR Solo Tool Rack" },
  { true, "VST3: Some Synth (Wavesfactory)", "Wavesfactory: Some Synth" },
  { true, "VST3: Waveshaper 2", "Waveshaper 2" },
  { true, "VST3: Purple Audio MC 77 (Plugin Alliance)", "Plugin Alliance: Purple Audio MC 77" },
}

reaper = {
  GetResourcePath = function() return RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  APIExists = function(name) return name == "EnumInstalledFX" end,
  EnumInstalledFX = function(i)
    local row = list[i + 1]
    if not row then return false end
    return true, row[2], row[3]
  end,
}

local Catalog = require("fxthumb_catalog")
local plugins = Catalog.scan()
local by_name = {}
for _, p in ipairs(plugins) do by_name[p.name] = p end

assert(by_name["JS: Bad Buss Mojo Waveshaper"].vendor == "JS",
  "JS plugin must not be misclassified as Waves: " .. tostring(by_name["JS: Bad Buss Mojo Waveshaper"].vendor))
assert(by_name["JS: De-esser"].vendor == "JS", "all JS plugins belong to JS vendor")
assert(by_name["VST3: Q10 Mono (Waves)"].vendor == "Waves", "real Waves plugin vendor")
assert(by_name["VST3: GTR Solo Tool Rack (Waves)"].vendor == "Waves", "real Waves plugin vendor")
assert(by_name["VST3: Some Synth (Wavesfactory)"].vendor == "Wavesfactory", "Wavesfactory stays distinct")
assert(by_name["VST3: Waveshaper 2"].vendor == "", "'Waveshaper' alone must not match Waves")
assert(by_name["VST3: Purple Audio MC 77 (Plugin Alliance)"].vendor == "Plugin Alliance",
  "Plugin Alliance vendor")

print("VENDOR CLASSIFICATION SMOKE OK")
