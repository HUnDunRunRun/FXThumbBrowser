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

-- 模拟真实 REAPER fxtags 里同名 Waves 插件带来的 developer 碰撞。
local fxtags = assert(io.open(RESOURCE .. "/reaper-fxtags.ini", "w"))
fxtags:write("[category]\n[developer]\nWaves: DeEsser (m)=Waves\nWaves: VU Meter (m)=Waves\n")
fxtags:close()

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

-- 手动厂商覆盖应能保存、重扫后保持，并能恢复自动识别。
local js = by_name["JS: De-esser"]
assert(Catalog.set_custom_vendor(js, "Custom Vendor"), "set custom vendor")
assert(js.vendor == "Custom Vendor" and js.vendor_custom == "Custom Vendor", "vendor updated in memory")
local scanned = Catalog.scan()
local rescanned
for _, p in ipairs(scanned) do if p.name == "JS: De-esser" then rescanned = p end end
assert(rescanned and rescanned.vendor == "Custom Vendor", "custom vendor persisted across scan")
assert(Catalog.clear_custom_vendor(js), "clear custom vendor")
assert(js.vendor == "JS", "clear restores automatic JS vendor")
scanned = Catalog.scan()
for _, p in ipairs(scanned) do if p.name == "JS: De-esser" then rescanned = p end end
assert(rescanned and rescanned.vendor == "JS" and rescanned.vendor_custom == nil,
  "automatic vendor restored after rescan")

print("VENDOR CLASSIFICATION SMOKE OK")
