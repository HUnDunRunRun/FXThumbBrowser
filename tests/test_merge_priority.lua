local __DIR = (debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./")
local H = dofile(__DIR .. "helpers.lua")
H.setup_path()
local tmp = H.resource_root("merge_priority")
local ext = {}
reaper = {
  GetResourcePath = function() return tmp end,
  RecursiveCreateDirectory = function() end,
  GetExtState = function(_, key) return ext[key] or "" end,
  SetExtState = function(_, key, value) ext[key] = value end,
  GetOS = function() return "macOS" end,
  EnumerateFiles = function() return nil end,
}

local Config = require("fxthumb_config")
local Merges = require("fxthumb_merges")
Config.ensure_dirs()

local function plugin(format, ident)
  return {
    name = format .. ": Test Plug", ident = ident or (format .. ": Test Plug"),
    base = "Test Plug", type = format, alias = "",
  }
end

-- Auto merge: AU beats VST3 beats VST beats JS, regardless of scan order.
local vst = plugin("VST")
local js = plugin("JS")
local au = plugin("AU")
local vst3 = plugin("VST3")
local vst3i = plugin("VST3i")
local vsti = plugin("VSTi")
local list = { vst, js, au, vst3, vst3i, vsti }
Merges.apply(list)
assert(au.merge_members and not au.merged_into, "AU should be the representative")
assert(au.merge_group == "auto:testplug", "auto group id")
assert(#au.merge_members == 5, "all other formats hidden")
local order = {}
for i, member in ipairs(au.merge_members) do order[member.type] = i end
assert(order.VST3 == 1 and order.VST3i == 2 and order.VSTi == 3
  and order.VST == 4 and order.JS == 5, "members ordered by format priority")
for _, p in ipairs({ vst, js, vst3, vst3i, vsti }) do
  assert(p.merged_into == au.ident, "non-AU format is hidden")
end

-- Same priority keeps scan order as the tie-breaker.
local a = plugin("VST3", "B: Same Priority")
local b = plugin("VST3", "A: Same Priority")
a.base, b.base = "Same Priority", "Same Priority"
Merges.apply({ a, b })
assert(a.merge_members and not a.merged_into, "first scanned VST3 stays representative")

-- Manual merge groups use the same priority, and disable auto merge first.
Config.set_ext("merge_formats", "0")
local mvst = plugin("VST", "Manual VST")
local mau = plugin("AU", "Manual AU")
Config.write_lines(Config.merges_file, {})
local group = Merges.merge({ mvst.ident, mau.ident })
assert(group, "manual merge")
Merges.apply({ mvst, mau })
assert(mau.merge_members and not mau.merged_into, "manual group picks AU")
assert(mau.merge_members[1].ident == mvst.ident, "manual group hides VST")

-- With auto merge off, different formats are not collapsed automatically.
Config.write_lines(Config.merges_file, {})
local off_vst = plugin("VST", "Off VST")
local off_au = plugin("AU", "Off AU")
Merges.apply({ off_vst, off_au })
assert(not off_vst.merged_into and not off_au.merged_into, "auto merge off leaves formats separate")

print("MERGE PRIORITY OK")
