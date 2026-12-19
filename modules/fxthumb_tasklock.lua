-- Cross-script background task lock (data/task.lock).
-- One capture/online/import task at a time; the owner heartbeat lets stale
-- locks from a crashed REAPER instance be reclaimed automatically.

local Config = require("fxthumb_config")

local M = {}

M.TTL = 120
M.RENEW = 30

local current = nil

local function shell_quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

function M.path()
  return Config.data_dir .. "/task.lock"
end

local function read_info(path)
  local f = io.open(path, "r")
  if not f then return nil, "" end
  local raw = f:read("*a") or ""
  f:close()
  local info = { raw = raw }
  for line in raw:gmatch("[^\r\n]+") do
    local k, v = line:match("^([%w_]+)=(.*)$")
    if k then info[k] = v end
  end
  if not info.task or not info.token then return nil, raw end
  return info, raw
end

local function process_id()
  local f = io.popen("sh -c 'echo $PPID' 2>/dev/null")
  if not f then return "0" end
  local pid = f:read("*l")
  f:close()
  return (pid and pid:match("%d+")) or "0"
end

local function serialize(task, token, started, updated, pid)
  return table.concat({
    "task=" .. tostring(task),
    "pid=" .. tostring(pid),
    "started=" .. tostring(started),
    "updated=" .. tostring(updated),
    "token=" .. tostring(token),
  }, "\n") .. "\n"
end

local function write_owner(path, task, token, started, updated, pid)
  return Config.write_text(path, serialize(task, token, started, updated, pid))
end

-- Prefer shell noclobber (set -C) to avoid a read-then-write race. Fall back
-- to a plain check/create on shells that do not support it.
local function create_exclusive(path, content)
  os.execute("mkdir -p " .. shell_quote(Config.data_dir) .. " 2>/dev/null")
  local cmd = "(set -C; printf '%s' " .. shell_quote(content) .. " > " .. shell_quote(path) .. ") 2>/dev/null"
  local ok = os.execute(cmd)
  if ok == true or ok == 0 then
    local created = io.open(path, "r")
    if created then created:close(); return true end
  end
  local probe = io.open(path, "r")
  if probe then probe:close(); return false end
  local f = io.open(path, "w")
  if not f then return false end
  f:write(content)
  f:close()
  return true
end

local function new_token(now)
  return tostring(now) .. "-" .. tostring(math.random(100000, 999999))
end

function M.acquire(task, opts)
  opts = opts or {}
  local now = opts.now or os.time()
  local ttl = opts.ttl or M.TTL
  local path = opts.path or M.path()
  if current and current.path == path then
    return false, "当前脚本已有后台任务：" .. tostring(current.task)
  end
  local info, raw = read_info(path)
  if info then
    local updated = tonumber(info.updated or info.started) or 0
    if now - updated <= ttl then
      return false, string.format("已有后台任务在运行：%s（pid %s）",
        tostring(info.task or "unknown"), tostring(info.pid or "?"))
    end
    os.remove(path)
  elseif raw and raw ~= "" then
    -- A truncated/unknown lock is not usable; reclaim it.
    os.remove(path)
  end
  local token = new_token(now)
  local pid = opts.pid or process_id()
  local content = serialize(task, token, now, now, pid)
  if not create_exclusive(path, content) then
    return false, "任务锁被其他任务占用：" .. path
  end
  local verify = read_info(path)
  if not verify or verify.token ~= token then
    return false, "任务锁竞争失败，请稍后重试"
  end
  current = {
    path = path, task = task, token = token, pid = pid,
    started = now, updated = now,
  }
  return true
end

function M.release()
  if not current then return false end
  local info = read_info(current.path)
  if not info or info.token == current.token then
    os.remove(current.path)
  end
  current = nil
  return true
end

function M.current()
  return current and { task = current.task, token = current.token, started = current.started } or nil
end

function M.owner_info(path)
  local info = read_info(path or M.path())
  return info
end

function M.tick(now)
  if not current then return end
  now = now or os.time()
  if now - current.updated < M.RENEW then return end
  local info = read_info(current.path)
  if info and info.token == current.token then
    current.updated = now
    write_owner(current.path, current.task, current.token, current.started, now, current.pid)
  end
end

function M.cleanup_stale(now)
  local path = M.path()
  local info, raw = read_info(path)
  if not info then
    if raw and raw ~= "" and not current then os.remove(path) end
    return nil
  end
  now = now or os.time()
  local updated = tonumber(info.updated or info.started) or 0
  if now - updated > M.TTL then
    if not (current and current.token == info.token) then
      os.remove(path)
      return info.task
    end
  end
  return nil
end

return M
