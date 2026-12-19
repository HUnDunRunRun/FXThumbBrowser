local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local MOCK_RESOURCE = H.resource_root("test_font")

local log = {}
local created = {}

reaper = {
  GetResourcePath = function() return MOCK_RESOURCE end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  APIExists = function() return true end,
  ImGui_FontFlags_None = function() return 0 end,
  ImGui_FontFlags_Bold = function() return 1 end,
  -- 文档签名：CreateFont(family, flags) —— family 字符串、第二参数是 flags
  ImGui_CreateFont = function(family, flags)
    assert(type(family) == "string", "CreateFont family must be a string")
    assert(type(flags) == "number", "CreateFont flags must be a number")
    created[#created + 1] = { family = family, flags = flags }
    return { family = family, flags = flags }
  end,
  ImGui_Attach = function(ctx, obj) log[#log + 1] = "attach:" .. obj.family .. ":" .. obj.flags end,
  -- 文档签名：PushFont(ctx, font, size) —— 必须三个参数
  ImGui_PushFont = function(ctx, f, size)
    assert(size ~= nil, "PushFont requires a font size (3 args)")
    log[#log + 1] = "push:" .. f.family .. ":" .. size
  end,
  ImGui_PopFont = function() log[#log + 1] = "pop" end,
}

local Theme = require("fxthumb_theme")
Theme.init_fonts()
Theme.attach_fonts("ctx")
Theme.attach_fonts("ctx") -- 第二次应为空操作

print("fonts created:", #created)
for _, c in ipairs(created) do print("  ", c.family, "flags=" .. tostring(c.flags)) end
local attach_count = 0
for _, l in ipairs(log) do if l:find("attach:") then attach_count = attach_count + 1 end end
print("attach count:", attach_count)

local a = Theme.push_font("ctx", "bold")
Theme.pop_font("ctx", a)
local b = Theme.push_font("ctx", "small")
Theme.pop_font("ctx", b)
local c = Theme.push_font("ctx", "title")
Theme.pop_font("ctx", c)
print("push/pop log:", table.concat(log, " | "))

assert(#created == 2, "expected normal + bold fonts")
assert(created[1].family == "Hiragino Sans GB", "should pick Hiragino Sans GB first")
assert(attach_count == 2, "should attach 2 fonts exactly once")
print("FONT SMOKE OK")
