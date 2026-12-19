local script_file = debug.getinfo(1, "S").source:gsub("^@", "")
local script_dir = script_file:match("^(.*)[/\\][^/\\]+$") or reaper.GetResourcePath() .. "/Scripts"

package.path = script_dir .. "/modules/?.lua;" .. script_dir .. "/?.lua;" .. package.path

local Config  = require("fxthumb_config")
local Catalog = require("fxthumb_catalog")
local Store   = require("fxthumb_store")
local Capture = require("fxthumb_capture")
local Theme   = require("fxthumb_theme")
local UI      = require("fxthumb_ui")
local Online  = require("fxthumb_online")
local Window  = require("fxthumb_window")
local TaskLock = require("fxthumb_tasklock")
local View    = require("fxthumb_view")
local Usage   = require("fxthumb_usage")
local Merges  = require("fxthumb_merges")
local I18n    = require("fxthumb_i18n")

if not reaper.APIExists("ImGui_CreateContext") then
  reaper.ShowMessageBox("缺少 ReaImGui。请先用 ReaPack 安装 ReaImGui 扩展。", "FX Thumb Browser", 0)
  return
end

Config.ensure_dirs()
TaskLock.cleanup_stale()

local ctx = reaper.ImGui_CreateContext("FX Thumb Browser")
Theme.init_fonts()
Theme.scale = tonumber(Config.get_ext("font_scale", "1")) or 1
Theme.load_skin()
I18n.set(Config.get_ext("language", "zh"))
I18n.install()
local S = {
  plugins = {},
  visible = {},
  search = Config.get_ext("search", ""),
  type_filter = Config.get_ext("type_filter", "All"),
  kind_filter = Config.get_ext("kind_filter", "All"),
  use_case_filter = Config.get_ext("use_case_filter", "All"),
  vendor_filter = Config.get_ext("vendor_filter", "All"),
  group_by = Config.get_ext("group_by", "none"),
  favorites_only = Config.get_ext("favorites_only", "0") == "1",
  quick_filter = Config.get_ext("quick_filter", "all"),
  collection_filter = Config.get_ext("collection_filter", "All"),
  tag_filter = Config.get_ext("tag_filter", ""),
  sort_by = Config.get_ext("sort_by", "name"),
  browse_mode = Config.get_ext("browse_mode", "browse"),
  sidebar_mode = Config.get_ext("sidebar_mode", "all"),
  target_track = Config.get_ext("target_track", "selected"),
  skip_filter = Config.get_ext("skip_filter", "all"),
  thumb_filter = Config.get_ext("thumb_filter", "all"),
  show_merged = Config.get_ext("show_merged", "0") == "1",
  merge_formats = Config.get_ext("merge_formats", "1") ~= "0",
  sidebar_collapsed = Config.get_ext("sidebar_collapsed", "0") == "1",
  tooltip_enabled = Config.get_ext("tooltip_enabled", "1") ~= "0",
  tooltip_delay = tonumber(Config.get_ext("tooltip_delay", "0.30")) or 0.30,
  online_enabled = Config.get_ext("online_enabled", "1") ~= "0",
  language = I18n.lang,
  font_scale = tonumber(Config.get_ext("font_scale", "1")) or 1,
  skin = Theme.current,
  focus_index = 1,
  keyboard_focus = false,
  kind_open = Config.get_ext("kind_open", "1") ~= "0",
  use_case_open = Config.get_ext("use_case_open", "1") ~= "0",
  vendor_open = Config.get_ext("vendor_open", "1") ~= "0",
  quick_access_open = Config.get_ext("quick_access_open", "0") == "1",
  vendor_search = "",
  vendor_filter_search = "",
  cols = math.max(3, math.min(4, tonumber(Config.get_ext("cols", "4")) or 4)),
  message = "",
  data_version = 0,
  rescan = true,
  refilter = false,
  search_pending = false,
  search_at = nil,
  hover_plugin = nil,
  alias_target = nil,
  alias_buf = "",
  open_alias_popup = false,
  selected = {},
  open_tags_popup = false,
  tags_target = nil,
  tags_batch = false,
  tag_buf = "",
  open_collection_popup = false,
  collection_new = "",
  collection_rename_from = "",
  collection_rename_buf = "",
  open_command_palette = false,
  command_query = "",
  focus_search = false,
  dataio_dir = nil,
  import_confirm = false,
  undo_stack = {},
}

-- 兼容旧版本：旧筛选状态里的 Guitar / Bass / Mastering / Mixing 属于使用场景。
if Catalog.LEGACY_USE_CASE[S.kind_filter] then
  S.use_case_filter = Catalog.LEGACY_USE_CASE[S.kind_filter]
  S.kind_filter = "All"
end
if S.kind_filter ~= "All" and not Catalog.valid_kind(S.kind_filter) then S.kind_filter = "All" end
if S.use_case_filter ~= "All" and not Catalog.valid_use_case(S.use_case_filter) then S.use_case_filter = "All" end
if not ({ all = true, favorites = true, recent = true, frequent = true,
  missing = true, other = true })[S.quick_filter] then
  S.quick_filter = "all"
end
if not ({ name = true, vendor = true, type = true, kind = true, recent = true, frequent = true })[S.sort_by] then
  S.sort_by = "name"
end
if S.language ~= "en" then S.language = "zh" end
if S.browse_mode ~= "manage" then S.browse_mode = "browse" end
if not ({ all = true, kind = true, vendor = true, use_case = true })[S.sidebar_mode] then
  S.sidebar_mode = "all"
end
if not ({ selected = true, first = true, new = true })[S.target_track] then
  S.target_track = "selected"
end
if not ({ all = true, hide = true, only = true })[S.skip_filter] then
  S.skip_filter = "all"
end
if not ({ all = true, missing = true })[S.thumb_filter] then
  S.thumb_filter = "all"
end

local function persist_filters()
  Config.set_ext("search", S.search)
  Config.set_ext("type_filter", S.type_filter)
  Config.set_ext("kind_filter", S.kind_filter)
  Config.set_ext("use_case_filter", S.use_case_filter)
  Config.set_ext("vendor_filter", S.vendor_filter)
  Config.set_ext("group_by", S.group_by)
  Config.set_ext("favorites_only", S.favorites_only and "1" or "0")
  Config.set_ext("quick_filter", S.quick_filter)
  Config.set_ext("collection_filter", S.collection_filter or "All")
  Config.set_ext("tag_filter", S.tag_filter or "")
  Config.set_ext("sort_by", S.sort_by)
  Config.set_ext("browse_mode", S.browse_mode)
  Config.set_ext("sidebar_mode", S.sidebar_mode)
  Config.set_ext("target_track", S.target_track)
  Config.set_ext("skip_filter", S.skip_filter)
  Config.set_ext("thumb_filter", S.thumb_filter)
  Config.set_ext("show_merged", S.show_merged and "1" or "0")
end

local function refilter()
  S.search_pending = false
  S.search_at = nil
  S.visible = View.filter(S.plugins, S, Usage.load())
  S.data_version = (S.data_version or 0) + 1
  if #S.visible < 1 then S.focus_index = 1
  elseif S.focus_index > #S.visible then S.focus_index = #S.visible end
  if S.focus_index < 1 then S.focus_index = 1 end
  persist_filters()
end

local function rescan()
  S.plugins = Catalog.scan()
  if View.clear_cache then View.clear_cache() end
  Merges.apply(S.plugins)
  S.data_version = (S.data_version or 0) + 1
  refilter()
  local crashed = Capture.recover_crash(S.plugins)
  if crashed then
    S.message = "上次抓取在「" .. Catalog.display_name(crashed)
      .. "」崩溃，已加入崩溃隔离；请在设置中查看原因或解除隔离后重试"
  end
end

-- 一次性迁移：升级到 960px 缩略图后，下次加载自动重抓已有缩略图。
local recapture_request_file = Config.data_dir .. "/recapture_requested.txt"
local recapture_checked = false
local recapture_wait_msg = false
local function tick_recapture_request()
  if recapture_checked or Capture.is_batch_running() then return end
  local requested = Config.read_lines(recapture_request_file)[1]
  if not requested then
    recapture_checked = true
    return
  end
  if (reaper.GetPlayState() & 1) ~= 0 then
    if not recapture_wait_msg then
      S.message = "缩略图升级任务等待中：停止播放后自动重抓已有缩略图"
      recapture_wait_msg = true
    end
    return
  end
  recapture_checked = true
  os.remove(recapture_request_file)
  local function progress(idx, total, p, ok)
    local err = Config.get_ext("last_capture_error", "")
    S.message = "重抓缩略图 " .. idx .. "/" .. total .. "：" .. (ok and "成功" or ("失败 " .. err))
  end
  local ok, msg, count = Capture.recapture_existing(S.plugins, progress, function(done, skipped)
    S.message = "缩略图升级完成：成功 " .. done .. "，失败 " .. skipped
  end)
  if ok then
    S.message = "正在重抓已有缩略图（960px）：共 " .. tostring(count) .. " 张"
  else
    S.message = "自动重抓未开始：" .. tostring(msg) .. "（可手动点“重抓已有缩略图”）"
  end
end

local dock_id = tonumber(Config.get_ext("dock_id", "0")) or 0
local running = true
local native_topmost = type(reaper.FXThumb_SetWindowBehavior) == "function"
local win = Window.new(ctx, {
  debug_enabled = Config.get_ext("window_debug", "0") == "1",
})

local function loop()
  if not running then return end
  -- 字体必须在这个 defer 周期的任何其他 ImGui 调用之前 attach
  Theme.attach_fonts(ctx)
  Capture.tick()
  Online.tick()
  TaskLock.tick()

  if S.rescan then
    S.rescan = false
    S.refilter = false
    rescan()
  elseif S.refilter then
    S.refilter = false
    refilter()
  elseif S.search_pending and S.search_at then
    local now
    if reaper.ImGui_GetTime then
      local ok, t = pcall(reaper.ImGui_GetTime, ctx)
      if ok and type(t) == "number" then now = t end
    end
    now = now or os.clock()
    if now >= S.search_at then
      S.search_pending = false
      S.search_at = nil
      refilter()
    end
  end
  tick_recapture_request()

  win:before_begin()
  if reaper.ImGui_SetNextWindowSizeConstraints then
    reaper.ImGui_SetNextWindowSizeConstraints(ctx, 500, 260, 2400, 1600)
  end
  if dock_id ~= 0 and reaper.ImGui_SetNextWindowDockID then
    reaper.ImGui_SetNextWindowDockID(ctx, dock_id)
  end

  local flags = Window.flags({ topmost = dock_id == 0 and not native_topmost })

  -- 样式在 Begin 之前 push，窗口背景/标题栏才会生效
  local colors_n, vars_n = Theme.push_styled(ctx)
  local visible, open = reaper.ImGui_Begin(ctx, "FX Thumb Browser", true, flags)
  win:after_begin(visible)

  if visible then
    win:after_visible(visible)
    win:maintain_topmost(visible, dock_id == 0)
    if reaper.ImGui_GetWindowDockID then
      local now = reaper.ImGui_GetWindowDockID(ctx)
      if now and now ~= dock_id then
        dock_id = now
        Config.set_ext("dock_id", now)
      end
    end
    UI.draw(ctx, S)
    -- ReaImGui automatically closes a Begin that returns false (collapsed or
    -- hidden), so End must only be paired with a visible window.
    reaper.ImGui_End(ctx)
  end
  Theme.pop_styled(ctx, colors_n, vars_n)

  if not open then
    running = false
    Capture.stop()
    Online.stop()
    TaskLock.release()
    if reaper.ImGui_DestroyContext then reaper.ImGui_DestroyContext(ctx) end
    return
  end

  reaper.defer(loop)
end

reaper.defer(loop)
