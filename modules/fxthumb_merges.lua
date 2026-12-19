-- Merged duplicate groups, one group per TSV line:
--   group_id<TAB>ident1<TAB>ident2...
-- The first available member is shown as the representative; the remaining
-- members are hidden from the list until the user unmerges the group.

local Config = require("fxthumb_config")

local M = {}

-- Representative format priority. AU wins over VST3, followed by the
-- remaining host formats; within a family the non-instrument form wins.
M.FORMAT_PRIORITY = {
  AU = 1,
  AUi = 2,
  VST3 = 3,
  VST3i = 4,
  VSTi = 5,
  VST = 6,
  CLAP = 7,
  JS = 8,
}
local OTHER_FORMAT_PRIORITY = 9

local function format_rank(p)
  return M.FORMAT_PRIORITY[p and p.type or ""] or OTHER_FORMAT_PRIORITY
end

local function sort_by_format(list, order_of)
  table.sort(list, function(a, b)
    local ra, rb = format_rank(a), format_rank(b)
    if ra ~= rb then return ra < rb end
    local ia, ib = order_of[a] or 0, order_of[b] or 0
    if ia ~= ib then return ia < ib end
    return tostring(a.ident or "") < tostring(b.ident or "")
  end)
end

function M.load()
  local groups = {}
  for _, line in ipairs(Config.read_lines(Config.merges_file)) do
    local id, rest = line:match("^([^\t]+)\t(.+)$")
    if id and rest then
      local members = {}
      for ident in rest:gmatch("[^\t]+") do
        if ident ~= "" then members[#members + 1] = ident end
      end
      if #members >= 2 then groups[#groups + 1] = { id = id, members = members } end
    end
  end
  return groups
end

function M.save(groups)
  local lines = {}
  for _, group in ipairs(groups or {}) do
    if group.id and group.members and #group.members >= 2 then
      lines[#lines + 1] = group.id .. "\t" .. table.concat(group.members, "\t")
    end
  end
  return Config.write_lines(Config.merges_file, lines)
end

function M.merge(idents)
  local unique, seen = {}, {}
  for _, ident in ipairs(idents or {}) do
    if ident and ident ~= "" and not seen[ident] then
      seen[ident] = true
      unique[#unique + 1] = ident
    end
  end
  if #unique < 2 then return nil, "至少选择两个插件才能合并" end
  local groups = M.load()
  -- Remove merged members from their previous groups.
  for i = #groups, 1, -1 do
    local kept = {}
    for _, ident in ipairs(groups[i].members) do
      if not seen[ident] then kept[#kept + 1] = ident end
    end
    if #kept >= 2 then groups[i].members = kept else table.remove(groups, i) end
  end
  table.sort(unique)
  local id = Config.hash(table.concat(unique, "|"))
  for _, group in ipairs(groups) do
    if group.id == id then return group end
  end
  local group = { id = id, members = unique }
  groups[#groups + 1] = group
  M.save(groups)
  return group
end

function M.unmerge(ident)
  local groups = M.load()
  for i, group in ipairs(groups) do
    for _, member in ipairs(group.members) do
      if member == ident then
        table.remove(groups, i)
        M.save(groups)
        return group
      end
    end
  end
  return nil, "该插件不在合并组中"
end

function M.group_for(ident)
  for _, group in ipairs(M.load()) do
    for _, member in ipairs(group.members) do
      if member == ident then return group end
    end
  end
  return nil
end

function M.apply(plugins)
  local by_ident = {}
  local order_of = {}
  for i, p in ipairs(plugins or {}) do
    by_ident[p.ident] = p
    order_of[p] = i
    p.merge_group = nil
    p.merge_members = nil
    p.merged_into = nil
  end
  for _, group in ipairs(M.load()) do
    local found = {}
    for _, ident in ipairs(group.members) do
      local p = by_ident[ident]
      if p then found[#found + 1] = p end
    end
    if #found >= 2 then
      sort_by_format(found, order_of)
      local rep = found[1]
      rep.merge_group = group.id
      rep.merge_members = {}
      for i = 2, #found do
        rep.merge_members[#rep.merge_members + 1] = found[i]
        found[i].merged_into = rep.ident
      end
    end
  end
  -- 自动合并同一插件的多种格式（可用 merge_formats=0 关闭）。
  if Config.get_ext("merge_formats", "1") == "1" then
    local buckets, keys = {}, {}
    for _, p in ipairs(plugins or {}) do
      if not p.merged_into and not p.merge_group then
        local key = Config.clean_name(p.base or "")
        if key ~= "" then
          if not buckets[key] then
            buckets[key] = {}
            keys[#keys + 1] = key
          end
          buckets[key][#buckets[key] + 1] = p
        end
      end
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
      local members = buckets[key]
      if #members >= 2 then
        sort_by_format(members, order_of)
        local rep = members[1]
        rep.merge_group = "auto:" .. key
        rep.merge_members = {}
        for i = 2, #members do
          rep.merge_members[#rep.merge_members + 1] = members[i]
          members[i].merged_into = rep.ident
        end
      end
    end
  end
end

return M
