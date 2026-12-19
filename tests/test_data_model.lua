local H = dofile("tests/helpers.lua")
H.setup_path()
local tmp = H.resource_root("data_model")
reaper = {
  GetResourcePath = function() return tmp end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function(p) os.execute("mkdir -p '" .. p .. "'") end,
  APIExists = function(n) return n == "EnumInstalledFX" end,
  EnumInstalledFX = function(i)
    local list = {
      { true, "VST3: AMEK EQ 200 (Plugin Alliance)", "Plugin Alliance: AMEK EQ 200" },
      { true, "AU: AMEK EQ 200 (Plugin Alliance)", "Plugin Alliance: AMEK EQ 200 AU" },
      { true, "VST3: Ampeg B15N (Plugin Alliance)", "Plugin Alliance: Ampeg B15N" },
    }
    return table.unpack(list[i + 1] or { false })
  end,
  EnumerateFiles = function() return nil end,
}
local Config = require("fxthumb_config")
local Collections = require("fxthumb_collections")
local Tags = require("fxthumb_tags")
local Merges = require("fxthumb_merges")
local Catalog = require("fxthumb_catalog")
local View = require("fxthumb_view")
Config.ensure_dirs()

assert(Collections.create("Favorite Chains"), "collection create")
assert(not Collections.create("Favorite Chains"), "duplicate collection rejected")
assert(Collections.add("Favorite Chains", { "Plugin Alliance: AMEK EQ 200" }) == true, "add to collection")
assert(Collections.add("Empty Set", {}) == true, "empty collection")
local data = Collections.load()
local names = Collections.names_for(data, "Plugin Alliance: AMEK EQ 200")
assert(#names == 1 and names[1] == "Favorite Chains", "collection membership")
assert(#Collections.members(data, "Favorite Chains") == 1, "collection members")
assert(Collections.rename("Favorite Chains", "Vocals"), "rename collection")
assert(Collections.names_for(Collections.load(), "Plugin Alliance: AMEK EQ 200")[1] == "Vocals", "rename keeps members")
assert(Collections.delete("Vocals"), "delete collection")
assert(#Collections.names_for(Collections.load(), "Plugin Alliance: AMEK EQ 200") == 0, "delete removes membership")
local f = assert(io.open(Config.collections_file, "a")); f:write("badline\n"); f:close()
assert(Collections.create("A"), "collection after corrupt line")
assert(Collections.add("A", { "Plugin Alliance: AMEK EQ 200" }), "add after corrupt line")

assert(Tags.add("Plugin Alliance: AMEK EQ 200", "温暖"), "tag add")
assert(Tags.add("Plugin Alliance: AMEK EQ 200", "EQ"), "tag add 2")
assert(#Tags.tags_for(Tags.load(), "Plugin Alliance: AMEK EQ 200") == 2, "tag list")
assert(Tags.remove("Plugin Alliance: AMEK EQ 200", "EQ"), "tag remove")
assert(Tags.set("Plugin Alliance: Ampeg B15N", { "Bass", "温暖" }), "tag set")
local counts = Tags.counts({
  { ident = "Plugin Alliance: AMEK EQ 200" },
  { ident = "Plugin Alliance: Ampeg B15N" },
})
assert(counts["温暖"] == 2 and counts["Bass"] == 1, "tag counts")
local tf = assert(io.open(Config.tags_file, "a")); tf:write("broken-no-tab\n"); tf:close()
assert(#Tags.all_names(Tags.load()) == 2, "corrupt tag ignored")

local plugins = Catalog.scan()
assert(#plugins == 3, "scan count")
local by_ident = {}
for _, p in ipairs(plugins) do by_ident[p.ident] = p end
assert(by_ident["Plugin Alliance: AMEK EQ 200"].collections[1] == "A", "Catalog attaches collections")
assert(#by_ident["Plugin Alliance: Ampeg B15N"].tags == 2, "Catalog attaches tags")

local group = Merges.merge({ "Plugin Alliance: AMEK EQ 200", "Plugin Alliance: AMEK EQ 200 AU" })
assert(group and #group.members == 2, "merge creates group")
assert(Merges.group_for("Plugin Alliance: AMEK EQ 200 AU"), "group lookup")
Merges.apply(plugins)
local visible = View.filter(plugins, { quick_filter = "all" })
local eq = 0
for _, p in ipairs(visible) do if (p.base or ""):find("AMEK", 1, true) then eq = eq + 1 end end
assert(eq == 1, "merged duplicates collapse to one card")
local searched = View.filter(plugins, { search = "amek au", quick_filter = "all" })
assert(#searched == 1 and searched[1].merge_members, "search hidden member finds representative")
local group2 = Merges.merge({ "Plugin Alliance: AMEK EQ 200", "Plugin Alliance: Ampeg B15N" })
assert(group2 and #Merges.load() == 1, "overlapping merge replaces old group")
assert(Merges.unmerge("Plugin Alliance: AMEK EQ 200"), "unmerge")
assert(#Merges.load() == 0, "unmerge removes group")
print("DATA MODEL OK: collections/tags/merges")
