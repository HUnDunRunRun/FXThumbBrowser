local M = {}

local source = debug.getinfo(1, "S").source:sub(2)
local test_dir = source:match("(.*/)") or "./"
M.root = test_dir == "tests/" and "./" or test_dir:gsub("tests/$", "")

local function shell_quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end
M.shell_quote = shell_quote

function M.setup_path()
  package.path = M.root .. "/modules/?.lua;" .. package.path
end

function M.reset_dir(path)
  os.execute("rm -rf -- " .. shell_quote(path) .. " && mkdir -p " .. shell_quote(path))
end

function M.resource_root(name)
  local root = "/tmp/fxthumb_tests/" .. name
  M.reset_dir(root)
  os.execute(
    "mkdir -p "
      .. shell_quote(root .. "/Scripts/FXThumbBrowser/data")
      .. " "
      .. shell_quote(root .. "/Scripts/FXThumbBrowser/thumbs")
  )
  return root
end

function M.temp_dir(name)
  local dir = "/tmp/fxthumb_tests/" .. name
  M.reset_dir(dir)
  return dir
end

function M.cleanup(path)
  if path and path:sub(1, #"/tmp/fxthumb_tests/") == "/tmp/fxthumb_tests/" then
    os.execute("rm -rf -- " .. shell_quote(path))
  end
end

function M.confirm(ok, err)
  if not ok then
    error(err or "test failed")
  end
end

return M
