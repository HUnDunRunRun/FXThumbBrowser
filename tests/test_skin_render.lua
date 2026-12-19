local H = dofile("tests/helpers.lua")
H.setup_path()
local mock = H.resource_root("skin_render")
local calls = { fill = 0, line = 0, grad = 0, circle = 0 }
local now = 1
reaper = {
  GetResourcePath = function() return mock end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function() end,
  APIExists = function() return false end,
  ImGui_GetWindowPos = function() return 10, 20 end,
  ImGui_GetWindowSize = function() return 600, 400 end,
  ImGui_GetWindowDrawList = function() return "dl" end,
  ImGui_DrawList_AddRectFilled = function() calls.fill = calls.fill + 1 end,
  ImGui_DrawList_AddLine = function() calls.line = calls.line + 1 end,
  ImGui_DrawList_AddRectFilledMultiColor = function() calls.grad = calls.grad + 1 end,
  ImGui_DrawList_AddCircleFilled = function() calls.circle = calls.circle + 1 end,
  ImGui_GetTime = function() return now end,
  ImGui_GetMousePos = function() return 100, 80 end,
}
local Theme = require("fxthumb_theme")
local Skin = require("fxthumb_skin")

local function reset()
  calls.fill, calls.line, calls.grad, calls.circle = 0, 0, 0, 0
end

Theme.set_skin("glass_light")
reset()
Skin.background("ctx")
assert(calls.fill > 0 and calls.circle > 0, "glass background should draw slow light pools")
reset()
Skin.header("ctx", 0, 0, 500, 50)
assert(calls.fill > 0 and calls.line > 0, "glass header decoration")
reset()
Skin.card("ctx", "dl", 10, 10, 210, 130, { hovered = false })
assert(calls.line > 0, "glass card rim")
reset()
now = 2
Skin.card("ctx", "dl", 10, 10, 210, 130, { hovered = true })
assert(calls.line > 0, "glass card hover highlight")
reset()
Skin.popup("ctx")
assert(calls.line > 0, "glass popup rim")

Theme.set_skin("protools")
reset()
Skin.background("ctx")
assert(calls.fill > 0 and calls.grad > 0, "Pro Tools background")
reset()
Skin.header("ctx", 0, 0, 500, 50)
assert(calls.grad > 0 and calls.line > 0, "Pro Tools header bevel")
reset()
Skin.card("ctx", "dl", 10, 10, 210, 130, { hovered = true })
assert(calls.line >= 4, "Pro Tools card bevel")
reset()
Skin.popup("ctx")
assert(calls.line >= 2, "Pro Tools popup bevel")

Theme.set_skin("default")
print("SKIN RENDER OK")
