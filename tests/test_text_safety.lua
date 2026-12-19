local H = dofile("tests/helpers.lua")
H.setup_path()

local calc_calls = 0
local tmp = H.resource_root("text_safety")
reaper = {
  GetResourcePath = function() return tmp end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function(p) os.execute("mkdir -p '" .. p .. "'") end,
  APIExists = function() return false end,
  ImGui_CalcTextSize = function(ctx, s)
    calc_calls = calc_calls + 1
    local len = 0
    for _ in utf8.codes(s) do len = len + 1 end
    return len * 8, 16
  end,
}

local Text = require("fxthumb_text")
local Common = require("fxthumb_ui_common")
local Theme = require("fxthumb_theme")

local bad = "A\255B\195"
local clean = Text.sanitize(bad)
assert(clean == "A?B?", "invalid UTF-8 bytes must be replaced: " .. tostring(clean))
assert(Text.prefix("人声测试", 2) == "人声", "UTF-8 prefix")
assert(Text.trunc("人声测试", 3) == "人声…", "UTF-8 truncation with ellipsis")
assert(Text.trunc("abc", 3) == "abc", "short ASCII must not change")

assert(Common.trunc("人声测试", 2) == "人…", "Common.trunc delegates to UTF-8 safe truncation")
assert(Common.fit_text("ctx", "人声测试设备", 32) ~= "人声测试设备", "fit_text must truncate by width")

Common.clear_text_cache()
calc_calls = 0
local a = Common.text_width("ctx", "hello")
local b = Common.text_width("ctx", "hello")
assert(a == b and calc_calls == 1, "text width must be cached by text/font/scale")
local fitted = Common.fit_text("ctx", "这是一个非常长的中文插件名称测试", 80)
local before = calc_calls
assert(Common.fit_text("ctx", "这是一个非常长的中文插件名称测试", 80) == fitted,
  "fit_text result must be cached")
assert(calc_calls == before, "cached fit_text must not measure again")

Theme.font_generation = (Theme.font_generation or 0) + 1
Common.text_width("ctx", "hello")
assert(calc_calls > before, "font generation change must invalidate width cache")

local state = { search = "abc", search_pending = true, search_at = 123,
  type_filter = "VST3", kind_filter = "All", use_case_filter = "All",
  vendor_filter = "All", favorites_only = true, quick_filter = "favorites",
  collection_filter = "All", tag_filter = "", show_merged = true }
Common.reset_filters(state)
assert(state.search == "" and state.search_pending == false and state.search_at == nil,
  "reset_filters must clear pending search")

print("TEXT SAFETY OK")
