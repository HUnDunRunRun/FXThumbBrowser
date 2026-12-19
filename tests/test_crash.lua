local ROOT = "/tmp/fxthumb_crash_smoke_res"
os.execute("rm -rf " .. ROOT .. " && mkdir -p " .. ROOT .. "/Scripts/FXThumbBrowser/data " .. ROOT .. "/Scripts/FXThumbBrowser/thumbs")
local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
reaper = {
  GetResourcePath = function() return ROOT end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  GetPlayState = function() return 0 end,
  GetOS = function() return "macOS" end,
  EnumerateFiles = function() return nil end,
}
local mock_tracks = { "__FXThumb", "Vocal", "__FXThumb" }
reaper.CountTracks = function() return #mock_tracks end
reaper.GetTrack = function(_, i) return i + 1 end
reaper.GetTrackName = function(id) return true, mock_tracks[id] end
reaper.DeleteTrack = function(id) table.remove(mock_tracks, id) end
local Config = require("fxthumb_config")
Config.ensure_dirs()
local Capture = require("fxthumb_capture")
local Store = require("fxthumb_store")
local CrashGuard = require("fxthumb_crash_guard")
local plugins = {}
for i = 1, 172 do plugins[i] = { name = "Fake " .. i, ident = "Fake: plugin " .. i } end
plugins[172] = { name = "AU: L-ISA Group Control", ident = "L-ISA: L-ISA Group Control" }
Config.write_lines(Config.inflight_file, { "172\tL-ISA: L-ISA Group Control" })
Config.write_lines(Config.progress_file, { "171" })
local p = Capture.recover_crash(plugins)
assert(p and p.ident == "L-ISA: L-ISA Group Control", "recover_crash should return crashed plugin")
assert(CrashGuard.is_quarantined(p), "crashed plugin must be quarantined")
assert(p.quarantined == true and p.quarantine_reason ~= "", "crash reason must be exposed")
assert(#mock_tracks == 1 and mock_tracks[1] == "Vocal", "orphan __FXThumb track should be removed")
local af = assert(io.open(Config.data_dir .. "/capture_attempt.log", "r"))
local attempt_text = af:read("*a"); af:close()
assert(attempt_text:find("recovered%-crash idx=172") ~= nil, "crash recovery attempt should be logged")
assert(#Config.read_lines(Config.inflight_file) == 0, "inflight must be cleared")
-- old format without ident
Config.write_lines(Config.inflight_file, { "172" })
plugins[172].skipped = false
local p2 = Capture.recover_crash(plugins)
assert(p2 and p2.ident == "L-ISA: L-ISA Group Control", "old inflight format must still recover")
-- if thumbnail exists, do not mark skipped
Config.write_lines(Config.inflight_file, { "172" })
Config.write_lines(Config.progress_file, { "171" })
Config.write_lines(Config.skip_file, {})
local f = assert(io.open(Store.thumb_path(plugins[172]), "w")); f:write("x"); f:close()
local p3 = Capture.recover_crash(plugins)
assert(p3 == nil, "existing thumb should not be marked crashed")
assert(#Config.read_lines(Config.inflight_file) == 0, "inflight should clear when thumb exists")
assert(CrashGuard.is_quarantined({ ident = "VST3: En-Space control", name = "En-Space control" }),
  "known aborting plugin should be permanently quarantined")
local listed = false
for _, entry in ipairs(CrashGuard.entries()) do
  if entry.builtin and entry.name == "En-Space control" then listed = true end
end
assert(listed, "built-in quarantine must be listed in CrashGuard.entries for settings UI")
assert(CrashGuard.remove({ ident = "VST3: En-Space control", name = "En-Space control" }),
  "built-in quarantine must be removable")
assert(not CrashGuard.is_quarantined({ ident = "VST3: En-Space control", name = "En-Space control" }),
  "removed built-in quarantine should stay lifted")
assert(CrashGuard.is_quarantined({
  type = "VST",
  name = "VST: TBTECH Cenozoix Compressor (Plugin Alliance)",
  base = "TBTECH Cenozoix Compressor",
  ident = "/Library/Audio/Plug-Ins/VST/Plugin Alliance/TBTECH Cenozoix Compressor.vst",
}), "TBTECH Cenozoix Compressor VST2 must be permanently quarantined")
assert(not CrashGuard.is_quarantined({
  type = "VST3",
  name = "VST3: TBTECH Cenozoix Compressor (Plugin Alliance)",
  base = "TBTECH Cenozoix Compressor",
  ident = "/Library/Audio/Plug-Ins/VST3/TBTECH Cenozoix Compressor.vst3",
}), "working VST3 Cenozoix must not be quarantined")

-- Manual quarantine: users can isolate a plugin themselves, it stays visible,
-- and it can be lifted again.
local manual = { name = "VST3: Manual Quarantine Test", ident = "Test: Manual Quarantine", base = "Manual Quarantine Test" }
assert(CrashGuard.add(manual, "手动隔离：用户选择不在浏览器中加载"),
  "manual quarantine add should succeed")
assert(CrashGuard.is_quarantined(manual) and manual.quarantined,
  "manual quarantine must be reported")
assert(manual.quarantine_manual == true, "manual quarantine must carry manual flag")
local listed_manual = false
for _, entry in ipairs(CrashGuard.entries()) do
  if entry.ident == "Test: Manual Quarantine" and entry.manual then listed_manual = true end
end
assert(listed_manual, "manual quarantine must be listed in settings entries")
assert(CrashGuard.remove(manual), "manual quarantine remove should succeed")
assert(not CrashGuard.is_quarantined(manual) and manual.quarantined == false,
  "manual quarantine remove should clear state")
print("CRASH_RECOVERY_SMOKE_OK")
