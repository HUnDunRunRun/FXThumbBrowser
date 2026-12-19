local M = {}

local Config = require("fxthumb_config")

local cache = {}
local order = {}
local external_map = nil
local exists_cache = {}
local missing_cache = {}
local image_missing_cache = {}
local image_sizes = {}
local MAX_TEXTURES = 150
local MISSING_TTL = 2.0
local IMAGE_MISSING_TTL = 1.0

local function now_seconds()
  if reaper.time_precise then return reaper.time_precise() end
  if reaper.ImGui_GetTime then return reaper.ImGui_GetTime() end
  return os.clock()
end

local function destroy_image(ctx, img)
  if not img then return end
  if reaper.ImGui_Detach then pcall(reaper.ImGui_Detach, ctx, img) end
  if reaper.ImGui_DestroyImage then pcall(reaper.ImGui_DestroyImage, img) end
  image_sizes[img] = nil
end

function M.invalidate(ident)
  exists_cache[ident] = nil
  missing_cache[ident] = nil
  image_missing_cache[ident] = nil
  local entry = cache[ident]
  if entry then
    if entry.ctx and entry.image then destroy_image(entry.ctx, entry.image) end
    cache[ident] = nil
    for i, v in ipairs(order) do
      if v == ident then table.remove(order, i) break end
    end
  end
end

local function touch(ident)
  for i, v in ipairs(order) do
    if v == ident then table.remove(order, i) break end
  end
  order[#order + 1] = ident
end

function M.get_image(ctx, plugin)
  if not reaper.ImGui_CreateImage then return nil end
  local ident = plugin.ident
  local entry = cache[ident]
  if entry then
    touch(ident)
    return entry.image
  end
  local failed_until = image_missing_cache[ident]
  if failed_until and now_seconds() < failed_until then return nil end

  local path = nil
  if plugin.thumb_override then
    local f = io.open(plugin.thumb_override, "rb")
    if f then f:close(); path = plugin.thumb_override end
  end
  if not path then
    local local_path = M.thumb_path(plugin)
    local f = io.open(local_path, "rb")
    if f then f:close(); path = local_path end
  end
  if not path then
    local ext = M.find_external(plugin)
    if ext then path = ext end
  end
  if not path then
    image_missing_cache[ident] = now_seconds() + IMAGE_MISSING_TTL
    return nil
  end
  image_missing_cache[ident] = nil

  local img = reaper.ImGui_CreateImage(path)
  if not img then
    image_missing_cache[ident] = now_seconds() + IMAGE_MISSING_TTL
    return nil
  end
  if reaper.ImGui_Attach then pcall(reaper.ImGui_Attach, ctx, img) end

  cache[ident] = { image = img, ctx = ctx, path = path }
  touch(ident)

  while #order > MAX_TEXTURES do
    local victim = table.remove(order, 1)
    local old = cache[victim]
    if old then
      if old.ctx and old.image then destroy_image(old.ctx, old.image) end
      cache[victim] = nil
    end
  end
  return img
end

function M.image_size(img)
  local cached = image_sizes[img]
  if cached then return cached[1], cached[2] end
  if not img or not reaper.ImGui_Image_GetSize then return 240, 148 end
  local ok, w, h = pcall(reaper.ImGui_Image_GetSize, img)
  if not ok or not w or w <= 0 then return 240, 148 end
  image_sizes[img] = { w, h }
  return w, h
end

function M.thumb_path(plugin)
  return Config.thumb_path(plugin.ident)
end

function M.thumb_exists(plugin, fresh)
  local ident = plugin.ident
  local hit = exists_cache[ident]
  if hit then return true end
  if not fresh then
    local missing_until = missing_cache[ident]
    if missing_until and now_seconds() < missing_until then return false end
  end
  local exists = false
  if plugin.thumb_override then
    local f = io.open(plugin.thumb_override, "rb")
    if f then f:close() exists = true end
  end
  if not exists then
    local f = io.open(M.thumb_path(plugin), "rb")
    if f then f:close() exists = true end
  end
  if not exists and reaper.EnumerateFiles then
    exists = M.find_external(plugin) ~= nil
  end
  if exists then
    exists_cache[ident] = true
    missing_cache[ident] = nil
  else
    missing_cache[ident] = now_seconds() + MISSING_TTL
  end
  return exists
end

function M.clear_thumb(plugin)
  local p = M.thumb_path(plugin)
  local f = io.open(p, "r")
  if f then f:close() os.remove(p) end
  M.invalidate(plugin.ident)
end

local function scan_external()
  external_map = {}
  if not reaper.EnumerateFiles then return end
  local dirs = Config.read_lines(Config.external_file)
  if #dirs == 0 then
    dirs = Config.default_external_dirs()
    Config.write_lines(Config.external_file, dirs)
  end
  for _, dir in ipairs(dirs) do
    local idx = 0
    while true do
      local fn = reaper.EnumerateFiles(dir, idx)
      if not fn then break end
      idx = idx + 1
      local low = fn:lower()
      if low:match("%.png$") or low:match("%.jpg$") or low:match("%.jpeg$") then
        local key = Config.clean_name(fn:match("^(.+)%.%w+$") or fn)
        if not external_map[key] then external_map[key] = dir .. "/" .. fn end
      end
    end
  end
end

function M.find_external(plugin)
  if not external_map then scan_external() end
  if not external_map then return nil end
  local alias = plugin.alias or ""
  local key = Config.clean_name(alias ~= "" and alias or (plugin.base or plugin.name))
  return external_map[key] or external_map[Config.clean_name(plugin.base)]
end

function M.rebuild_external_index()
  external_map = nil
  exists_cache = {}
  missing_cache = {}
  scan_external()
end

return M
