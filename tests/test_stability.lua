local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local tmp = H.resource_root("stability")
reaper = {
  GetResourcePath = function() return tmp end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  GetOS = function() return "macOS" end,
  EnumerateFiles = function() return nil end,
}

local Config = require("fxthumb_config")
Config.ensure_dirs()
local function read_raw(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

-- UTF-8 search normalization must keep CJK text, unlike clean_name (ASCII only).
assert(Config.search_norm("Vocal 人声") == "vocal 人声", "search_norm keeps CJK")
assert(Config.search_norm("Café") == "café", "search_norm keeps accented text")

-- User naming in collections/tags is UTF-8 safe.
local Collections = require("fxthumb_collections")
local Tags = require("fxthumb_tags")
assert(Collections.create("人声链"), "Chinese collection name accepted")
assert(Collections.add("人声链", { "Test: Vocal" }), "Chinese collection add")
assert(Collections.names_for(Collections.load(), "Test: Vocal")[1] == "人声链")
assert(Tags.add("Test: Vocal", "温暖"), "Chinese tag accepted")
assert(Tags.tags_for(Tags.load(), "Test: Vocal")[1] == "温暖")

-- Atomic writes and log rotation.
assert(Config.write_text(Config.favorites_file, "A\tB\n"), "atomic write")
assert(read_raw(Config.favorites_file) == "A\tB\n", "atomic write content")
local big = string.rep("x", 1024 * 1024 + 10)
assert(Config.write_text(Config.data_dir .. "/rotation_test.log", big))
Config.append_log(Config.data_dir .. "/rotation_test.log", "tail\n")
local rotated = io.open(Config.data_dir .. "/rotation_test.log.old", "rb")
assert(rotated, "log rotation creates .old")
rotated:close()
assert(read_raw(Config.data_dir .. "/rotation_test.log") == "tail\n",
  "rotated log starts fresh")

-- Reset helper clears every filter field, including thumb filter.
local Common = require("fxthumb_ui_common")
local state = {
  search = "x", type_filter = "AU", kind_filter = "EQ",
  use_case_filter = "Vocals", vendor_filter = "Apple",
  vendor_filter_search = "app", favorites_only = true,
  quick_filter = "favorites", thumb_filter = "missing",
  collection_filter = "C", tag_filter = "t",
  group_by = "vendor", sort_by = "recent",
}
Common.reset_filters(state)
assert(state.search == "" and state.quick_filter == "all"
  and state.thumb_filter == "all" and state.favorites_only == false
  and state.collection_filter == "All" and state.tag_filter == ""
  and state.group_by == "none" and state.sort_by == "name"
  and state.refilter == true, "reset_filters clears all")

-- Crash guard caches and still supports manual add/remove/reload.
local CrashGuard = require("fxthumb_crash_guard")
CrashGuard.reload()
local manual = { name = "VST3: Stability Test", ident = "Test: Stability", base = "Stability Test" }
assert(CrashGuard.add(manual, "手动隔离：测试"), "manual quarantine add")
assert(CrashGuard.is_quarantined(manual), "manual quarantine cached")
local listed = false
for _, entry in ipairs(CrashGuard.entries()) do
  if entry.ident == "Test: Stability" then listed = true end
end
assert(listed, "manual quarantine listed")
assert(CrashGuard.remove(manual), "manual quarantine remove")
assert(not CrashGuard.is_quarantined(manual), "manual quarantine removed")
CrashGuard.reload()
assert(not CrashGuard.is_quarantined(manual), "reload sees removal")

print("STABILITY OK")
