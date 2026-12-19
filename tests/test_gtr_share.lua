local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_gtr_share")
local Rules = require("fxthumb_rules")
local cases = {
  { "Waves: GTR Solo Tool Rack", "Guitar & Bass" },
  { "Fender Twin Reverb", "Guitar & Bass" },
  { "Tube Screamer", "Guitar & Bass" },
  { "UADx Enigmatic 82 Amp", "Guitar & Bass" },
  { "Ampeg SVT-VR Classic", "Guitar & Bass" },
}
for _, c in ipairs(cases) do
  local r = Rules.classify_name(c[1], "Waves", "")
  local found = false
  for _, u in ipairs(r.use_cases or {}) do if u == c[2] then found = true end end
  assert(found, c[1] .. " use_cases=" .. table.concat(r.use_cases or {}, ","))
end
local r = Rules.classify_name("Purple Audio MC 77", "Plugin Alliance", "")
for _, u in ipairs(r.use_cases or {}) do assert(u ~= "Guitar & Bass", "MC77 must not be guitar/bass") end
assert(r.kind == "Compressor", "MC77 kind=" .. tostring(r.kind))

local RESOURCE = MOCK_RESOURCE
local plugins = {
  { true, "VST3: Black Box Analog Design HG-2 (Plugin Alliance)", "/Library/Audio/Plug-Ins/VST3/Black Box Analog Design HG-2.vst3" },
  { true, "VST: Black Box Analog Design HG-2 (Plugin Alliance)", "/Library/Audio/Plug-Ins/VST/Black Box Analog Design HG-2.vst" },
  { true, "VST3: Black Box Analog Design HG-2MS (Plugin Alliance)", "/Library/Audio/Plug-Ins/VST3/Black Box Analog Design HG-2MS.vst3" },
  { true, "VST: Black Box Analog Design HG-2MS (Plugin Alliance)", "/Library/Audio/Plug-Ins/VST/Black Box Analog Design HG-2MS.vst" },
}
reaper = {
  GetResourcePath = function() return RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  APIExists = function(name) return name == "EnumInstalledFX" end,
  EnumInstalledFX = function(i)
    local p = plugins[i + 1]
    if not p then return false end
    return p[1], p[2], p[3]
  end,
}
local Config = require("fxthumb_config")
local dir = "/tmp/fxthumb_share_test"
os.execute("rm -rf " .. dir .. " && mkdir -p " .. dir)
Config.data_dir = dir
Config.favorites_file = dir .. "/favorites.txt"
Config.aliases_file = dir .. "/aliases.txt"
Config.kind_overrides_file = dir .. "/kind_overrides.txt"
Config.use_case_overrides_file = dir .. "/use_case_overrides.txt"
Config.online_kinds_file = dir .. "/online_kinds.txt"
Config.online_classes_file = dir .. "/online_classes.txt"
Config.skip_file = dir .. "/skip.txt"
Config.overrides_file = dir .. "/overrides.txt"
local f = assert(io.open(Config.kind_overrides_file, "w"))
f:write("/Library/Audio/Plug-Ins/VST3/Black Box Analog Design HG-2.vst3\tSaturator\n")
f:close()
local Catalog = require("fxthumb_catalog")
local list = Catalog.scan()
local hg2 = 0
for _, p in ipairs(list) do
  if tostring(p.base):match("^%s*(.-)%s*$") == "Black Box Analog Design HG-2" then
    hg2 = hg2 + 1
    assert(p.kind == "Saturator", p.name .. " kind=" .. tostring(p.kind) .. " source=" .. tostring(p.kind_source))
  end
end
for _, p in ipairs(list) do print("SCAN", p.name, "base=[" .. tostring(p.base) .. "]", #tostring(p.base), "eq=" .. tostring(p.base == "Black Box Analog Design HG-2")) end
assert(hg2 == 2, "expected 2 HG-2 formats, got " .. hg2)
-- set on one copy: override must be shared by the other format
local one
for _, p in ipairs(list) do if tostring(p.base):match("^%s*(.-)%s*$") == "Black Box Analog Design HG-2" and p.type == "VST3" then one = p end end
assert(Catalog.set_custom_kind(one, "Distortion"))
local list2 = Catalog.scan()
for _, p in ipairs(list2) do
  if tostring(p.base):match("^%s*(.-)%s*$") == "Black Box Analog Design HG-2" then
    assert(p.kind == "Distortion", p.name .. " after set kind=" .. tostring(p.kind))
  end
end
print("GTR + SHARED OVERRIDE SMOKE OK")
