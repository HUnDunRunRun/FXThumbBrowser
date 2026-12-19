local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_use_case_names")
reaper = {
  GetResourcePath = function() return MOCK_RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  APIExists = function() return false end,
}
local Rules = require("fxthumb_rules")

local function has_case(result, expected)
  for _, value in ipairs(result.use_cases or {}) do
    if value == expected then return true end
  end
  return false
end

local cases = {
  { "Vocal Rider", "Vocals" },
  { "DeEsser", "Vocals" },
  { "Vox Continental", "Keys / Synth" },
  { "Vox AC30", "Guitar & Bass" },
  { "GTR Overdrive", "Guitar & Bass" },
  { "Precision Bass", "Guitar & Bass" },
  { "Kick Drum", "Drums" },
  { "808 Drum Machine", "Drums" },
  { "SYNTH Keys", "Keys / Synth" },
  { "Hammond Organ", "Keys / Synth" },
  { "Rhodes Piano", "Keys / Synth" },
  { "Rhodes Piano", "Piano" },
  { "Violin Strings", "Strings" },
  { "Trumpet Section", "Brass" },
}
for _, item in ipairs(cases) do
  local result = Rules.classify_name(item[1], "", "")
  assert(has_case(result, item[2]),
    item[1] .. ": expected use case " .. item[2] .. " got " ..
      table.concat(result.use_cases or {}, ","))
end

local function no_case(name, unexpected)
  local result = Rules.classify_name(name, "", "")
  assert(not has_case(result, unexpected),
    name .. ": unexpected use case " .. unexpected .. " in " ..
      table.concat(result.use_cases or {}, ","))
end
no_case("Voxengo CurveEQ", "Vocals")
no_case("Organic Reverb", "Keys / Synth")
print("USE CASE NAME SMOKE OK")
