-- Collections are manually editable TSV files:
--   @collection<TAB>Name        declares a collection (including empty ones)
--   Name<TAB>plugin_ident       puts an ident in a collection

local Config = require("fxthumb_config")

local M = {}

local function clean_name(s)
  local out = tostring(s or ""):gsub("\t", " "):gsub("\r", ""):gsub("\n", "")
  out = out:gsub("^%s+", ""):gsub("%s+$", "")
  return out
end

function M.load()
  local data = { names = {}, name_set = {}, members = {}, by_ident = {} }
  local function ensure(name)
    if not data.name_set[name] then
      data.name_set[name] = true
      data.names[#data.names + 1] = name
      data.members[name] = {}
    end
  end
  for _, line in ipairs(Config.read_lines(Config.collections_file)) do
    local declared = line:match("^@collection\t(.+)$")
    if declared then
      local name = clean_name(declared)
      if name ~= "" then ensure(name) end
    else
      local name, ident = line:match("^([^\t]+)\t(.+)$")
      name = clean_name(name)
      if name ~= "" and ident and ident ~= "" then
        ensure(name)
        if not data.members[name][ident] then
          data.members[name][ident] = true
        end
      end
    end
  end
  table.sort(data.names)
  for _, name in ipairs(data.names) do
    for ident in pairs(data.members[name]) do
      local set = data.by_ident[ident]
      if not set then set = {}; data.by_ident[ident] = set end
      set[name] = true
    end
  end
  return data
end

function M.save(data)
  local lines = {}
  for _, name in ipairs(data.names) do
    lines[#lines + 1] = "@collection\t" .. name
  end
  local names = {}
  for name in pairs(data.members or {}) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local idents = {}
    for ident, on in pairs(data.members[name]) do
      if on then idents[#idents + 1] = ident end
    end
    table.sort(idents)
    for _, ident in ipairs(idents) do
      lines[#lines + 1] = name .. "\t" .. ident
    end
  end
  return Config.write_lines(Config.collections_file, lines)
end

function M.names_for(data, ident)
  local out = {}
  local set = data.by_ident and data.by_ident[ident]
  if set then
    for name, on in pairs(set) do if on then out[#out + 1] = name end end
  end
  table.sort(out)
  return out
end

function M.members(data, name)
  local out = {}
  for ident, on in pairs((data.members and data.members[name]) or {}) do
    if on then out[#out + 1] = ident end
  end
  table.sort(out)
  return out
end

function M.create(name)
  name = clean_name(name)
  if name == "" then return false, "集合名称不能为空" end
  local data = M.load()
  if data.name_set[name] then return false, "集合已存在：" .. name end
  data.name_set[name] = true
  data.members[name] = {}
  data.names[#data.names + 1] = name
  table.sort(data.names)
  M.save(data)
  return true
end

function M.rename(old_name, new_name)
  old_name = clean_name(old_name)
  new_name = clean_name(new_name)
  if old_name == "" or new_name == "" then return false, "名称不能为空" end
  local data = M.load()
  if not data.name_set[old_name] then return false, "集合不存在：" .. old_name end
  if old_name == new_name then return true end
  if data.name_set[new_name] then return false, "集合已存在：" .. new_name end
  for i, name in ipairs(data.names) do
    if name == old_name then data.names[i] = new_name break end
  end
  data.members[new_name] = data.members[old_name]
  data.members[old_name] = nil
  data.name_set[new_name] = true
  data.name_set[old_name] = nil
  table.sort(data.names)
  M.save(data)
  return true
end

function M.delete(name)
  name = clean_name(name)
  local data = M.load()
  if not data.name_set[name] then return false, "集合不存在：" .. name end
  data.name_set[name] = nil
  data.members[name] = nil
  for i, n in ipairs(data.names) do
    if n == name then table.remove(data.names, i) break end
  end
  M.save(data)
  return true
end

function M.add(name, idents)
  name = clean_name(name)
  if name == "" then return false, "集合名称不能为空" end
  local data = M.load()
  if not data.name_set[name] then
    data.name_set[name] = true
    data.members[name] = {}
    data.names[#data.names + 1] = name
    table.sort(data.names)
  end
  local n = 0
  for _, ident in ipairs(idents or {}) do
    if ident and ident ~= "" and not data.members[name][ident] then
      data.members[name][ident] = true
      n = n + 1
    end
  end
  M.save(data)
  return true, n
end

function M.remove(name, idents)
  name = clean_name(name)
  local data = M.load()
  if not data.name_set[name] then return false, "集合不存在：" .. name end
  local n = 0
  for _, ident in ipairs(idents or {}) do
    if data.members[name][ident] then
      data.members[name][ident] = nil
      n = n + 1
    end
  end
  M.save(data)
  return true, n
end

function M.attach(plugins)
  local data = M.load()
  for _, p in ipairs(plugins or {}) do
    p.collections = M.names_for(data, p.ident)
  end
end

return M
