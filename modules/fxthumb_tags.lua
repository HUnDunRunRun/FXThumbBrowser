-- Tags are one ident/tag pair per line (TSV), hand-editable; malformed lines
-- and empty tags are ignored.

local Config = require("fxthumb_config")

local M = {}

local function clean_tag(s)
  local out = tostring(s or ""):gsub("\t", " "):gsub("\r", ""):gsub("\n", "")
  out = out:gsub("^%s+", ""):gsub("%s+$", "")
  return out
end

function M.load()
  local data = { by_ident = {}, names = {} }
  for _, line in ipairs(Config.read_lines(Config.tags_file)) do
    local ident, tag = line:match("^([^\t]+)\t(.+)$")
    tag = clean_tag(tag)
    if ident and ident ~= "" and tag ~= "" then
      local set = data.by_ident[ident]
      if not set then set = {}; data.by_ident[ident] = set end
      set[tag] = true
    end
  end
  for _, set in pairs(data.by_ident) do
    for tag in pairs(set) do data.names[tag] = true end
  end
  return data
end

function M.save(data)
  local lines = {}
  local idents = {}
  for ident in pairs(data.by_ident or {}) do idents[#idents + 1] = ident end
  table.sort(idents)
  for _, ident in ipairs(idents) do
    local tags = {}
    for tag, on in pairs(data.by_ident[ident]) do if on then tags[#tags + 1] = tag end end
    table.sort(tags)
    for _, tag in ipairs(tags) do
      lines[#lines + 1] = ident .. "\t" .. tag
    end
  end
  return Config.write_lines(Config.tags_file, lines)
end

function M.tags_for(data, ident)
  local out = {}
  for tag, on in pairs((data.by_ident and data.by_ident[ident]) or {}) do
    if on then out[#out + 1] = tag end
  end
  table.sort(out)
  return out
end

function M.all_names(data)
  local out = {}
  for tag, on in pairs((data and data.names) or {}) do
    if on then out[#out + 1] = tag end
  end
  table.sort(out)
  return out
end

function M.add(ident, tag)
  tag = clean_tag(tag)
  if not ident or ident == "" or tag == "" then return false, "标签不能为空" end
  local data = M.load()
  local set = data.by_ident[ident]
  if not set then set = {}; data.by_ident[ident] = set end
  set[tag] = true
  data.names[tag] = true
  M.save(data)
  return true
end

function M.remove(ident, tag)
  tag = clean_tag(tag)
  local data = M.load()
  local set = data.by_ident[ident]
  if not set or not set[tag] then return false, "标签不存在" end
  set[tag] = nil
  local empty = true
  for _ in pairs(set) do empty = false break end
  if empty then data.by_ident[ident] = nil end
  M.save(data)
  return true
end

function M.set(ident, tags)
  if not ident or ident == "" then return false end
  local data = M.load()
  local set = {}
  for _, raw in ipairs(tags or {}) do
    local tag = clean_tag(raw)
    if tag ~= "" then set[tag] = true; data.names[tag] = true end
  end
  if next(set) then data.by_ident[ident] = set else data.by_ident[ident] = nil end
  M.save(data)
  return true
end

function M.clear_tree(ident)
  local data = M.load()
  data.by_ident[ident] = nil
  M.save(data)
end

function M.attach(plugins)
  local data = M.load()
  for _, p in ipairs(plugins or {}) do
    p.tags = M.tags_for(data, p.ident)
  end
end

function M.counts(plugins)
  local data = M.load()
  local counts = {}
  for _, p in ipairs(plugins or {}) do
    for _, tag in ipairs(M.tags_for(data, p.ident)) do
      counts[tag] = (counts[tag] or 0) + 1
    end
  end
  return counts
end

return M
