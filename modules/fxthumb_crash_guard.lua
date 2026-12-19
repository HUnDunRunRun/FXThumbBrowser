-- 崩溃隔离：记录在插件加载/初始化阶段导致 REAPER 进程终止的插件。
-- 这类崩溃无法在 Lua 中捕获（例如 VST3 createInstance 内 abort），
-- 因此采用“加载前写 inflight、重启后隔离”的策略，避免再次加载。
local M = {}

local Config = require("fxthumb_config")
local MANUAL_PREFIX = "手动隔离"
local entries_cache = nil
local builtin_off_cache = nil

local function norm(s)
  return (tostring(s or ""):lower():gsub("[^%w]", ""))
end

M.BUILTIN = {
  {
    label = "En-Space control",
    ident_pattern = "enspacecontrol",
    name_pattern = "enspacecontrol",
    reason = "VST3 初始化时插件内部 abort，导致 REAPER SIGABRT",
  },
  {
    label = "L-ISA Group Control",
    ident_pattern = "lisagroupcontrol",
    name_pattern = "lisagroupcontrol",
    reason = "控制类插件加载阶段曾导致 REAPER 崩溃",
  },
  {
    label = "L-ISA Source Control",
    ident_pattern = "lisasourcecontrol",
    name_pattern = "lisasourcecontrol",
    reason = "控制类插件加载阶段曾导致 REAPER 崩溃",
  },
  {
    label = "TBTECH Cenozoix Compressor (VST2)",
    ident_pattern = "cenozoixcompressor",
    name_pattern = "",
    format = "VST",
    reason = "VST2 版本在插件初始化阶段 abort，VST3 版本正常",
  },
}

local function plugin_keys(p)
  local ident = norm(p and p.ident)
  local name = norm(p and (p.base or p.name))
  local full = norm(p and p.name)
  return ident, name, full
end

local function builtin_disabled(item)
  if not builtin_off_cache then
    builtin_off_cache = Config.load_set(Config.crash_builtin_off_file)
  end
  return builtin_off_cache[norm(item.label)] == true
end

local function match_builtin_raw(p)
  local ident, name, full = plugin_keys(p)
  local fmt = norm(p and (p.type or tostring(p.name or ""):match("^%s*([^:]+):")))
  for _, item in ipairs(M.BUILTIN) do
    if not item.format or fmt == norm(item.format) then
      local ip = norm(item.ident_pattern)
      local np = norm(item.name_pattern)
      if (ip ~= "" and (ident:find(ip, 1, true) or name:find(ip, 1, true)))
        or (np ~= "" and (name == np or full == np)) then
        return item
      end
    end
  end
  return nil
end

local function matches_builtin(p)
  local item = match_builtin_raw(p)
  if item and not builtin_disabled(item) then return item end
  return nil
end

local function load_entries(force)
  if entries_cache and not force then return entries_cache end
  local map = {}
  for _, line in ipairs(Config.read_lines(Config.crash_quarantine_file)) do
    local ident, name, ts, reason = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t?(.*)$")
    if ident and ident ~= "" then
      reason = reason or ""
      map[ident] = {
        ident = ident, name = name or "", timestamp = ts or "", reason = reason,
        manual = reason:sub(1, #MANUAL_PREFIX) == MANUAL_PREFIX,
      }
    end
  end
  entries_cache = map
  return map
end

local function save_entries(map)
  local lines = {}
  for _, entry in pairs(map) do
    lines[#lines + 1] = table.concat({
      entry.ident or "", entry.name or "", entry.timestamp or "", entry.reason or "",
  }, "\t")
  end
  table.sort(lines)
  entries_cache = map
  return Config.write_lines(Config.crash_quarantine_file, lines)
end

function M.reload()
  entries_cache = nil
  builtin_off_cache = nil
end

function M.reason(p)
  local builtin = matches_builtin(p)
  if builtin then return builtin.reason, builtin.label, false end
  local map = load_entries()
  local ident, name, full = plugin_keys(p)
  for _, entry in pairs(map) do
    local eid = norm(entry.ident)
    local ename = norm(entry.name)
    if (ident ~= "" and eid == ident)
      or (name ~= "" and ename == name)
      or (full ~= "" and ename == full) then
      return entry.reason ~= "" and entry.reason or "插件加载时曾导致 REAPER 崩溃",
        entry.name, entry.manual == true
    end
  end
  return nil
end

function M.is_quarantined(p)
  return M.reason(p) ~= nil
end

function M.refresh(p)
  if not p then return false end
  local reason, label, manual = M.reason(p)
  p.quarantined = reason ~= nil
  p.quarantine_reason = reason or ""
  p.quarantine_label = label or ""
  p.quarantine_manual = manual == true
  return p.quarantined
end

function M.add(p, reason)
  if not p then return false end
  local map = load_entries()
  local ident = tostring(p.ident or p.name or "")
  if ident == "" then return false end
  map[ident] = {
    ident = ident,
    name = tostring(p.name or p.base or ""),
    timestamp = os.date("%Y-%m-%d %H:%M:%S"),
    reason = tostring(reason or "插件加载时曾导致 REAPER 崩溃"),
    manual = tostring(reason or ""):sub(1, #MANUAL_PREFIX) == MANUAL_PREFIX,
  }
  save_entries(map)
  p.quarantined = true
  p.quarantine_reason = map[ident].reason
  p.quarantine_label = map[ident].name
  p.quarantine_manual = map[ident].manual
  return true
end

function M.remove(p)
  if not p then return false end
  local map = load_entries()
  local changed = false
  local ident, name, full = plugin_keys(p)
  for key, entry in pairs(map) do
    local eid, ename = norm(entry.ident), norm(entry.name)
    if (ident ~= "" and eid == ident)
      or (name ~= "" and ename == name)
      or (full ~= "" and ename == full) then
      map[key] = nil
      changed = true
    end
  end
  local builtin = match_builtin_raw(p)
  if builtin then
    if not builtin_off_cache then
      builtin_off_cache = Config.load_set(Config.crash_builtin_off_file)
    end
    local off = builtin_off_cache
    local key = norm(builtin.label)
    if not off[key] then
      off[key] = true
      Config.save_set(Config.crash_builtin_off_file, off)
      changed = true
    end
  end
  if changed then save_entries(map) end
  p.quarantined = false
  p.quarantine_reason = ""
  p.quarantine_label = ""
  p.quarantine_manual = false
  return changed
end

function M.entries()
  local map = load_entries()
  local out = {}
  local seen = {}
  for _, entry in pairs(map) do
    entry.manual = entry.manual == true
    out[#out + 1] = entry
    seen[norm(entry.ident)] = true
    seen[norm(entry.name)] = true
  end
  -- 内置隔离不会写入 crash_quarantine.txt，但设置页需要显示并允许解除，
  -- 否则界面会提示“已隔离”而设置页却是空列表。
  for _, item in ipairs(M.BUILTIN) do
    local key = norm(item.label)
    local duplicate = seen[key]
    if not duplicate then
      local ip, np = norm(item.ident_pattern), norm(item.name_pattern)
      for _, entry in pairs(map) do
        local e = { ident = entry.ident, name = entry.name, base = entry.name,
          type = tostring(entry.name or ""):match("^%s*([^:]+):") }
        local ident, name, full = plugin_keys(e)
        local fmt = norm(e.type)
        if (not item.format or fmt == norm(item.format))
          and ((ip ~= "" and (ident:find(ip, 1, true) or name:find(ip, 1, true)))
            or (np ~= "" and (name == np or full == np))) then
            duplicate = true
            break
        end
      end
    end
    if not builtin_disabled(item) and not duplicate then
      out[#out + 1] = {
        ident = "builtin:" .. key,
        name = item.label,
        timestamp = "",
        reason = item.reason,
        builtin = true,
      }
    end
  end
  table.sort(out, function(a, b)
    return tostring(a.builtin and a.name or a.ident) < tostring(b.builtin and b.name or b.ident)
  end)
  return out
end

return M
