-- Pure filtering/sorting view-model for the browser list. Catalog keeps its
-- public signatures; the UI and tests share this single source of truth.

local Config  = require("fxthumb_config")
local Catalog = require("fxthumb_catalog")
local Usage   = require("fxthumb_usage")
local Store   = require("fxthumb_store")

local M = {}
local hay_cache = setmetatable({}, { __mode = "k" })

function M.clear_cache()
  hay_cache = setmetatable({}, { __mode = "k" })
end

M.QUICK_FILTERS = { "all", "favorites", "recent", "frequent", "missing", "other" }
M.SORT_OPTIONS = { "name", "vendor", "type", "kind", "recent", "frequent" }

function M.split_terms(query)
  local norm = Config.search_norm(query)
  local terms = {}
  for token in norm:gmatch("%S+") do terms[#terms + 1] = token end
  return terms, norm
end

function M.haystack(p)
  local cached = hay_cache[p]
  if cached then return cached end
  local parts = {
    Catalog.display_name(p), p.alias, p.base, p.name, p.vendor,
    p.kind, p.type, p.ident,
  }
  for _, k in ipairs(p.kinds or {}) do parts[#parts + 1] = k end
  for _, u in ipairs(p.use_cases or {}) do parts[#parts + 1] = u end
  for _, member in ipairs(p.merge_members or {}) do
    parts[#parts + 1] = Catalog.display_name(member)
    parts[#parts + 1] = member.alias
    parts[#parts + 1] = member.base
    parts[#parts + 1] = member.vendor
    parts[#parts + 1] = member.kind
    parts[#parts + 1] = member.type
    for _, k in ipairs(member.kinds or {}) do parts[#parts + 1] = k end
    for _, u in ipairs(member.use_cases or {}) do parts[#parts + 1] = u end
  end
  local hay = Config.search_norm(table.concat(parts, " "))
  hay_cache[p] = hay
  return hay
end

function M.matches_terms(hay, terms)
  for _, term in ipairs(terms) do
    if term ~= "" and not hay:find(term, 1, true) then return false end
  end
  return true
end

function M.matches(p, filters, terms, usage_map)
  filters = filters or {}
  if p.merged_into and not filters.show_merged then return false end
  local quick = filters.quick_filter or "all"
  local members = { p }
  for _, m in ipairs(p.merge_members or {}) do members[#members + 1] = m end
  local function any(fn)
    for _, m in ipairs(members) do if fn(m) then return true end end
    return false
  end
  local function recent_of(m)
    local rec = usage_map and usage_map[m.ident]
    return rec and rec.last or 0
  end
  local function frequent_of(m)
    local rec = usage_map and usage_map[m.ident]
    return rec and rec.count or 0
  end
  if quick == "favorites" and not any(function(m) return m.favorite end) then return false end
  if quick == "recent" and not any(function(m) return recent_of(m) > 0 end) then return false end
  if quick == "frequent" and not any(function(m) return frequent_of(m) > 0 end) then return false end
  if quick == "missing" and not any(function(m) return not Store.thumb_exists(m) end) then return false end
  if quick == "other" and not any(function(m) return Catalog.kind_matches(m, "Other") end) then return false end
  if filters.favorites_only and not any(function(m) return m.favorite end) then return false end
  if filters.type_filter and filters.type_filter ~= "All"
     and not any(function(m) return m.type == filters.type_filter end) then return false end
  if not any(function(m) return Catalog.kind_matches(m, filters.kind_filter or "All") end) then return false end
  if not any(function(m) return Catalog.use_case_matches(m, filters.use_case_filter or "All") end) then return false end
  if filters.vendor_filter and filters.vendor_filter ~= "All"
     and not any(function(m) return (m.vendor or "") == filters.vendor_filter end) then
    return false
  end
  if filters.collection_filter and filters.collection_filter ~= "All" then
    local hit = any(function(m)
      for _, id in ipairs(m.collections or {}) do
        if id == filters.collection_filter then return true end
      end
      return false
    end)
    if not hit then return false end
  end
  if filters.tag_filter and filters.tag_filter ~= "" then
    local want = Config.search_norm(filters.tag_filter)
    local hit = any(function(m)
      for _, tag in ipairs(m.tags or {}) do
        if Config.search_norm(tag) == want then return true end
      end
      return false
    end)
    if not hit then return false end
  end
  if filters.skip_filter == "hide" and any(function(m) return m.skipped end) then return false end
  if filters.skip_filter == "only" and not any(function(m) return m.skipped end) then return false end
  if filters.thumb_filter == "missing"
     and not any(function(m) return not Store.thumb_exists(m) end) then return false end
  if #terms > 0 and not M.matches_terms(M.haystack(p), terms) then return false end
  return true
end

local function rec_of(usage_map, p)
  local best = { count = 0, last = 0 }
  local function consider(m)
    local rec = usage_map and usage_map[m.ident]
    if rec then
      if (rec.count or 0) > (best.count or 0) then best.count = rec.count or 0 end
      if (rec.last or 0) > (best.last or 0) then best.last = rec.last or 0 end
    end
  end
  consider(p)
  for _, m in ipairs(p.merge_members or {}) do consider(m) end
  return best
end

function M.sort_list(list, filters, usage_map)
  filters = filters or {}
  local quick = filters.quick_filter or "all"
  local sort_by = filters.sort_by or "name"
  if quick == "recent" then sort_by = "recent" end
  if quick == "frequent" then sort_by = "frequent" end
  local group_by = filters.group_by or "none"

  local function name_of(p) return (Catalog.display_name(p) or ""):lower() end
  table.sort(list, function(a, b)
    if group_by ~= "none" then
      local ga = Catalog.group_key(a, group_by) or ""
      local gb = Catalog.group_key(b, group_by) or ""
      if ga ~= gb then return ga < gb end
    end
    if sort_by == "recent" or sort_by == "frequent" then
      local ra, rb = rec_of(usage_map, a), rec_of(usage_map, b)
      if sort_by == "recent" then
        if (ra.last or 0) ~= (rb.last or 0) then return (ra.last or 0) > (rb.last or 0) end
        if (ra.count or 0) ~= (rb.count or 0) then return (ra.count or 0) > (rb.count or 0) end
      else
        if (ra.count or 0) ~= (rb.count or 0) then return (ra.count or 0) > (rb.count or 0) end
        if (ra.last or 0) ~= (rb.last or 0) then return (ra.last or 0) > (rb.last or 0) end
      end
      return name_of(a) < name_of(b)
    end
    if sort_by == "vendor" then
      local va, vb = (a.vendor or ""):lower(), (b.vendor or ""):lower()
      if va ~= vb then return va < vb end
    elseif sort_by == "type" then
      local ta, tb = (a.type or ""):lower(), (b.type or ""):lower()
      if ta ~= tb then return ta < tb end
    elseif sort_by == "kind" then
      local ka, kb = (a.kind or ""):lower(), (b.kind or ""):lower()
      if ka ~= kb then return ka < kb end
    end
    return name_of(a) < name_of(b)
  end)
  return list
end

function M.filter(plugins, filters, usage_map)
  filters = filters or {}
  local terms = M.split_terms(filters.search or "")
  usage_map = usage_map or Usage.load()
  local out = {}
  for _, p in ipairs(plugins or {}) do
    if M.matches(p, filters, terms, usage_map) then out[#out + 1] = p end
  end
  return M.sort_list(out, filters, usage_map)
end

return M
