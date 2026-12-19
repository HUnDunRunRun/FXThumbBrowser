local H = dofile("tests/helpers.lua")
H.setup_path()

reaper = {
  GetResourcePath = function() return H.resource_root("tasklock") end,
  RecursiveCreateDirectory = function() end,
}

local Config = require("fxthumb_config")
local TaskLock = require("fxthumb_tasklock")
math.randomseed(12345)

local path = Config.data_dir .. "/task.lock"

local ok, msg = TaskLock.acquire("capture", { now = 1000, pid = "111" })
assert(ok, "acquire capture: " .. tostring(msg))
local info = TaskLock.owner_info()
assert(info and info.task == "capture" and info.pid == "111", "lock fields")
assert(tonumber(info.started) == 1000 and tonumber(info.updated) == 1000, "lock times")

local ok2, msg2 = TaskLock.acquire("online", { now = 1001, pid = "222" })
assert(not ok2, "same-process second acquire must fail")
assert(tostring(msg2):find("后台任务", 1, true), "second acquire message")

assert(TaskLock.release(), "release")
assert(not TaskLock.owner_info(), "lock file removed")

-- Simulate a lock owned by another process.
local f = assert(io.open(path, "w"))
f:write("task=online\npid=999\nstarted=2000\nupdated=2000\ntoken=other\n")
f:close()
local ok3, msg3 = TaskLock.acquire("capture", { now = 2010, pid = "111" })
assert(not ok3 and tostring(msg3):find("online", 1, true), "foreign active lock must block")

local ok4 = TaskLock.acquire("capture", { now = 5000, pid = "111", ttl = 120 })
assert(ok4, "stale foreign lock is reclaimed")
info = TaskLock.owner_info()
assert(info and info.task == "capture" and info.token ~= "other", "fresh token after reclaim")

TaskLock.tick(5031)
info = TaskLock.owner_info()
assert(tonumber(info.updated) == 5031, "heartbeat updates lock")

assert(TaskLock.release(), "release after tick")
f = assert(io.open(path, "w"))
f:write("task=online\npid=999\nstarted=100\nupdated=100\ntoken=old\n")
f:close()
local stale = TaskLock.cleanup_stale(10000)
assert(stale == "online", "cleanup_stale returns task")
assert(not TaskLock.owner_info(), "stale lock removed")

print("TASK LOCK OK")
