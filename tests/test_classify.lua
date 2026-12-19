local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local RESOURCE = H.resource_root("test_classify")
local fixtures = dofile(__DIR .. "fixtures/plugins.lua")

local function find(part, list)
  for _, p in ipairs(list) do
    if p.name:lower():find(part:lower(), 1, true) then return p end
  end
end

reaper = {
  GetResourcePath = function() return RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  APIExists = function(name) return name == "EnumInstalledFX" end,
  EnumInstalledFX = function(i)
    local p = fixtures[i + 1]
    if not p then return false end
    return true, p[1], p[2]
  end,
}

local Catalog = require("fxthumb_catalog")
local list = Catalog.scan()
assert(#list == #fixtures, "expected " .. #fixtures .. " fixture plugins, got " .. #list)

local expectations = {
  { "Acme Opticom XLA-3", "Compressor" },
  { "ADA Flanger", "Modulation" },
  { "AMEK EQ 200", "EQ" },
  { "bx_console AMEK 200", "Channel Strip" },
  { "bx_limiter True Peak", "Dynamics" },
  { "bx_saturator V2", "Saturator" },
  { "FabFilter Pro-Q 4", "EQ" },
  { "FabFilter Pro-C 3", "Compressor" },
  { "FabFilter Saturn 2", "Distortion" },
  { "AUGraphicEQ", "EQ" },
  { "AUReverb2", "Reverb" },
  { "ReaSynth", "Instrument" },
  { "Q10 Mono", "EQ" },
  { "Abbey Road RS124 Mono", "Compressor" },
  { "Purple Audio MC 77", "Compressor" },
  { "ADPTR MetricAB", "Analyzer" },
  { "Ampeg SVT-VR Classic", "Amp/Cab" },
  { "ReaEQ", "EQ" },
}
for _, e in ipairs(expectations) do
  local p = find(e[1], list)
  assert(p, "fixture plugin not found: " .. e[1])
  assert(p.kind == e[2], e[1] .. ": expected " .. e[2] .. " got " .. tostring(p.kind))
end

local function count_filter(kind, vendor)
  local n = 0
  for _, p in ipairs(list) do
    if Catalog.kind_matches(p, kind) and (vendor == nil or p.vendor == vendor) then n = n + 1 end
  end
  return n
end
assert(count_filter("EQ") >= 4, "EQ filter count too small")
assert(count_filter("EQ", "Waves") == 1, "EQ+Waves filter count should be 1")
print("CLASSIFY FIXTURE OK: " .. #list .. " plugins")
