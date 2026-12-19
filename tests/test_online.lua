local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_online")

reaper = {
  GetResourcePath = function() return MOCK_RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  APIExists = function() return false end,
}

local Catalog = require("fxthumb_catalog")
local Online = require("fxthumb_online")

local cases = {
  { "AMEK EQ 200", "EQ" },
  { "Ampex ATR-102 Mastering Tape Recorder", "Saturator" },
  { "bx_console AMEK 200", "Channel Strip" },
  { "Tape Delay", "Delay" },
  { "Plate Reverb", "Reverb" },
}
for _, c in ipairs(cases) do
  local got = Catalog.classify_text(c[1])
  print("classify", c[1], "=>", got)
  assert(got == c[2], c[1] .. " expected " .. c[2] .. " got " .. got)
end

local shopify = [[
{"resources":{"results":{"products":[
{"title":"Ampex ATR-102 Mastering Tape Recorder","body":"Classic Ampex tape saturation and reel-to-reel machine","tags":"tape","type":"plugin","url":"/products/ampex-atr-102"},
{"title":"Unrelated Compressor","body":"compression","url":"/products/unrelated"}
]}}}]]
local kind, url = Online.parse_response("shopify", shopify, "Ampex ATR-102", "www.uaudio.com")
print("shopify =>", kind, url)
assert(kind == "Saturator", "shopify kind " .. tostring(kind))
assert(url == "https://www.uaudio.com/products/ampex-atr-102", "shopify url " .. tostring(url))

local waves = [[
<div id=initial-search-results>[{&quot;documentName&quot;:&quot;Kramer Master Tape&quot;,&quot;documentPageDescription&quot;:&quot;Modeled on a rare vintage reel-to-reel machine&quot;,&quot;documentUrlPath&quot;:&quot;/plugins/kramer-master-tape&quot;}]</div>
]]
kind, url = Online.parse_response("waves", waves, "Kramer Master Tape", "www.waves.com")
print("waves =>", kind, url)
assert(kind == "Saturator", "waves kind " .. tostring(kind))
assert(url == "https://www.waves.com/plugins/kramer-master-tape", "waves url " .. tostring(url))

local wp = [[
<html><body><h1>Search results</h1><article><h2><a href="/products/decapitator/">Decapitator</a></h2><p>Hardware-modeled saturation and distortion.</p></article></body></html>
]]
kind, url = Online.parse_response("wordpress", wp, "Decapitator", "www.soundtoys.com")
print("wordpress =>", kind, url)
assert(kind == "Saturator", "wordpress kind " .. tostring(kind))
assert(url == "https://www.soundtoys.com/products/decapitator/", "wordpress url " .. tostring(url))

local bing = [[<html><body><ol id="b_results"><li class="b_algo"><h2><a href="https://example.com/p">Some Plugin</a></h2><p>A tape saturation plugin.</p></li></ol></body></html>]]
kind, url = Online.parse_response("bing", bing, "Some Plugin", "www.example.com")
print("bing =>", kind, url)
assert(kind == "Saturator", "bing kind " .. tostring(kind))

assert(Online.adapter_for("www.uaudio.com") == "shopify")
assert(Online.adapter_for("www.waves.com") == "waves")
assert(Online.build_url("www.uaudio.com", "shopify", "Ampex ATR-102"):find("suggest.json", 1, true))
print("ONLINE SMOKE OK")
