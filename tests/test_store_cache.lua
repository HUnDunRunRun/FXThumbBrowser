local H = dofile("tests/helpers.lua")
H.setup_path()
local tmp = H.resource_root("store_cache")
local now = 10
local create_calls = 0
local get_size_calls = 0
reaper = {
  GetResourcePath = function() return tmp end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function(p) os.execute("mkdir -p '" .. p .. "'") end,
  EnumerateFiles = function() return nil end,
  GetOS = function() return "macOS" end,
  time_precise = function() return now end,
  ImGui_CreateImage = function() create_calls = create_calls + 1; return { handle = "img" } end,
  ImGui_Image_GetSize = function() get_size_calls = get_size_calls + 1; return 160, 90 end,
}
local Config = require("fxthumb_config")
local Store = require("fxthumb_store")
Config.ensure_dirs()

local plugin = {
  name = "VST3: Cache Test (Vendor)", ident = "Vendor: Cache Test", base = "Cache Test",
  type = "VST3", vendor = "Vendor", kind = "Other", kinds = { "Other" },
}
assert(Store.thumb_exists(plugin) == false, "initially missing")
local f = assert(io.open(Store.thumb_path(plugin), "w"))
f:write("x")
f:close()
assert(Store.thumb_exists(plugin) == false, "negative result cached")
assert(Store.thumb_exists(plugin, true) == true, "fresh bypasses negative cache")
now = 13
assert(Store.thumb_exists(plugin) == true, "negative cache expires")
os.remove(Store.thumb_path(plugin))
Store.invalidate(plugin.ident)
assert(Store.thumb_exists(plugin) == false, "invalidate clears positive cache")

assert(Store.get_image("ctx", plugin) == nil, "missing image returns nil")
assert(Store.get_image("ctx", plugin) == nil, "missing image is negatively cached")
assert(create_calls == 0, "missing image must not create a texture")
local imgf = assert(io.open(Store.thumb_path(plugin), "w"))
imgf:write("x")
imgf:close()
now = now + 2
local img = Store.get_image("ctx", plugin)
assert(img, "image loads after negative cache expiry")
assert(create_calls == 1, "texture created once")
assert(Store.get_image("ctx", plugin) == img and create_calls == 1, "texture reused")
local w, h = Store.image_size(img)
assert(w == 160 and h == 90, "image size read")
local size_calls = get_size_calls
Store.image_size(img)
assert(get_size_calls == size_calls, "image size is cached per texture")
print("STORE CACHE OK")
