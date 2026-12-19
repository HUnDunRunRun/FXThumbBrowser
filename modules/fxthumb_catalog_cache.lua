local M = {}

local Config = require("fxthumb_config")

local function encode_list(list)
  return table.concat(list or {}, ",")
end

local function decode_list(s)
  local out = {}
  for part in tostring(s or ""):gmatch("[^,]+") do
    if part ~= "" then out[#out + 1] = part end
  end
  return out
end

local function split_tabs(s)
  local out = {}
  for part in (tostring(s or "") .. "\t"):gmatch("(.-)\t") do out[#out + 1] = part end
  return out
end

-- 新版联网缓存：key -> v4<tab>kind<tab>kinds<tab>use_cases<tab>confidence<tab>provider<tab>url<tab>checked_at
-- v3 及更早的在线结果来自未清洗的 HTML / 低质量匹配，升级到 v4 时统一失效，
-- 需要时重新点击"联网识别类型"重算，避免旧的 MetricAB/Channel Strip 误判继续污染。
local ONLINE_CACHE_VERSION = "v4"

function M.load_online_kinds(valid_kind)
  local map = Config.load_map(Config.online_classes_file)
  local out = {}
  for k, v in pairs(map) do
    local f = split_tabs(v)
    if f[1] == ONLINE_CACHE_VERSION and valid_kind(f[2]) then
      local kinds = decode_list(f[3])
      if #kinds == 0 then kinds = { f[2] } end
      out[k] = {
        kind = f[2],
        kinds = kinds,
        use_cases = decode_list(f[4]),
        confidence = tonumber(f[5]) or 0.5,
        source = f[6] or "",
        provider = f[6] or "",
        url = f[7] or "",
        checked_at = f[8] or "",
      }
    end
  end
  return out
end

function M.store_online_result(key, kind, source, meta, valid_kind, contains)
  if not key or key == "" or not valid_kind(kind) or kind == "Other" then return false end
  meta = meta or {}
  if (tonumber(meta.confidence) or 0) < 0.45 then return false end
  local kinds = meta.kinds or { kind }
  if not contains(kinds, kind) then
    local copy = { kind }
    for _, k in ipairs(kinds) do if k ~= kind then copy[#copy + 1] = k end end
    kinds = copy
  end
  local value = table.concat({
    ONLINE_CACHE_VERSION, kind, encode_list(kinds), encode_list(meta.use_cases),
    string.format("%.2f", tonumber(meta.confidence) or 0.5),
    tostring(meta.provider or source or ""),
    tostring(meta.url or source or ""),
    tostring(meta.checked_at or os.date("%Y-%m-%d %H:%M:%S")),
  }, "\t")
  local map = Config.load_map(Config.online_classes_file)
  map[key] = value
  return Config.save_map(Config.online_classes_file, map)
end

return M
