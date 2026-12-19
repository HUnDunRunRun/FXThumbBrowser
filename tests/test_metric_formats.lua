local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_metric_formats")
local RESOURCE = MOCK_RESOURCE
local plugins = {
  { true, "AU: ADPTR MetricAB (Plugin Alliance)", "Plugin Alliance: ADPTR MetricAB" },
  { true, "VST3: ADPTR MetricAB (Plugin Alliance)", "VST3: ADPTR MetricAB (Plugin Alliance)" },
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
local dir = "/tmp/fxthumb_metric_formats"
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
Config.kind_overrides_file = dir .. "/kind_overrides.txt"
-- 旧风格只写 AU ident 的手动类型，VST3 也必须共享
local f = assert(io.open(Config.kind_overrides_file, "w"))
f:write("Plugin Alliance: ADPTR MetricAB\tSaturator\n")
f:close()
local Catalog = require("fxthumb_catalog")
local list = Catalog.scan()
assert(#list == 2, "expected 2 entries, got " .. #list)
for _, p in ipairs(list) do
  assert(p.kind == "Saturator", p.name .. " kind=" .. tostring(p.kind))
  assert(p.kind_source == "custom", p.name .. " source=" .. tostring(p.kind_source))
end
print("METRIC FORMATS SMOKE OK")
