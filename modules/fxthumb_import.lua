local M = {}

local Config = require("fxthumb_config")
local Store = require("fxthumb_store")

local IMAGE_EXT = { png = true, jpg = true, jpeg = true }

local function image_name(fn)
  if not fn then return nil end
  local base = fn:match("^(.+)%.%w+$")
  local ext = fn:match("%.(%w+)$")
  if not base or not ext or not IMAGE_EXT[ext:lower()] then return nil end
  return base
end

local function scan_dirs(dirs)
  local by_name = {}
  local visited = {}
  local function add(dir, depth)
    if not dir or dir == "" or visited[dir] or depth > 3 then return end
    visited[dir] = true
    local idx = 0
    while reaper.EnumerateFiles do
      local fn = reaper.EnumerateFiles(dir, idx)
      if not fn then break end
      idx = idx + 1
      local base = image_name(fn)
      if base then
        local key = Config.clean_name(base)
        if key ~= "" then
          by_name[key] = by_name[key] or {}
          by_name[key][#by_name[key] + 1] = dir .. "/" .. fn
        end
      end
    end
    if reaper.EnumerateSubdirectories then
      local si = 0
      while true do
        local sub = reaper.EnumerateSubdirectories(dir, si)
        if not sub then break end
        si = si + 1
        if sub ~= "." and sub ~= ".." then add(dir .. "/" .. sub, depth + 1) end
      end
    end
  end
  for _, dir in ipairs(dirs or {}) do add(dir, 0) end
  return by_name
end

local function candidate_keys(plugin)
  local keys, seen = {}, {}
  local function add(s)
    local k = Config.clean_name(s or "")
    if k ~= "" and not seen[k] then
      seen[k] = true
      keys[#keys + 1] = k
    end
  end
  add(plugin.alias)
  add(plugin.base)
  add(plugin.name)
  return keys
end

function M.scan_external()
  local dirs = Config.read_lines(Config.external_file)
  if #dirs == 0 then
    dirs = Config.default_external_dirs()
  end
  return scan_dirs(dirs)
end

function M.match_plugin(plugin, index)
  for _, key in ipairs(candidate_keys(plugin)) do
    local list = index[key]
    if list then
      if #list == 1 then return list[1], key end
      return nil, key, "ambiguous"
    end
  end
  return nil
end

function M.import_all(plugins, opts)
  opts = opts or {}
  Config.ensure_dirs()
  local index = M.scan_external()
  local report = { matched = 0, imported = 0, skipped = 0, ambiguous = 0, unmatched = 0 }
  for _, p in ipairs(plugins or {}) do
    local src, key, state = M.match_plugin(p, index)
    if src then
      report.matched = report.matched + 1
      local dest = Store.thumb_path(p)
      local existing = io.open(dest, "rb")
      local exists = existing ~= nil
      if existing then existing:close() end
      if exists and not opts.overwrite then
        report.skipped = report.skipped + 1
      else
        local f = io.open(src, "rb")
        local data = f and f:read("*a") or nil
        if f then f:close() end
        if data and #data > 0 then
          if opts.dry_run then
            report.imported = report.imported + 1
          else
            local out = io.open(dest, "wb")
            if out then
              out:write(data)
              out:close()
              Store.invalidate(p.ident)
              report.imported = report.imported + 1
            else
              report.skipped = report.skipped + 1
            end
          end
        else
          report.skipped = report.skipped + 1
        end
      end
    elseif state == "ambiguous" then
      report.ambiguous = report.ambiguous + 1
    else
      report.unmatched = report.unmatched + 1
    end
  end
  local msg = string.format(
    "外部缩略图导入完成：导入 %d，跳过 %d，歧义 %d，未匹配 %d",
    report.imported, report.skipped, report.ambiguous, report.unmatched)
  return report, msg
end

return M
