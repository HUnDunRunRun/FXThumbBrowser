local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local RESOURCE = H.resource_root("test_classify_installed")
local fixtures = dofile(__DIR .. "fixtures/plugins.lua")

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
assert(#list == #fixtures, "fixture scan count mismatch: " .. #list)
local waves = 0
for _, p in ipairs(list) do
  if p.vendor == "Waves" then waves = waves + 1 end
end
assert(waves == 3, "expected 3 Waves fixture plugins, got " .. waves)
local eq = Catalog.find_by_name(list, "AU: AUGraphicEQ (Apple)")
assert(eq and eq.kind == "EQ", "AUGraphicEQ should classify as EQ")
print("CLASSIFY INSTALLED FIXTURE OK: " .. #list .. " plugins")
