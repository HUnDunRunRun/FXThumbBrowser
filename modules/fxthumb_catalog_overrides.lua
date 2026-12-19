local M = {}

local TYPE_PREFIXES = {
  { "VST3i:", "VST3i" }, { "VST3:", "VST3" }, { "VST:", "VST" },
  { "AUi:", "AUi" }, { "AU:", "AU" }, { "CLAP:", "CLAP" },
  { "JS:", "JS" }, { "DXi:", "DXi" }, { "DX:", "DX" }, { "LV2:", "LV2" },
}

local function trim(s)
  return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function norm(s)
  if not s then return "" end
  return (tostring(s):lower():gsub("[^%w]", ""))
end

-- 手动覆盖历史上按 ident 保存（AU 与 VST3/VST 的 ident 不同）。
-- 同一个插件在不同格式下应共享同一个手动类型/用途，这里把 ident 解析成
-- "基础名 + 厂商" 后再匹配；新写入仍保留原 ident，保证旧覆盖兼容。
function M.key_parts(key)
  local k = trim(key)
  if k:find("/", 1, true) or k:find("\\", 1, true) then
    local base = k:gsub("\\", "/"):match("([^/]+)$") or k
    base = base:gsub("%.[%w]+$", "")
    return base, nil
  end
  local prefix, rest = k:match("^([^:]+):%s*(.+)$")
  if prefix then
    local p = prefix:gsub(":$", "")
    local is_format = false
    for _, entry in ipairs(TYPE_PREFIXES) do
      if p == entry[1]:gsub(":$", "") then is_format = true; break end
    end
    if is_format then
      local name, vendor = rest:match("^(.-)%s*%((.-)%)$")
      if name then return name, vendor end
      local v2, n2 = rest:match("^([^:]+):%s*(.+)$")
      if v2 and n2 then return n2, v2 end
      return rest, nil
    end
    local name, vendor = rest:match("^(.-)%s*%((.-)%)$")
    if name then return name, vendor end
    return rest, prefix
  end
  return k, nil
end

function M.key_matches(k, p)
  local kb, kv = M.key_parts(k)
  local base = norm(p.base or "")
  local vendor = norm(p.vendor or "")
  return base ~= "" and norm(kb) == base
    and (kv == nil or vendor == "" or norm(kv) == vendor)
end

function M.custom(map, p)
  local direct = map[p.ident]
  if direct ~= nil then return direct end
  for k, v in pairs(map) do
    if M.key_matches(k, p) then return v end
  end
  return nil
end

function M.clear_matches(map, p)
  map[p.ident] = nil
  local base = norm(p.base or "")
  if base == "" then return end
  for k in pairs(map) do
    if M.key_matches(k, p) then map[k] = nil end
  end
end

return M
