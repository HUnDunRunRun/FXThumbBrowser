local ROOT = "/tmp/fxthumb_capture_async_res"
os.execute("rm -rf " .. ROOT .. " && mkdir -p " .. ROOT .. "/Scripts/FXThumbBrowser/data " .. ROOT .. "/Scripts/FXThumbBrowser/thumbs")
local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local fake_track = {}
reaper = {
  GetResourcePath = function() return ROOT end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  GetPlayState = function() return 0 end,
  GetOS = function() return "macOS" end,
  EnumerateFiles = function() return nil end,
  GetSelectedTrack = function() return fake_track end,
  CountTracks = function() return 0 end,
  InsertTrackAtIndex = function() end,
  GetTrack = function() return fake_track end,
  SetOnlyTrackSelected = function() end,
  DeleteTrack = function() end,
  ValidatePtr = function() return true end,
  TrackFX_AddByName = function() return 0 end,
  TrackFX_Show = function() end,
  TrackFX_GetFloatingWindow = function() return {} end,
  JS_Window_SetForeground = function() end,
  JS_Window_SetFocus = function() end,
  JS_Window_GetRect = function() return true, 10, 20, 310, 220 end,
}
local Config = require("fxthumb_config")
Config.ensure_dirs()
local Capture = require("fxthumb_capture")
local Store = require("fxthumb_store")
local real_execute = os.execute
local exec_count = 0
os.execute = function(cmd) exec_count = exec_count + 1; return 0 end
local p1 = { name = "Async One", ident = "VST3: Async One", base = "Async One", alias = "" }
local p2 = { name = "Async Two", ident = "VST3: Async Two", base = "Async Two", alias = "" }
local ok, msg = Capture.start_batch({ p1, p2 }, nil, nil, false, true)
assert(ok, msg)
Capture.tick() -- advance to p1
Capture.tick() -- load p1
for i = 1, 36 do Capture.tick() end -- wait -> start async job
assert(Capture.is_batch_running(), "batch should still be running while async job waits")
local t0 = os.clock()
Capture.stop()
assert(not Capture.is_batch_running(), "stop must end batch immediately")
assert(os.clock() - t0 < 0.2, "stop should be non-blocking")
assert(Config.read_lines(Config.progress_file)[1] == "0", "pause before current plugin finishes must resume at 0")
local remaining = reaper.EnumerateFiles(Config.data_dir, -1)
assert(not remaining, "temporary job files should be cleaned")
print("CAPTURE_ASYNC_SMOKE_OK execs=" .. exec_count)
os.execute = real_execute
