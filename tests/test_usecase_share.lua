local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_usecase_share")
local RESOURCE = MOCK_RESOURCE
local plugins = {
  { true, "VST3: GTR Solo Tool Rack (Waves)", "/Library/Audio/Plug-Ins/VST3/GTR Solo Tool Rack.vst3" },
  { true, "AU: GTR Solo Tool Rack (Waves)", "/Library/Audio/Plug-Ins/Components/GTR Solo Tool Rack.component" },
  { true, "VST3: Purple Audio MC 77 (Plugin Alliance)", "/Library/Audio/Plug-Ins/VST3/Purple Audio MC 77.vst3" },
  { true, "VST3: Ampeg SVT-VR Classic (Plugin Alliance)", "/Library/Audio/Plug-Ins/VST3/Ampeg SVT-VR Classic.vst3" },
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
local dir = "/tmp/fxthumb_usecase_share_test"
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
local Catalog = require("fxthumb_catalog")
local function has_uc(p, uc)
  for _, u in ipairs(p.use_cases or {}) do if u == uc then return true end end
  return false
end
local list = Catalog.scan()
local gtr = {}
for _, p in ipairs(list) do
  if tostring(p.base):match("^%s*(.-)%s*$") == "GTR Solo Tool Rack" then
    gtr[#gtr + 1] = p
    assert(has_uc(p, "Guitar & Bass"), p.name .. " use_cases=" .. table.concat(p.use_cases or {}, ","))
  elseif tostring(p.base):find("Purple Audio MC 77", 1, true) then
    assert(not has_uc(p, "Guitar & Bass"), "MC77 must not be Guitar & Bass")
  elseif tostring(p.base):find("Ampeg SVT-VR Classic", 1, true) then
    assert(has_uc(p, "Guitar & Bass"), "Ampeg SVT-VR Classic should be Guitar & Bass")
  end
end
assert(#gtr == 2, "expected 2 GTR formats")
-- manual use case on one format must affect the other
assert(Catalog.set_custom_use_case(gtr[1], "Drums"))
local list2 = Catalog.scan()
local found = 0
for _, p in ipairs(list2) do
  if tostring(p.base):match("^%s*(.-)%s*$") == "GTR Solo Tool Rack" then
    found = found + 1
    assert(has_uc(p, "Drums") and p.use_case_source == "custom", p.name .. " uc=" .. table.concat(p.use_cases or {}, ",") .. " src=" .. tostring(p.use_case_source))
  end
end
assert(found == 2)
print("USECASE + SHARED USE CASE SMOKE OK")
