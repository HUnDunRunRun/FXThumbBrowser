-- Lightweight insertion usage statistics (count + last used) for quick filters
-- and the manage view. Missing or malformed lines are ignored.

local Config = require("fxthumb_config")

local M = {}

function M.load()
  local map = {}
  for _, line in ipairs(Config.read_lines(Config.usage_file)) do
    local ident, count, last = line:match("^([^\t]+)\t(%d+)\t(%d+)")
    if ident and ident ~= "" then
      map[ident] = { count = tonumber(count) or 0, last = tonumber(last) or 0 }
    end
  end
  return map
end

function M.save(map)
  local lines = {}
  for ident, rec in pairs(map) do
    if ident ~= "" and rec then
      lines[#lines + 1] = ident .. "\t" .. tostring(rec.count or 0) .. "\t" .. tostring(rec.last or 0)
    end
  end
  table.sort(lines)
  return Config.write_lines(Config.usage_file, lines)
end

function M.record(ident, now)
  if not ident or ident == "" then return end
  local map = M.load()
  local rec = map[ident] or { count = 0, last = 0 }
  rec.count = (tonumber(rec.count) or 0) + 1
  rec.last = tonumber(now) or os.time()
  map[ident] = rec
  M.save(map)
end

function M.stats(ident)
  local rec = M.load()[ident]
  return rec or { count = 0, last = 0 }
end

function M.clear()
  return Config.write_lines(Config.usage_file, {})
end

function M.counts(plugins)
  local map = M.load()
  local recent_total, frequent_total = 0, 0
  for _, p in ipairs(plugins or {}) do
    local rec = map[p.ident]
    if rec and rec.count > 0 then frequent_total = frequent_total + 1 end
    if rec and rec.last > 0 then recent_total = recent_total + 1 end
  end
  return recent_total, frequent_total
end

function M.recent_rank(plugins, limit)
  local map = M.load()
  local out = {}
  for _, p in ipairs(plugins or {}) do
    local rec = map[p.ident]
    if rec and rec.last > 0 then out[#out + 1] = { plugin = p, rec = rec } end
  end
  table.sort(out, function(a, b)
    if a.rec.last ~= b.rec.last then return a.rec.last > b.rec.last end
    if a.rec.count ~= b.rec.count then return a.rec.count > b.rec.count end
    return (a.plugin.name or "") < (b.plugin.name or "")
  end)
  if limit and #out > limit then
    for i = #out, limit + 1, -1 do out[i] = nil end
  end
  return out
end

function M.frequent_rank(plugins, limit)
  local map = M.load()
  local out = {}
  for _, p in ipairs(plugins or {}) do
    local rec = map[p.ident]
    if rec and rec.count > 0 then out[#out + 1] = { plugin = p, rec = rec } end
  end
  table.sort(out, function(a, b)
    if a.rec.count ~= b.rec.count then return a.rec.count > b.rec.count end
    if a.rec.last ~= b.rec.last then return a.rec.last > b.rec.last end
    return (a.plugin.name or "") < (b.plugin.name or "")
  end)
  if limit and #out > limit then
    for i = #out, limit + 1, -1 do out[i] = nil end
  end
  return out
end

return M
