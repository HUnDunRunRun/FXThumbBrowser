local M = {}

local resource = reaper.GetResourcePath()
M.root       = resource .. "/Scripts/FXThumbBrowser"
M.thumbs_dir = M.root .. "/thumbs"
M.data_dir   = M.root .. "/data"

M.favorites_file   = M.data_dir .. "/favorites.txt"
M.overrides_file   = M.data_dir .. "/overrides.txt"
M.aliases_file     = M.data_dir .. "/aliases.txt"
M.kind_overrides_file = M.data_dir .. "/kind_overrides.txt"
M.use_case_overrides_file = M.data_dir .. "/use_case_overrides.txt"
M.vendor_overrides_file = M.data_dir .. "/vendor_overrides.txt"
M.online_kinds_file   = M.data_dir .. "/online_kinds.txt"
M.online_classes_file = M.data_dir .. "/online_classes.txt"
M.skip_file        = M.data_dir .. "/skip.txt"
M.crash_quarantine_file = M.data_dir .. "/crash_quarantine.txt"
M.crash_builtin_off_file = M.data_dir .. "/crash_builtin_off.txt"
M.external_file    = M.data_dir .. "/external_dirs.txt"
M.progress_file    = M.data_dir .. "/batch_progress.txt"
M.inflight_file    = M.data_dir .. "/batch_inflight.txt"
M.usage_file       = M.data_dir .. "/usage.tsv"
M.collections_file = M.data_dir .. "/collections.tsv"
M.tags_file        = M.data_dir .. "/tags.tsv"
M.merges_file      = M.data_dir .. "/merges.tsv"

M.user_data_files = {
  M.favorites_file,
  M.overrides_file,
  M.aliases_file,
  M.kind_overrides_file,
  M.use_case_overrides_file,
  M.vendor_overrides_file,
  M.online_kinds_file,
  M.online_classes_file,
  M.skip_file,
  M.crash_quarantine_file,
  M.crash_builtin_off_file,
  M.external_file,
  M.usage_file,
  M.collections_file,
  M.tags_file,
  M.merges_file,
}

local function ensure_dir(path)
  reaper.RecursiveCreateDirectory(path, 0)
end

function M.ensure_dirs()
  ensure_dir(M.root)
  ensure_dir(M.thumbs_dir)
  ensure_dir(M.data_dir)
end

function M.shell_quote(s)
  s = tostring(s)
  return "'" .. (s:gsub("'", "'\\''")) .. "'"
end

function M.read_lines(path)
  local lines = {}
  local f = io.open(path, "r")
  if not f then return lines end
  for line in f:lines() do
    local clean = line:gsub("\r$", "")
    if clean ~= "" then lines[#lines + 1] = clean end
  end
  f:close()
  return lines
end

function M.write_text(path, content)
  if not path or path == "" then return false end
  local tmp = path .. ".tmp"
  local f = io.open(tmp, "wb")
  if not f then return false end
  local ok = f:write(tostring(content or ""))
  f:close()
  if not ok then os.remove(tmp); return false end
  local renamed = os.rename(tmp, path)
  if not renamed then
    -- Windows may refuse rename-over-existing; keep the old file intact on
    -- failure and report the error instead of leaving a half-written file.
    os.remove(tmp)
    return false
  end
  return true
end

function M.write_lines(path, lines)
  local out = {}
  for _, line in ipairs(lines) do
    out[#out + 1] = tostring(line)
  end
  local content = #out > 0 and (table.concat(out, "\n") .. "\n") or ""
  return M.write_text(path, content)
end

local function file_size(path)
  local f = io.open(path, "rb")
  if not f then return 0 end
  local n = f:seek("end") or 0
  f:close()
  return n
end

function M.append_log(path, text, limit)
  limit = limit or (1024 * 1024)
  if file_size(path) >= limit then
    os.remove(path .. ".old")
    os.rename(path, path .. ".old")
  end
  local f = io.open(path, "a")
  if not f then return false end
  f:write(tostring(text or ""))
  f:close()
  return true
end

function M.load_set(path)
  local set = {}
  for _, line in ipairs(M.read_lines(path)) do set[line] = true end
  return set
end

function M.save_set(path, set)
  local lines = {}
  for k, v in pairs(set) do
    if v then lines[#lines + 1] = k end
  end
  table.sort(lines)
  return M.write_lines(path, lines)
end

function M.load_map(path)
  local map = {}
  for _, line in ipairs(M.read_lines(path)) do
    local k, v = line:match("^([^\t]+)\t(.*)$")
    if k then map[k] = v end
  end
  return map
end

function M.save_map(path, map)
  local lines = {}
  for k, v in pairs(map) do
    lines[#lines + 1] = tostring(k) .. "\t" .. tostring(v)
  end
  table.sort(lines)
  return M.write_lines(path, lines)
end

function M.get_ext(key, default)
  local v = reaper.GetExtState("FXThumbBrowser", key)
  if v == nil or v == "" then return default end
  return v
end

function M.set_ext(key, value)
  reaper.SetExtState("FXThumbBrowser", key, tostring(value), true)
end

function M.hash(s)
  local h = 5381
  for i = 1, #s do
    h = (h * 33 + s:byte(i)) % 4294967296
  end
  return string.format("%08x", h)
end

function M.thumb_path(ident)
  local base = ident:gsub("[^%w%.%-]", "_")
  if #base > 100 then base = base:sub(1, 100) end
  return M.thumbs_dir .. "/" .. base .. "_" .. M.hash(ident) .. ".png"
end

function M.clean_name(s)
  return (tostring(s):lower():gsub("[^%w]", ""))
end

-- Search normalization that keeps non-ASCII text (Chinese vendor/alias names)
-- intact; clean_name is for identifiers and intentionally strips everything
-- outside ASCII alphanumerics.
function M.search_norm(s)
  local out = tostring(s or ""):lower()
  out = out:gsub("[%p%c]", " ")
  out = out:gsub("%s+", " ")
  return (out:gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.default_external_dirs()
  local home = os.getenv("HOME") or os.getenv("USERPROFILE") or "."
  local dirs = {
    home .. "/Documents/REAPER/Thumbnails",
    home .. "/Library/Application Support/REAPER/Scripts/ReaPrettyBrowser/thumbs",
    home .. "/Library/Application Support/REAPER/Scripts/ReaPrettyBrowser/Thumbnails",
    home .. "/AppData/Roaming/REAPER/Scripts/ReaPrettyBrowser/thumbs",
    home .. "/AppData/Roaming/REAPER/Scripts/ReaPrettyBrowser/Thumbnails",
    home .. "/Library/Application Support/Steinberg/VST Audio Plugins Snapshots",
  }
  local out, seen = {}, {}
  for _, dir in ipairs(dirs) do
    if not seen[dir] then seen[dir] = true; out[#out + 1] = dir end
  end
  return out
end

return M
