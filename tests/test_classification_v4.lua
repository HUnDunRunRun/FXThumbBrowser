local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_classification_v4")
reaper = {
  GetResourcePath = function() return MOCK_RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  APIExists = function() return false end,
}
local Catalog = require("fxthumb_catalog")
local Rules = require("fxthumb_rules")
local function expect(name, vendor, kind, use_case)
  local r = Rules.classify_name(name, vendor, "")
  assert(r.kind == kind, string.format("%s: expected %s got %s", name, kind, tostring(r.kind)))
  if use_case then
    local found = false
    for _, u in ipairs(r.use_cases or {}) do if u == use_case then found = true end end
    assert(found, name .. ": missing use case " .. use_case)
  end
end
-- Waves product families and brand/model rules
expect("Waves: Q10 Mono", "Waves", "EQ")
expect("Waves: WLM Plus Stereo", "Waves", "Analyzer")
expect("Waves: Abbey Road RS124 Mono", "Waves", "Compressor")
expect("Waves: Abbey Road J37 Tape", "Waves", "Saturator")
expect("Waves: X-Noise", "Waves", "Restoration")
expect("Waves: Abbey Road Studio 3", "Waves", "Spatial")
expect("Waves: CLA MixDown", "Waves", "Utility")
expect("Waves: DeBreath", "Waves", "Restoration")
expect("Waves: DeEsser", "Waves", "Dynamics")
expect("Waves: InPhase", "Waves", "Spatial")
expect("Waves: RBass", "Waves", "Saturator", "Guitar & Bass")
expect("Waves: Waves Stream Send", "Waves", "Utility")
-- brand/model precision
expect("Purple Audio MC 77", "Plugin Alliance", "Compressor")
expect("ADPTR MetricAB", "Plugin Alliance", "Analyzer")
expect("ADPTR StreamLiner", "Plugin Alliance", "Analyzer")
expect("Lindell ChannelX", "Plugin Alliance", "Channel Strip")
expect("Ampeg SVT-VR Classic", "Plugin Alliance", "Amp/Cab", "Guitar & Bass")
expect("FabFilter Pro-C 3", "FabFilter", "Compressor")
expect("FabFilter Saturn 2", "FabFilter", "Distortion")
expect("FabFilter Volcano", "FabFilter", "Filter")
-- Apple/Cockos plugin naming
expect("Apple: AUMultibandCompressor", "Apple", "Compressor")
expect("Apple: AUBandpass", "Apple", "Filter")
expect("Apple: AUReverb2", "Apple", "Reverb")
expect("Cockos: ReaXcomp", "Cockos", "Compressor")
-- official category + strong title refinement
local m = Catalog.classify_meta({
  title = "Purple Audio MC 77", description = "Limiting amplifier",
  body = "<p>MC77 Limiting Amplifier &amp; compressor</p>",
  vendor = "Plugin Alliance", categories = { "Consoles & Channel Strips" },
})
assert(m.kind == "Compressor", "MC77 meta expected Compressor got " .. tostring(m.kind))
assert(#m.use_cases == 0, "MC77 should not gain Guitar & Bass from the word amplifier")
local m2 = Catalog.classify_meta({
  title = "Metric AB", description = "Reference and analysis plugin",
  body = "Spectrum meter analyzer", vendor = "Plugin Alliance",
  categories = { "Visualizers & Meters" },
})
assert(m2.kind == "Analyzer", "MetricAB meta expected Analyzer got " .. tostring(m2.kind))
-- title beats noisy body/nav text
local m3 = Catalog.classify_meta({
  title = "Metric AB", body = "This channel strip page is part of our console bundle. Spectrum meter.",
  vendor = "Plugin Alliance", categories = { "Consoles & Channel Strips" },
})
assert(m3.kind == "Analyzer", "title evidence should not be overridden by noisy body/nav: " .. tostring(m3.kind))
-- v3 cache must not be accepted as v4
local cache = Catalog.load_online_kinds()
assert(type(cache) == "table")
for _, v in pairs(cache) do
  assert(type(v) == "table" and v.kind ~= nil)
end
print("CLASSIFICATION V4 SMOKE OK")
