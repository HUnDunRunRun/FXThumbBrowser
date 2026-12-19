-- Backup / restore of the user-editable data files (favorites, aliases,
-- overrides, usage, collections, tags, merges, external directories).
-- Export is a plain directory with a manifest; it does not depend on a
-- platform-specific archive tool.

local Config = require("fxthumb_config")

local M = {}
local MANIFEST = "manifest.txt"

local function base_name(path)
  return path:match("([^/\\]+)$") or path
end

local function read_all(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local content = f:read("*a")
  f:close()
  return content or ""
end

local function write_all(path, content)
  return Config.write_text(path, content)
end

function M.export_all(dest_dir)
  if not dest_dir or dest_dir == "" then return false, "请填写导出目录" end
  if reaper.RecursiveCreateDirectory then
    reaper.RecursiveCreateDirectory(dest_dir, 0)
  else
    os.execute("mkdir -p " .. Config.shell_quote(dest_dir))
  end
  local names = {}
  for _, path in ipairs(Config.user_data_files) do
    names[#names + 1] = base_name(path)
  end
  local manifest = { "FXThumbBrowserData 1" }
  for _, name in ipairs(names) do
    manifest[#manifest + 1] = name
  end
  if not write_all(dest_dir .. "/" .. MANIFEST, table.concat(manifest, "\n") .. "\n") then
    return false, "无法写入导出清单：" .. dest_dir
  end
  local exported = 0
  for _, path in ipairs(Config.user_data_files) do
    local content = read_all(path) or ""
    if not write_all(dest_dir .. "/" .. base_name(path), content) then
      return false, "导出失败：" .. base_name(path)
    end
    exported = exported + 1
  end
  return true, "已导出 " .. tostring(exported) .. " 个数据文件到 " .. dest_dir
end

function M.import_all(src_dir)
  if not src_dir or src_dir == "" then return false, "请填写导入目录" end
  local manifest = read_all(src_dir .. "/" .. MANIFEST)
  if not manifest then return false, "找不到导出清单：" .. src_dir .. "/" .. MANIFEST end
  local allowed, allowed_list = {}, {}
  for _, path in ipairs(Config.user_data_files) do
    local name = base_name(path)
    allowed[name] = true
    allowed_list[#allowed_list + 1] = name
  end
  local lines = {}
  for line in manifest:gmatch("[^\r\n]+") do lines[#lines + 1] = line end
  if lines[1] ~= "FXThumbBrowserData 1" then return false, "清单格式不支持" end
  -- Validate everything before touching any live file.
  local contents = {}
  for i = 2, #lines do
    local name = lines[i]
    if not allowed[name] then return false, "清单包含未知文件：" .. name end
    local content = read_all(src_dir .. "/" .. name)
    if not content then return false, "缺少数据文件：" .. name end
    contents[name] = content
  end
  local seen = 0
  local originals = {}
  local targets = {}
  for _, name in ipairs(allowed_list) do
    local path = nil
    for _, candidate in ipairs(Config.user_data_files) do
      if base_name(candidate) == name then path = candidate break end
    end
    if path and contents[name] ~= nil then
      targets[#targets + 1] = { name = name, path = path }
      originals[path] = read_all(path)
    end
  end
  for _, name in ipairs(allowed_list) do
    local path = nil
    for _, candidate in ipairs(Config.user_data_files) do
      if base_name(candidate) == name then path = candidate break end
    end
    if path and contents[name] ~= nil then
      if not write_all(path, contents[name]) then
        for _, target in ipairs(targets) do
          local original = originals[target.path]
          if original ~= nil then write_all(target.path, original)
          else os.remove(target.path) end
        end
        return false, "写入失败：" .. name .. "（已尝试恢复原数据）"
      end
      seen = seen + 1
    end
  end
  if seen == 0 then return false, "清单中没有可导入的数据文件" end
  return true, "已导入 " .. tostring(seen) .. " 个数据文件"
end

function M.default_export_dir()
  return Config.data_dir .. "/export"
end

return M
