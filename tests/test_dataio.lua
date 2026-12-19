local H = dofile("tests/helpers.lua")
H.setup_path()
local tmp = H.resource_root("dataio")
reaper = {
  GetResourcePath = function() return tmp end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function(p) os.execute("mkdir -p '" .. p .. "'") end,
}
local Config = require("fxthumb_config")
local DataIO = require("fxthumb_dataio")
Config.ensure_dirs()

Config.save_set(Config.favorites_file, { A = true, B = true })
Config.write_lines(Config.tags_file, { "A\twarm", "B\tbass" })
assert(DataIO.export_all(tmp .. "/export"))
Config.save_set(Config.favorites_file, { A = true })
Config.write_lines(Config.tags_file, {})
local d = assert(io.open(tmp .. "/export/manifest.txt")); d:close()
assert(DataIO.import_all(tmp .. "/export"), "import should succeed")
assert(Config.load_set(Config.favorites_file).B == true, "favorites restored")
assert(#Config.read_lines(Config.tags_file) == 2, "tags restored")

local bad = tmp .. "/bad"
os.execute("mkdir -p " .. Config.shell_quote(bad))
local m = assert(io.open(bad .. "/manifest.txt", "w"))
m:write("FXThumbBrowserData 1\n../evil.txt\n"); m:close()
assert(not DataIO.import_all(bad), "unknown manifest entry rejected")
assert(Config.load_set(Config.favorites_file).B == true, "rejected import leaves data intact")
print("DATA IO OK")
