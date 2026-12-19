local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_regression")
reaper = {
  GetResourcePath = function() return MOCK_RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  APIExists = function() return false end,
}
local Config = require("fxthumb_config")
local dir = "/tmp/fxthumb_regression_data"
os.execute("mkdir -p " .. Config.shell_quote(dir))
Config.data_dir = dir
Config.online_classes_file = dir .. "/online_classes.txt"
Config.online_kinds_file = dir .. "/online_kinds.txt"
os.remove(Config.online_classes_file)
os.remove(Config.online_kinds_file)
local Catalog = require("fxthumb_catalog")
local Online = require("fxthumb_online")

-- Title 证据必须覆盖正文里的 channel strip 文案
local r = Catalog.classify_meta({ title = "Abbey Road RS124 Compressor", description = "channel strip compressor plugin" })
assert(r.kind == "Compressor", "RS124 title precedence expected Compressor got " .. tostring(r.kind))

-- 官方 Shopify 搜索返回的 Metric AB 是 "Metric AB" + 厂商 ADPTR AUDIO，仍要命中而不是误配 Sculpt
local metric = [[
{"resources":{"results":{"products":[
{"title":"Metric AB","handle":"metric-ab","url":"/products/metric-ab?_pos=1&_psq=ADPTR+MetricAB","vendor":"ADPTR AUDIO","body":"","tags":["PA-ThirdParty","Plugin"],"type":""},
{"title":"ADPTR Sculpt","handle":"adptr-sculpt","url":"/products/adptr-sculpt","vendor":"ADPTR AUDIO","body":"dynamic EQ and multiband compression","tags":["EQ"],"type":""}
]}}}]]
local kind, url = Online.parse_response("shopify", metric, "ADPTR MetricAB", "www.plugin-alliance.com")
assert(url and url:find("/products/metric-ab", 1, true), "MetricAB URL mismatch: " .. tostring(url))
assert(not url:find("sculpt", 1, true), "MetricAB matched wrong Sculpt product")

-- 无关产品链接不能被 WordPress 搜索页接受
local wp = [[<html><body><a href="/products/sculpt">ADPTR Sculpt</a><a href="/products/unrelated">Other Tool</a></body></html>]]
local k2, u2 = Online.parse_response("wordpress", wp, "ADPTR MetricAB", "www.plugin-alliance.com")
assert(k2 == nil, "wordpress accepted unrelated link")

-- Waves 搜索命名命中 "Abbey Road RS124" 时标题应判为 Compressor
local waves = [[
<div id=initial-search-results>[{&quot;documentName&quot;:&quot;Abbey Road RS124 Compressor&quot;,&quot;documentPageDescription&quot;:&quot;Classic Abbey Road tube compressor and limiter&quot;,&quot;documentUrlPath&quot;:&quot;/plugins/abbey-road-rs124&quot;}]</div>
]]
local wk, wu = Online.parse_response("waves", waves, "Abbey Road RS124", "www.waves.com")
assert(wk == "Compressor", "Waves RS124 expected Compressor got " .. tostring(wk))
assert(wu == "https://www.waves.com/plugins/abbey-road-rs124", "Waves RS124 URL " .. tostring(wu))

-- 旧 v2 缓存必须失效；低置信度结果不得写入 v3 缓存
local f = assert(io.open(Config.online_classes_file, "w"))
f:write("waves|abbeyroadrs124\tv2\tCompressor\tCompressor\tMastering\t0.90\twaves\turl\t2026\n")
f:close()
assert(next(Catalog.load_online_kinds()) == nil, "v2 cache should be ignored")
assert(Catalog.store_online_result("waves|abbeyroadrs124", "Compressor", "waves", { confidence = 0.3 }) == false, "low confidence online result should be rejected")
assert(Catalog.store_online_result("waves|abbeyroadrs124", "Compressor", "waves", { confidence = 0.9, use_cases = { "Mastering" } }) == true, "v3 online result store failed")
local loaded = Catalog.load_online_kinds()
local e = loaded["waves|abbeyroadrs124"]
assert(e and e.kind == "Compressor" and e.use_cases[1] == "Mastering", "v3 online cache load failed")

print("REGRESSION SMOKE OK")
