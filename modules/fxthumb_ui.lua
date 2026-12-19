local M = {}

local Config  = require("fxthumb_config")
local Catalog = require("fxthumb_catalog")
local Store   = require("fxthumb_store")
local Capture = require("fxthumb_capture")
local Theme   = require("fxthumb_theme")
local Skin    = require("fxthumb_skin")
local SkinPalettes = require("fxthumb_skin_palettes")
local Online  = require("fxthumb_online")
local Layout  = require("fxthumb_layout")
local Usage   = require("fxthumb_usage")
local Collections = require("fxthumb_collections")
local Tags    = require("fxthumb_tags")
local Merges  = require("fxthumb_merges")
local DataIO  = require("fxthumb_dataio")
local Shortcuts = require("fxthumb_shortcuts")
local Common = require("fxthumb_ui_common")
local Sidebar = require("fxthumb_ui_sidebar")
local Toolbar = require("fxthumb_ui_toolbar")
local Grid = require("fxthumb_ui_grid")
local Import = require("fxthumb_import")
local CrashGuard = require("fxthumb_crash_guard")
local View = require("fxthumb_view")
local I18n = require("fxthumb_i18n")

local S = Theme.S
local R = Theme.R
local C = Theme.C

local TYPE_FILTERS = { "All", "VST3", "VST3i", "VST", "AU", "CLAP", "JS", "Other" }
local GROUP_MODES = {
  { value = "none",   label = "不分组" },
  { value = "kind",   label = "按类型分组" },
  { value = "vendor", label = "按厂商分组" },
}

local sel_flags = 0
local table_flags = 0
local child_flags = 0

local TIP_DELAY = 0.30
local TIP_W = 360
local TIP_IMG_H = 210
local CONTROL_H = 28
local SIDEBAR_HEADER_H = 32
local SIDEBAR_ROW_H = 30
local SIDEBAR_SEARCH_H = 30
local filter_cache = {}

local function sync_flags()
  sel_flags = reaper.ImGui_SelectableFlags_None and reaper.ImGui_SelectableFlags_None() or 0
  table_flags = reaper.ImGui_TableFlags_None and reaper.ImGui_TableFlags_None() or 0
  child_flags = reaper.ImGui_ChildFlags_None and reaper.ImGui_ChildFlags_None() or 0
  Common.sync_flags()
end

local text_colored = Common.text_colored
local font = Common.font
local unfont = Common.unfont
local trunc = Common.trunc
local line_height = Common.line_height
local text_width = Common.text_width
local fit_text = Common.fit_text
local content_width = Common.content_width
local content_height = Common.content_height
local cursor_screen_pos = Common.cursor_screen_pos
local get_scroll_y = Common.get_scroll_y
local cursor_pos = Common.cursor_pos
local set_cursor = Common.set_cursor
local key_down_early = Common.key_down_early
local shift_down = Common.shift_down
local begin_table = Common.begin_table
local add_rounded_rect = Common.add_rounded_rect
local push_colors = Common.push_colors
local pop_colors = Common.pop_colors
local accent_button = Common.accent_button
local ghost_button = Common.ghost_button
local label_width = Common.label_width
local draw_toolbar_label = Common.draw_toolbar_label
local labeled_combo = Common.labeled_combo
local draw_input_hint = Common.draw_input_hint
local section_label = Common.section_label

local function insert_plugin(p, state, force_new)
  if p.quarantined or (CrashGuard and CrashGuard.is_quarantined and CrashGuard.is_quarantined(p)) then
    return false, "插件已隔离，不能从浏览器加载：" .. Catalog.display_name(p)
  end
  local target = force_new and "new" or (state and state.target_track or "selected")
  local track
  if target == "first" then
    track = reaper.GetTrack(0, 0)
  elseif target == "new" then
    track = nil
  else
    track = reaper.GetSelectedTrack(0, 0)
  end
  if not track then
    reaper.InsertTrackAtIndex(reaper.CountTracks(0), true)
    track = reaper.GetTrack(0, reaper.CountTracks(0) - 1)
    reaper.SetOnlyTrackSelected(track)
  end
  local idx = reaper.TrackFX_AddByName(track, p.ident, false, -1)
  if idx < 0 then return false, "插入失败：" .. p.name end
  reaper.TrackFX_Show(track, idx, 3)
  Usage.record(p.ident, os.time())
  if state then
    state.data_version = (state.data_version or 0) + 1
    state.refilter = true
  end
  return true, "已插入 " .. Catalog.display_name(p)
end

local function target_track_label(state)
  local target = state and state.target_track or "selected"
  if target == "new" then return "每次新建轨道" end
  local function track_name(track)
    if not reaper.GetTrackName then return nil end
    local ok, first, second = pcall(reaper.GetTrackName, track)
    if not ok then return nil end
    -- REAPER 返回 (retval, name)；测试环境也可能直接返回 name。
    if type(first) == "string" then return first end
    if type(first) == "boolean" and first and type(second) == "string" then return second end
    return nil
  end
  if target == "first" then
    local track = reaper.GetTrack and reaper.GetTrack(0, 0)
    if not track then return "第一个轨道（当前为空，将新建）" end
    local name = track_name(track)
    return "第一个轨道" .. ((name and name ~= "") and ("：" .. name) or "")
  end
  local track = reaper.GetSelectedTrack and reaper.GetSelectedTrack(0, 0)
  if not track then return "选中轨道（当前无选中，将新建）" end
  local name = track_name(track)
  return "选中轨道" .. ((name and name ~= "") and ("：" .. name) or "")
end

local function set_favorite(p, value)
  local f = Config.load_set(Config.favorites_file)
  if value then f[p.ident] = true else f[p.ident] = nil end
  Config.save_set(Config.favorites_file, f)
  p.favorite = value
end

local function set_skipped(p, value)
  local s = Config.load_set(Config.skip_file)
  if value then s[p.ident] = true else s[p.ident] = nil end
  Config.save_set(Config.skip_file, s)
  p.skipped = value
end

local function invalidate_data(state)
  if View and View.clear_cache then View.clear_cache() end
  state.data_version = (state.data_version or 0) + 1
  state.refilter = true
end

local function refresh_all(state)
  invalidate_data(state)
  state.rescan = true
end

local function read_all(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local c = f:read("*a")
  f:close()
  return c or ""
end

local function write_all(path, content)
  if content == nil then os.remove(path) return true end
  local f = io.open(path, "wb")
  if not f then return false end
  f:write(content)
  f:close()
  return true
end

local function push_undo(state, label)
  if not state then return end
  state.undo_stack = state.undo_stack or {}
  if #state.undo_stack >= 20 then table.remove(state.undo_stack, 1) end
  local files = {}
  for _, path in ipairs(Config.user_data_files) do
    files[#files + 1] = { path = path, content = read_all(path) }
  end
  state.undo_stack[#state.undo_stack + 1] = { label = label or "操作", files = files }
end

local function undo_last(state)
  local item = state.undo_stack and state.undo_stack[#state.undo_stack]
  if not item then
    state.message = "没有可撤销的操作"
    return false
  end
  table.remove(state.undo_stack)
  for _, f in ipairs(item.files or {}) do
    write_all(f.path, f.content)
  end
  state.message = "已撤销：" .. (item.label or "操作")
  state.hover_plugin = nil
  refresh_all(state)
  return true
end

local function selected_idents(state)
  local out = {}
  for ident, on in pairs((state and state.selected) or {}) do
    if on then out[#out + 1] = ident end
  end
  table.sort(out)
  return out
end

local function selected_count(state)
  return #selected_idents(state)
end

local function toggle_selected(state, p)
  state.selected = state.selected or {}
  if state.selected[p.ident] then state.selected[p.ident] = nil
  else state.selected[p.ident] = true end
end

local function clear_selected(state)
  state.selected = {}
end

local function plugin_by_ident(state, ident)
  for _, p in ipairs(state.plugins or {}) do
    if p.ident == ident then return p end
  end
  return nil
end

local function online_callbacks(state)
  return {
    on_result = function(key, kind, source, plugin, meta)
      if plugin then
        Catalog.apply_online_result(plugin, kind, source, meta)
      end
      state.data_version = (state.data_version or 0) + 1
      -- 仅在当前列表显示方式会被类型变化影响时重排/重筛，避免每一条结果都整表排序。
      if state.kind_filter ~= "All" or state.use_case_filter ~= "All"
         or state.group_by == "kind" then
        state.refilter = true
      end
    end,
    on_progress = function(done, total, plugin, kind)
      local name = plugin and Catalog.display_name(plugin) or ""
      state.message = "联网识别 " .. done .. "/" .. total .. "："
        .. (kind or "未识别") .. (name ~= "" and (" · " .. name) or "")
    end,
    on_done = function(done, found, missed)
      state.message = "联网识别完成：找到 " .. found .. "，未识别 " .. missed
        .. "（共 " .. done .. " 组）"
      -- 重新读缓存，让同一插件的其他格式副本也拿到同一结果。
      state.rescan = true
    end,
  }
end

local function draw_context_menu(ctx, p, state)
  if not reaper.ImGui_BeginPopupContextItem(ctx) then return end
  Skin.popup(ctx)
  if reaper.ImGui_MenuItem(ctx, p.favorite and "★ 取消收藏" or "☆ 收藏") then
    set_favorite(p, not p.favorite)
    invalidate_data(state)
  end
  if reaper.ImGui_BeginMenu and reaper.ImGui_BeginMenu(ctx, "插件类型") then
    if reaper.ImGui_MenuItem(ctx, "恢复自动识别") then
      Catalog.clear_custom_kind(p)
      state.message = "已恢复自动识别：" .. Catalog.display_name(p)
      refresh_all(state)
    end
    reaper.ImGui_Separator(ctx)
    for _, k in ipairs(Catalog.KINDS) do
      if k ~= "All" and reaper.ImGui_MenuItem(ctx,
        k .. (p.kind_custom == k and "  [当前]" or "")) then
        if Catalog.set_custom_kind(p, k) then
          state.message = "已设为 " .. k .. "：" .. Catalog.display_name(p)
          refresh_all(state)
        end
      end
    end
    reaper.ImGui_EndMenu(ctx)
  end
  if reaper.ImGui_BeginMenu and reaper.ImGui_BeginMenu(ctx, "使用场景") then
    if reaper.ImGui_MenuItem(ctx, "恢复自动识别") then
      Catalog.clear_custom_use_case(p)
      state.message = "已恢复自动识别：" .. Catalog.display_name(p)
      refresh_all(state)
    end
    reaper.ImGui_Separator(ctx)
    for _, u in ipairs(Catalog.USE_CASES) do
      if u ~= "All" and reaper.ImGui_MenuItem(ctx,
        u .. (p.use_case_custom == u and "  [当前]" or "")) then
        if Catalog.set_custom_use_case(p, u) then
          state.message = "已设为 " .. u .. "：" .. Catalog.display_name(p)
          refresh_all(state)
        end
      end
    end
    reaper.ImGui_EndMenu(ctx)
  end
  if reaper.ImGui_BeginMenu and reaper.ImGui_BeginMenu(ctx, "插件厂商") then
    if reaper.ImGui_MenuItem(ctx, "恢复自动识别") then
      Catalog.clear_custom_vendor(p)
      state.message = "已恢复自动识别：" .. Catalog.display_name(p)
      refresh_all(state)
    end
    reaper.ImGui_Separator(ctx)
    local vendors = Catalog.vendors(state.plugins or {})
    local has_js = false
    for _, v in ipairs(vendors) do
      if v == "JS" then has_js = true break end
    end
    if not has_js then vendors[#vendors + 1] = "JS" end
    table.sort(vendors, function(a, b) return a:lower() < b:lower() end)
    for _, v in ipairs(vendors) do
      if reaper.ImGui_MenuItem(ctx,
        v .. (p.vendor_custom == v and "  [当前]" or "")) then
        if Catalog.set_custom_vendor(p, v) then
          state.message = "已设为厂商 " .. v .. "：" .. Catalog.display_name(p)
          refresh_all(state)
        end
      end
    end
    reaper.ImGui_EndMenu(ctx)
  end
  if reaper.ImGui_MenuItem(ctx, "联网识别类型 / 用途") then
    if state.online_enabled == false then
      state.message = "联网识别已在设置中关闭"
    else
      local ok, msg = Online.start_single(p, online_callbacks(state))
      state.message = msg
    end
  end
  if reaper.ImGui_MenuItem(ctx, "重新抓取这张卡片（覆盖）") then
    local ok, msg = Capture.start_single(p, function(done, skipped)
      state.message = "重新抓取完成：成功 " .. done .. "，失败 " .. skipped
    end)
    state.message = msg
  end
  if reaper.ImGui_MenuItem(ctx, "从剪贴板粘贴图片") then
    local ok, msg = Capture.paste_clipboard(p)
    state.message = msg
  end
  if reaper.ImGui_MenuItem(ctx, "清除缩略图") then
    Store.clear_thumb(p)
    state.message = "已清除缩略图"
  end
  if p.quarantined then
    if reaper.ImGui_MenuItem(ctx, "解除隔离") then
      CrashGuard.remove(p)
      p.quarantined, p.quarantine_reason, p.quarantine_label, p.quarantine_manual =
        false, "", "", false
      state.message = "已解除隔离：" .. Catalog.display_name(p)
      refresh_all(state)
    end
  elseif reaper.ImGui_MenuItem(ctx, "加入隔离（保留显示，禁止浏览器加载）") then
    CrashGuard.add(p, "手动隔离：用户选择不在浏览器中加载")
    state.message = "已加入隔离：" .. Catalog.display_name(p)
    refresh_all(state)
  end
  if reaper.ImGui_MenuItem(ctx, p.skipped and "取消跳过" or "批量抓取时跳过") then
    set_skipped(p, not p.skipped)
    state.message = "已更新跳过列表"
  end
  reaper.ImGui_Separator(ctx)
  if reaper.ImGui_MenuItem(ctx, "插入到轨道") then
    local ok, msg = insert_plugin(p, state)
    state.message = msg
  end
  if reaper.ImGui_MenuItem(ctx, "插入到新轨道") then
    local ok, msg = insert_plugin(p, state, true)
    state.message = msg
  end
  if p.merge_members and #p.merge_members > 0
    and reaper.ImGui_BeginMenu and reaper.ImGui_BeginMenu(ctx, "插入其他格式") then
    for _, member in ipairs(p.merge_members) do
      local label = (member.type or "?") .. " · " .. Catalog.display_name(member)
      if reaper.ImGui_MenuItem(ctx, label) then
        local ok, msg = insert_plugin(member, state)
        state.message = msg
        break
      end
    end
    reaper.ImGui_EndMenu(ctx)
  end
  local selected_now = state.selected and state.selected[p.ident]
  if reaper.ImGui_MenuItem(ctx, selected_now and "取消多选" or "加入多选") then
    toggle_selected(state, p)
  end
  if reaper.ImGui_BeginMenu and reaper.ImGui_BeginMenu(ctx, "标签") then
    for _, tag in ipairs(p.tags or {}) do
      if reaper.ImGui_MenuItem(ctx, "移除标签：" .. tag) then
        push_undo(state, "移除标签")
        Tags.remove(p.ident, tag)
        state.message = "已移除标签：" .. tag
        refresh_all(state)
        break
      end
    end
    if reaper.ImGui_MenuItem(ctx, "编辑标签…") then
      state.tags_target = p
      state.tag_buf = ""
      state.open_tags_popup = true
    end
    reaper.ImGui_EndMenu(ctx)
  end
  if reaper.ImGui_BeginMenu and reaper.ImGui_BeginMenu(ctx, "加入集合") then
    local data = Collections.load()
    local any = false
    for _, name in ipairs(data.names) do
      any = true
      if reaper.ImGui_MenuItem(ctx, name) then
        push_undo(state, "加入集合")
        Collections.add(name, { p.ident })
        state.message = "已加入集合：" .. name
        refresh_all(state)
        break
      end
    end
    if not any then
      text_colored(ctx, C.text_muted, "暂无集合，先创建集合")
    end
    if reaper.ImGui_MenuItem(ctx, "管理集合…") then
      state.open_collection_popup = true
    end
    reaper.ImGui_EndMenu(ctx)
  end
  if selected_count(state) >= 2 and reaper.ImGui_MenuItem(ctx, "合并所选插件") then
    push_undo(state, "合并插件")
    local group, err = Merges.merge(selected_idents(state))
    if group then
      state.message = "已合并 " .. #group.members .. " 个插件"
      clear_selected(state)
      refresh_all(state)
    else
      state.message = err or "合并失败"
    end
  end
  if p.merge_members and p.merge_group
    and not tostring(p.merge_group):match("^auto:")
    and reaper.ImGui_MenuItem(ctx, "拆分合并组") then
    push_undo(state, "拆分合并")
    local group = Merges.unmerge(p.ident)
    state.message = group and ("已拆分 " .. #group.members .. " 个插件") or "拆分失败"
    refresh_all(state)
  end
  reaper.ImGui_Separator(ctx)
  if reaper.ImGui_MenuItem(ctx, "设置别名…") then
    state.alias_target = p
    state.alias_buf = p.alias or ""
    state.open_alias_popup = true
  end
  if #(state.undo_stack or {}) > 0 and reaper.ImGui_MenuItem(ctx, "撤销上一次操作") then
    undo_last(state)
  end
  reaper.ImGui_EndPopup(ctx)
end

local hover_state = Grid.hover_state
local tooltip_state = Grid.tooltip_state
local draw_detail_tooltip = Grid.draw_detail_tooltip

local function grid_env()
  return {
    set_favorite = set_favorite,
    set_skipped = set_skipped,
    invalidate_data = invalidate_data,
    insert_plugin = insert_plugin,
    toggle_selected = toggle_selected,
    push_undo = push_undo,
    undo_last = undo_last,
    selected_count = selected_count,
    selected_idents = selected_idents,
    clear_selected = clear_selected,
    plugin_by_ident = plugin_by_ident,
    draw_context_menu = draw_context_menu,
  }
end

local function draw_grid_area(ctx, state)
  Grid.configure(grid_env())
  return Grid.draw_area(ctx, state)
end

local function collect_filter_data(state)
  local version = state.data_version or 0
  local cached = filter_cache[state]
  if cached and cached.version == version then
    return cached.kinds, cached.kind_counts, cached.vendors, cached.vendor_counts,
      cached.fav_count, cached.use_cases, cached.use_case_counts
  end
  local kind_counts, vendor_counts, use_case_counts = {}, {}, {}
  local fav_count = 0
  for _, p in ipairs(state.plugins) do
    for _, k in ipairs(p.kinds or {}) do kind_counts[k] = (kind_counts[k] or 0) + 1 end
    for _, u in ipairs(p.use_cases or {}) do
      use_case_counts[u] = (use_case_counts[u] or 0) + 1
    end
    local v = p.vendor
    if v and v ~= "" then vendor_counts[v] = (vendor_counts[v] or 0) + 1 end
    if p.favorite then fav_count = fav_count + 1 end
  end
  local kinds = { "All" }
  for _, k in ipairs(Catalog.KINDS) do
    if k ~= "All" and kind_counts[k] then kinds[#kinds + 1] = k end
  end
  local vendors = { "All" }
  for v in pairs(vendor_counts) do vendors[#vendors + 1] = v end
  table.sort(vendors, function(a, b)
    if a == "All" then return true end
    if b == "All" then return false end
    return a:lower() < b:lower()
  end)
  local use_cases = { "All" }
  for _, u in ipairs(Catalog.USE_CASES) do
    if u ~= "All" and use_case_counts[u] then use_cases[#use_cases + 1] = u end
  end
  filter_cache[state] = {
    version = version,
    kinds = kinds,
    kind_counts = kind_counts,
    vendors = vendors,
    vendor_counts = vendor_counts,
    fav_count = fav_count,
    use_cases = use_cases,
    use_case_counts = use_case_counts,
  }
  return kinds, kind_counts, vendors, vendor_counts, fav_count, use_cases, use_case_counts
end

local draw_search_clear = Sidebar.draw_search_clear

local function sidebar_env()
  return { collect_filter_data = collect_filter_data, draw_search_clear = draw_search_clear }
end

local function draw_sidebar(ctx, state)
  return Sidebar.draw(ctx, state, sidebar_env())
end

local function draw_sidebar_collapsed(ctx, state)
  return Sidebar.draw_collapsed(ctx, state, sidebar_env())
end

local function toolbar_env()
  return {
    target_track_label = target_track_label,
    online_callbacks = online_callbacks,
    push_undo = push_undo,
    clear_selected = clear_selected,
    refresh_all = refresh_all,
    selected_count = selected_count,
    selected_idents = selected_idents,
    collect_filter_data = collect_filter_data,
  }
end

local function draw_header(ctx, state)
  return Toolbar.header(ctx, state, toolbar_env())
end

local function draw_filters(ctx, state)
  return Toolbar.filters(ctx, state, toolbar_env())
end

local function draw_actions(ctx, state)
  return Toolbar.actions(ctx, state, toolbar_env())
end

local function draw_alias_popup(ctx, state)
  if state.open_alias_popup then
    reaper.ImGui_OpenPopup(ctx, "##alias_popup")
    state.open_alias_popup = false
  end
  if not reaper.ImGui_BeginPopup then return end
  if not reaper.ImGui_BeginPopup(ctx, "##alias_popup") then return end
  Skin.popup(ctx)
  local pt = font(ctx, "title")
  text_colored(ctx, C.text, "设置别名")
  unfont(ctx, pt)
  reaper.ImGui_Separator(ctx)
  local ps = font(ctx, "small")
  text_colored(ctx, C.text_dim, "给这个插件起一个你好记的名字：")
  unfont(ctx, ps)
  if reaper.ImGui_SetNextItemWidth then reaper.ImGui_SetNextItemWidth(ctx, 320) end
  local changed, buf = reaper.ImGui_InputText(ctx, "##alias", state.alias_buf or "")
  if changed then state.alias_buf = buf end
  reaper.ImGui_Spacing(ctx)
  if accent_button(ctx, "保存", 90, 30) then
    local map = Config.load_map(Config.aliases_file)
    if (state.alias_buf or "") == "" then map[state.alias_target.ident] = nil
    else map[state.alias_target.ident] = state.alias_buf end
    Config.save_map(Config.aliases_file, map)
    state.alias_target, state.rescan = nil, true
    reaper.ImGui_CloseCurrentPopup(ctx)
  end
  reaper.ImGui_SameLine(ctx)
  if ghost_button(ctx, "取消", 90, 30) then
    state.alias_target = nil
    reaper.ImGui_CloseCurrentPopup(ctx)
  end
  reaper.ImGui_EndPopup(ctx)
end

local function tags_for_idents(idents)
  local data = Tags.load()
  local counts, out = {}, {}
  for _, ident in ipairs(idents) do
    for _, tag in ipairs(Tags.tags_for(data, ident)) do
      if not counts[tag] then out[#out + 1] = tag end
      counts[tag] = (counts[tag] or 0) + 1
    end
  end
  table.sort(out)
  return out, counts
end

local function draw_tags_popup(ctx, state)
  if state.open_tags_popup then
    if reaper.ImGui_OpenPopup then reaper.ImGui_OpenPopup(ctx, "##tags_popup") end
    state.open_tags_popup = false
  end
  if not reaper.ImGui_BeginPopup then return end
  if not reaper.ImGui_BeginPopup(ctx, "##tags_popup") then return end
  Skin.popup(ctx)
  local idents
  if state.tags_target then
    idents = { state.tags_target.ident }
  else
    idents = selected_idents(state)
  end
  local pt = font(ctx, "title")
  text_colored(ctx, C.text, #idents == 1 and "编辑标签" or "批量添加标签")
  unfont(ctx, pt)
  reaper.ImGui_Separator(ctx)
  if #idents == 0 then
    local ps = font(ctx, "small")
    text_colored(ctx, C.text_muted, "请先在管理模式中选择插件")
    unfont(ctx, ps)
  else
    local ps = font(ctx, "small")
    local target = state.tags_target or plugin_by_ident(state, idents[1]) or {}
    local label = #idents == 1 and (Catalog.display_name(target) or "")
      or ("已选 " .. tostring(#idents) .. " 个插件")
    text_colored(ctx, C.text_dim, fit_text(ctx, label, 360))
    unfont(ctx, ps)
    local all_tags, counts = tags_for_idents(idents)
    local remove_tag, changed = nil, false
    for _, tag in ipairs(all_tags) do
      local count_text = (#idents > 1 and (counts[tag] or 0) < #idents)
        and (" (" .. tostring(counts[tag] or 0) .. ")") or ""
      if ghost_button(ctx, fit_text(ctx, tag .. count_text .. " ×", 180), 180, 24) then
        remove_tag = tag
      end
    end
    if remove_tag then
      push_undo(state, "移除标签")
      for _, ident in ipairs(idents) do Tags.remove(ident, remove_tag) end
      state.message = "已移除标签：" .. remove_tag
      changed = true
    end
    if #all_tags == 0 then
      ps = font(ctx, "small")
      text_colored(ctx, C.text_muted, "暂无标签")
      unfont(ctx, ps)
    end
    reaper.ImGui_Spacing(ctx)
    if reaper.ImGui_SetNextItemWidth then reaper.ImGui_SetNextItemWidth(ctx, 260) end
    local buf_changed, new_buf = reaper.ImGui_InputText(ctx, "##tag_new", state.tag_buf or "")
    if buf_changed then state.tag_buf = new_buf end
    reaper.ImGui_SameLine(ctx)
    if accent_button(ctx, "添加标签", 100, 28) and tostring(state.tag_buf or ""):match("%S") then
      push_undo(state, "添加标签")
      for _, ident in ipairs(idents) do Tags.add(ident, state.tag_buf) end
      state.message = "已添加标签：" .. state.tag_buf
      state.tag_buf = ""
      changed = true
    end
    if changed then refresh_all(state) end
  end
  reaper.ImGui_Spacing(ctx)
  if ghost_button(ctx, "关闭", 90, 30) then reaper.ImGui_CloseCurrentPopup(ctx) end
  reaper.ImGui_EndPopup(ctx)
end

local function draw_collections_popup(ctx, state)
  if state.open_collection_popup then
    if reaper.ImGui_OpenPopup then reaper.ImGui_OpenPopup(ctx, "##collections_popup") end
    state.open_collection_popup = false
  end
  if not reaper.ImGui_BeginPopup then return end
  if not reaper.ImGui_BeginPopup(ctx, "##collections_popup") then return end
  Skin.popup(ctx)
  local pt = font(ctx, "title")
  text_colored(ctx, C.text, "管理集合")
  unfont(ctx, pt)
  reaper.ImGui_Separator(ctx)
  local selected_n = selected_count(state)
  local ps = font(ctx, "small")
  text_colored(ctx, C.text_dim, selected_n > 0
    and ("已选 " .. tostring(selected_n) .. " 个插件，可把所选加入集合")
    or "在管理模式中点击卡片可多选")
  unfont(ctx, ps)

  if reaper.ImGui_SetNextItemWidth then reaper.ImGui_SetNextItemWidth(ctx, 260) end
  local buf_changed, new_buf = reaper.ImGui_InputText(ctx, "##collection_new",
    state.collection_new or "")
  if buf_changed then state.collection_new = new_buf end
  reaper.ImGui_SameLine(ctx)
  if accent_button(ctx, "新建集合", 96, 28) then
    push_undo(state, "新建集合")
    local ok, err = Collections.create(state.collection_new)
    state.message = ok and ("已新建集合：" .. tostring(state.collection_new or ""))
      or (err or "新建集合失败")
    if ok then state.collection_new = ""; refresh_all(state) end
  end
  reaper.ImGui_Separator(ctx)

  local data = Collections.load()
  local operation_done = false
  for i, name in ipairs(data.names) do
    local count = #Collections.members(data, name)
    if reaper.ImGui_Selectable(ctx, name .. "  (" .. tostring(count) .. ")##col_" .. i,
      state.collection_filter == name, sel_flags) then
      state.collection_filter = (state.collection_filter == name) and "All" or name
      state.refilter = true
      reaper.ImGui_CloseCurrentPopup(ctx)
      break
    end
    reaper.ImGui_SameLine(ctx)
    if selected_n > 0 and ghost_button(ctx, "加入所选", 76, 24) then
      push_undo(state, "加入集合")
      Collections.add(name, selected_idents(state))
      state.message = "已把 " .. tostring(selected_n) .. " 个插件加入集合：" .. name
      operation_done = true
      break
    end
    reaper.ImGui_SameLine(ctx)
    if ghost_button(ctx, "重命名", 68, 24) then
      state.collection_rename_from = name
      state.collection_rename_buf = name
      break
    end
    reaper.ImGui_SameLine(ctx)
    if ghost_button(ctx, "删除", 56, 24) then
      push_undo(state, "删除集合")
      Collections.delete(name)
      if state.collection_filter == name then state.collection_filter = "All" end
      state.message = "已删除集合：" .. name
      operation_done = true
      break
    end
  end
  if (state.collection_rename_from or "") ~= "" then
    reaper.ImGui_Separator(ctx)
    local rc, rb = reaper.ImGui_InputText(ctx, "##collection_rename",
      state.collection_rename_buf or "")
    if rc then state.collection_rename_buf = rb end
    reaper.ImGui_SameLine(ctx)
    if accent_button(ctx, "保存名称", 90, 26) then
      push_undo(state, "重命名集合")
      local ok, err = Collections.rename(state.collection_rename_from,
        state.collection_rename_buf)
      if ok then
        if state.collection_filter == state.collection_rename_from then
          state.collection_filter = state.collection_rename_buf
        end
        state.message = "已重命名集合"
        state.collection_rename_from = ""
        operation_done = true
      else
        state.message = err or "重命名失败"
      end
    end
    reaper.ImGui_SameLine(ctx)
    if ghost_button(ctx, "取消", 60, 26) then state.collection_rename_from = "" end
  end
  if operation_done then refresh_all(state) end
  reaper.ImGui_Spacing(ctx)
  if ghost_button(ctx, "关闭", 90, 30) then reaper.ImGui_CloseCurrentPopup(ctx) end
  reaper.ImGui_EndPopup(ctx)
end

local function settings_choice(ctx, label, active, w)
  if active then return accent_button(ctx, "✓ " .. label, w, 28) end
  return ghost_button(ctx, label, w, 28)
end

local function settings_nav_item(ctx, label, id, active, w)
  if active then return accent_button(ctx, label .. "##" .. id, w, 32) end
  return ghost_button(ctx, label .. "##" .. id, w, 32)
end

local function settings_close(ctx)
  if reaper.ImGui_CloseCurrentPopup then reaper.ImGui_CloseCurrentPopup(ctx) end
end

local function settings_grid(ctx, items, cols, width, on_click)
  local gap = S.sm
  local col_w = math.max(72, math.floor((width - gap * (cols - 1)) / cols))
  for i, item in ipairs(items) do
    if (i - 1) % cols > 0 then
      if reaper.ImGui_SameLine then reaper.ImGui_SameLine(ctx, 0, gap) end
    elseif i > 1 and reaper.ImGui_Dummy then
      reaper.ImGui_Dummy(ctx, 1, S.sm)
    end
    local label, value, active, id = item[1], item[2], item[3], item[4]
    if settings_choice(ctx, label .. "##" .. id, active, col_w) then
      if on_click then on_click(value, item) end
    end
  end
end

local function settings_caption(ctx, text)
  local ps = font(ctx, "small")
  text_colored(ctx, C.text_muted, text)
  unfont(ctx, ps)
end

local function settings_panel(ctx, title)
  if reaper.ImGui_Spacing then reaper.ImGui_Spacing(ctx) end
  local x, y = cursor_pos(ctx)
  if reaper.ImGui_GetWindowDrawList and reaper.ImGui_DrawList_AddRectFilled then
    local dl = reaper.ImGui_GetWindowDrawList(ctx)
    if dl then
      reaper.ImGui_DrawList_AddRectFilled(dl, x, y + 2, x + 3, y + 17, C.accent, 2)
    end
  end
  set_cursor(ctx, x + 10, y)
  local ps = font(ctx, "small")
  text_colored(ctx, C.text, title)
  unfont(ctx, ps)
end

local function settings_page_desc(tab)
  return ({
    general = "选择点击插件卡片时插入到哪条轨道。",
    display = "调整网格密度、提示、合并与字体缩放。",
    data = "备份、导入或维护本工具的本地数据。",
    crash = "查看并解除所有被隔离的插件。",
  })[tab] or ""
end

-- Settings use a single-column grid with equal-width controls, so every row
-- shares the same rhythm instead of mixing arbitrary button widths.
local function draw_settings_popup(ctx, state)
  if state.open_settings then
    reaper.ImGui_OpenPopup(ctx, "##settings_popup")
    state.open_settings = false
  end
  local begin_popup = reaper.ImGui_BeginPopup or reaper.ImGui_BeginPopupModal
  if not begin_popup then return end
  local popup_w, popup_h = 780, 650
  if reaper.ImGui_GetDisplaySize then
    local dw, dh = reaper.ImGui_GetDisplaySize(ctx)
    if dw and dh then
      popup_w = math.max(680, math.min(900, dw - 80))
      popup_h = math.max(520, math.min(700, dh - 100))
    end
  end
  if reaper.ImGui_SetNextWindowSize then
    reaper.ImGui_SetNextWindowSize(ctx, popup_w, popup_h)
  end
  if not begin_popup(ctx, "##settings_popup") then return end
  Skin.popup(ctx)

  local body_w = content_width(ctx)
  if body_w <= 0 then body_w = 720 end
  local pt = font(ctx, "title")
  text_colored(ctx, C.text, "浏览器设置")
  unfont(ctx, pt)
  settings_caption(ctx, "界面与数据设置 · 自动保存 · 点击外部或按 Esc 关闭")
  if reaper.ImGui_Separator then reaper.ImGui_Separator(ctx) end

  local tab = state.settings_tab or "general"
  local tabs = {
    { "常规", "general" },
    { "显示", "display" },
    { "数据", "data" },
    { "隔离", "crash" },
  }
  local nav_w = 152
  local content_gap = S.lg
  local content_w = math.max(320, body_w - nav_w - content_gap)
  local avail_h = content_height(ctx)
  local body_h = math.max(200, math.min(540, (avail_h or 490) - 58))
  local nav_x, nav_y = cursor_pos(ctx)
  for i, t in ipairs(tabs) do
    set_cursor(ctx, nav_x, nav_y + (i - 1) * (32 + S.sm))
    if settings_nav_item(ctx, t[1], "settings_tab_" .. t[2], tab == t[2], nav_w) then
      tab = t[2]
      state.settings_tab = tab
    end
  end
  set_cursor(ctx, nav_x + nav_w + content_gap, nav_y)

  local content_colors = push_colors(ctx, {
    { reaper.ImGui_Col_ChildBg, C.surface },
    { reaper.ImGui_Col_Border, C.border },
  })
  local nvar = 0
  if reaper.ImGui_PushStyleVar and reaper.ImGui_StyleVar_ChildRounding then
    reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_ChildRounding(), R.card)
    nvar = nvar + 1
  end
  local body_flags = child_flags
  if reaper.ImGui_ChildFlags_Border then
    body_flags = reaper.ImGui_ChildFlags_Border()
  end
  if reaper.ImGui_ChildFlags_AlwaysUseWindowPadding then
    body_flags = reaper.ImGui_ChildFlags_AlwaysUseWindowPadding()
  end
  local has_child = reaper.ImGui_BeginChild ~= nil
  local body_open = true
  if has_child then
    local scroll_flags = reaper.ImGui_WindowFlags_VerticalScrollbar
      and reaper.ImGui_WindowFlags_VerticalScrollbar() or 0
    body_open = reaper.ImGui_BeginChild(ctx, "##settings_body", content_w, body_h,
      body_flags, scroll_flags)
  end
  if body_open then
    local w = content_w - S.lg * 2
    if has_child then
      local cw = content_width(ctx)
      if cw and cw > 0 then w = math.min(cw, content_w - S.lg * 2) end
    end
    settings_caption(ctx, settings_page_desc(tab))
    if reaper.ImGui_Dummy then reaper.ImGui_Dummy(ctx, 1, S.xs) end

    if tab == "general" then
      settings_panel(ctx, "界面语言")
      settings_grid(ctx, {
        { "中文", "zh", (state.language or "zh") == "zh", "lang_zh" },
        { "English", "en", state.language == "en", "lang_en" },
      }, 2, w, function(value)
        state.language = value
        I18n.set(value)
        Config.set_ext("language", value)
        if Common.clear_text_cache then Common.clear_text_cache() end
      end)
      if reaper.ImGui_Dummy then reaper.ImGui_Dummy(ctx, 1, S.xs) end
      settings_caption(ctx, "语言更改会立即应用。")
      if reaper.ImGui_Dummy then reaper.ImGui_Dummy(ctx, 1, S.sm) end
      settings_panel(ctx, "插入目标轨道")
      settings_grid(ctx, {
        { "当前选中轨道", "selected", (state.target_track or "selected") == "selected", "target_selected" },
        { "第一个轨道", "first", (state.target_track or "selected") == "first", "target_first" },
        { "每次新建轨道", "new", (state.target_track or "selected") == "new", "target_new" },
      }, 3, w, function(value)
        state.target_track = value
        Config.set_ext("target_track", value)
      end)
      if reaper.ImGui_Dummy then reaper.ImGui_Dummy(ctx, 1, S.xs) end
      settings_caption(ctx, "当前：" .. target_track_label(state))
      settings_caption(ctx, "浏览模式与侧栏显示请直接在顶部工具栏和侧边栏切换。")
    elseif tab == "display" then
      settings_panel(ctx, "网格列数")
      local col_items = {}
      local current_cols = math.max(3, math.min(4, tonumber(state.cols) or 4))
      for n = 3, 4 do
        col_items[#col_items + 1] = {
          tostring(n) .. " 列", n, current_cols == n, "cols_" .. n,
        }
      end
      settings_grid(ctx, col_items, 2, w, function(value)
        state.cols = value
        Config.set_ext("cols", tostring(value))
      end)

      settings_panel(ctx, "卡片提示")
      settings_grid(ctx, {
        { "悬停显示详情提示", "tooltip", state.tooltip_enabled ~= false, "tooltip_enabled" },
        { "允许联网识别类型", "online", state.online_enabled ~= false, "online_enabled" },
      }, 2, w, function(value)
        if value == "tooltip" then
          state.tooltip_enabled = not (state.tooltip_enabled ~= false)
          Config.set_ext("tooltip_enabled", state.tooltip_enabled and "1" or "0")
        else
          state.online_enabled = not (state.online_enabled ~= false)
          Config.set_ext("online_enabled", state.online_enabled and "1" or "0")
        end
      end)
      local delay_items = {}
      for i, opt in ipairs({
        { "0.1 秒", 0.1 }, { "0.3 秒", 0.3 }, { "0.6 秒", 0.6 },
      }) do
        delay_items[#delay_items + 1] = {
          "提示延迟 " .. opt[1], opt[2],
          math.abs((state.tooltip_delay or 0.3) - opt[2]) < 0.01, "tipdelay_" .. i,
        }
      end
      settings_grid(ctx, delay_items, 3, w, function(value)
        state.tooltip_delay = value
        Config.set_ext("tooltip_delay", tostring(value))
      end)

      settings_panel(ctx, "合并与隐藏格式")
      settings_grid(ctx, {
        { "显示已合并的隐藏格式", "show_merged", state.show_merged == true, "show_merged" },
        { "自动合并同插件多格式", "merge_formats", state.merge_formats ~= false, "merge_formats" },
      }, 2, w, function(value)
        if value == "show_merged" then
          state.show_merged = not state.show_merged
          Config.set_ext("show_merged", state.show_merged and "1" or "0")
          state.refilter = true
        else
          state.merge_formats = not (state.merge_formats ~= false)
          Config.set_ext("merge_formats", state.merge_formats and "1" or "0")
          state.rescan = true
        end
      end)
      local skip_items = {
        { "跳过项：全部", "all", (state.skip_filter or "all") == "all", "skip_1" },
        { "跳过项：隐藏", "hide", (state.skip_filter or "all") == "hide", "skip_2" },
        { "跳过项：仅显示", "only", (state.skip_filter or "all") == "only", "skip_3" },
      }
      settings_grid(ctx, skip_items, 3, w, function(value)
        state.skip_filter = value
        Config.set_ext("skip_filter", value)
        state.refilter = true
      end)

      settings_panel(ctx, "界面字体缩放")
      local font_items = {}
      for i, opt in ipairs({
        { "小 90%", 0.9 }, { "标准 100%", 1.0 }, { "大 115%", 1.15 },
      }) do
        font_items[#font_items + 1] = {
          opt[1], opt[2], math.abs((state.font_scale or 1) - opt[2]) < 0.01, "fontscale_" .. i,
        }
      end
      settings_grid(ctx, font_items, 3, w, function(value)
        state.font_scale = value
        Theme.scale = value
        Config.set_ext("font_scale", tostring(value))
      end)

      settings_panel(ctx, "界面皮肤")
      local skins = {
        { "默认", "default" },
        { "液态玻璃 · 浅色", "glass_light" },
        { "液态玻璃 · 深色", "glass_dark" },
        { "模拟硬件 · 暖灰", "hardware" },
        { "模拟硬件 · 暗黑机架", "hardware_dark" },
        { "经典 Pro Tools", "protools" },
      }
      local skin_items = {}
      for i, opt in ipairs(skins) do
        if opt[2] == "default" or SkinPalettes[opt[2]] then
          skin_items[#skin_items + 1] = {
            opt[1], opt[2], Theme.current == opt[2], "skin_" .. i,
          }
        end
      end
      settings_grid(ctx, skin_items, 2, w, function(value)
        Theme.set_skin(value)
        state.skin = value
      end)
    elseif tab == "data" then
      settings_panel(ctx, "数据备份 / 导入导出")
      settings_caption(ctx, "导出目录")
      state.dataio_dir = state.dataio_dir or DataIO.default_export_dir()
      if reaper.ImGui_SetNextItemWidth then reaper.ImGui_SetNextItemWidth(ctx, w) end
      local dc, new_dir = reaper.ImGui_InputText(ctx, "##dataio_dir", state.dataio_dir or "")
      if dc then state.dataio_dir = new_dir end
      if reaper.ImGui_Dummy then reaper.ImGui_Dummy(ctx, 1, S.xs) end
      settings_grid(ctx, {
        { "导出数据", "export", false, "data_export" },
        { "导入数据", "import", false, "data_import" },
      }, 2, w, function(value)
        if value == "export" then
          local _, msg = DataIO.export_all(state.dataio_dir)
          state.message = msg
        else
          state.import_confirm = true
        end
      end)
      if state.import_confirm then
        settings_caption(ctx, "导入会覆盖当前收藏、别名、覆盖、使用统计、集合、标签和合并，请确认。")
        settings_grid(ctx, {
          { "确认导入（覆盖）", "confirm", true, "confirm_import" },
          { "取消", "cancel", false, "cancel_import" },
        }, 2, w, function(value)
          if value == "confirm" then
            local ok, msg = DataIO.import_all(state.dataio_dir)
            state.message = msg
            state.import_confirm = false
            if ok then
              state.quick_filter = "all"
              state.favorites_only = false
              state.selected = {}
              refresh_all(state)
            end
          else
            state.import_confirm = false
          end
        end)
      end

      settings_panel(ctx, "管理")
      settings_grid(ctx, {
        { "管理集合…", "collections", false, "manage_collections" },
        { "重建外部图库索引", "rebuild", false, "rebuild_index" },
        { "导入外部缩略图", "import_ext", false, "import_external" },
        { "清空使用统计", "clear_usage", false, "clear_usage" },
      }, 2, w, function(value)
        if value == "collections" then
          settings_close(ctx)
          state.open_collection_popup = true
        elseif value == "rebuild" then
          Store.rebuild_external_index()
          state.message = "已重建外部缩略图索引（含 ReaPrettyBrowser 常见目录）"
          state.refilter = true
        elseif value == "import_ext" then
          local _, msg = Import.import_all(state.plugins or {}, { overwrite = false })
          state.message = msg
          state.refilter = true
        else
          push_undo(state, "清空使用统计")
          Usage.clear()
          state.quick_filter = "all"
          state.message = "已清空使用统计"
          state.refilter = true
        end
      end)
    elseif tab == "crash" then
      local quarantine = CrashGuard.entries()
      settings_panel(ctx, "已隔离的插件（" .. tostring(#quarantine) .. "）")
      if #quarantine == 0 then
        settings_caption(ctx, "暂无被隔离的插件")
      else
        for i, entry in ipairs(quarantine) do
          local kind = entry.builtin and "内置" or (entry.manual and "手动" or "崩溃")
          local prefix = "[" .. kind .. "] "
          local text = prefix .. (entry.name ~= "" and entry.name or entry.ident)
            .. "  ·  " .. (entry.reason or "加载崩溃")
          local ps = font(ctx, "small")
          local tag_col = entry.builtin and C.warning
            or (entry.manual and C.accent or C.red)
          text_colored(ctx, tag_col, "[" .. kind .. "]")
          if reaper.ImGui_SameLine then reaper.ImGui_SameLine(ctx, 0, S.sm) end
          local name_text = (entry.name ~= "" and entry.name or entry.ident)
            .. "  ·  " .. (entry.reason or "加载崩溃")
          text_colored(ctx, C.text, fit_text(ctx, name_text, math.max(80, w - 140)))
          unfont(ctx, ps)
          if reaper.ImGui_SameLine then
            reaper.ImGui_SameLine(ctx, math.max(0, w - 76), S.sm)
          end
          if ghost_button(ctx, "解除##crash_quarantine_" .. tostring(i), 64, 24) then
            state.crash_clear_ident = entry.ident
            state.crash_clear_name = entry.name
          end
          if reaper.ImGui_Dummy then reaper.ImGui_Dummy(ctx, 1, S.xs) end
        end
        if state.crash_clear_ident and state.crash_clear_ident ~= "" then
          settings_caption(ctx, "解除后下次抓取会再次加载该插件；若仍导致崩溃会被重新隔离。")
          settings_grid(ctx, {
            { "确认解除", "confirm", true, "confirm_quarantine" },
            { "取消解除", "cancel", false, "cancel_quarantine" },
          }, 2, w, function(value)
            if value == "confirm" then
              CrashGuard.remove({ ident = state.crash_clear_ident, name = state.crash_clear_name })
              state.message = "已解除隔离：" .. tostring(state.crash_clear_name or state.crash_clear_ident)
              state.crash_clear_ident, state.crash_clear_name = "", ""
              refresh_all(state)
            else
              state.crash_clear_ident, state.crash_clear_name = "", ""
            end
          end)
        end
      end
      settings_panel(ctx, "说明")
      settings_caption(ctx, "内置隔离来自已知的启动崩溃插件；解除后仍会重新校验。")
      settings_caption(ctx, "右键插件卡片可手动加入或解除隔离；隔离插件仍然显示，但不能从浏览器加载，也不会被批量抓取。")
    end
  end
  if has_child then reaper.ImGui_EndChild(ctx) end
  if nvar > 0 and reaper.ImGui_PopStyleVar then reaper.ImGui_PopStyleVar(ctx, nvar) end
  pop_colors(ctx, content_colors)
  if reaper.ImGui_Separator then reaper.ImGui_Separator(ctx) end
  local close_w = 88
  settings_caption(ctx, "更改会自动保存")
  if reaper.ImGui_SameLine then
    reaper.ImGui_SameLine(ctx, math.max(0, body_w - close_w), S.sm)
  end
  if ghost_button(ctx, "关闭##settings_close", close_w, 30) then
    settings_close(ctx)
  end
  if reaper.ImGui_EndPopup then reaper.ImGui_EndPopup(ctx) end
end

-- Compact command dropdown. Keep only commands that are not already one click
-- away in the toolbar/capture menus.
local function command_list(state)
  return {
    { label = "刷新插件列表", run = function() state.rescan = true end },
    { label = "重置全部筛选", run = function() Common.reset_filters(state) end },
    { label = "切换浏览 / 管理模式", run = function()
      state.browse_mode = state.browse_mode == "manage" and "browse" or "manage"
      state.refilter = true
    end },
    { label = "打开设置", run = function() state.open_settings = true end },
    { label = "管理集合", run = function() state.open_collection_popup = true end },
    { label = "撤销上一次操作", run = function() undo_last(state) end },
    { label = "清除多选", run = function() clear_selected(state) end },
  }
end

local function draw_command_palette(ctx, state)
  if state.open_command_palette then
    if reaper.ImGui_OpenPopup then reaper.ImGui_OpenPopup(ctx, "##command_popup") end
    state.open_command_palette = false
    state.command_query = ""
    state.command_focus = true
  end
  if not reaper.ImGui_BeginPopup then return end
  if reaper.ImGui_SetNextWindowPos and state.command_anchor then
    local x = state.command_anchor.x - 320
    if state.command_anchor.left and x < state.command_anchor.left then x = state.command_anchor.left end
    reaper.ImGui_SetNextWindowPos(ctx, x, state.command_anchor.y)
  end
  if reaper.ImGui_SetNextWindowSize then
    reaper.ImGui_SetNextWindowSize(ctx, 320, 360)
  end
  if not reaper.ImGui_BeginPopup(ctx, "##command_popup") then return end
  Skin.popup(ctx)
  local pt = font(ctx, "title")
  text_colored(ctx, C.text, "命令")
  unfont(ctx, pt)
  settings_caption(ctx, "输入以筛选")
  if reaper.ImGui_Separator then reaper.ImGui_Separator(ctx) end
  if reaper.ImGui_SetNextItemWidth then reaper.ImGui_SetNextItemWidth(ctx, -1) end
  if state.command_focus then
    if reaper.ImGui_SetKeyboardFocusHere then pcall(reaper.ImGui_SetKeyboardFocusHere, ctx, 0) end
    state.command_focus = false
  end
  local changed, txt = reaper.ImGui_InputText(ctx, "##command_query", state.command_query or "")
  if changed then state.command_query = txt end
  local q = Config.search_norm(state.command_query or "")
  local shown = 0
  for i, cmd in ipairs(command_list(state)) do
    if q == "" or Config.search_norm(cmd.label):find(q, 1, true) then
      shown = shown + 1
      if reaper.ImGui_Selectable(ctx, cmd.label .. "##cmd_" .. i, false, sel_flags) then
        settings_close(ctx)
        cmd.run()
        break
      end
    end
  end
  if shown == 0 then
    local ps = font(ctx, "small")
    text_colored(ctx, C.text_muted, "没有匹配的命令")
    unfont(ctx, ps)
  end
  if reaper.ImGui_Separator then reaper.ImGui_Separator(ctx) end
  local ps = font(ctx, "small")
  text_colored(ctx, C.text_muted, "点击外部关闭")
  unfont(ctx, ps)
  if reaper.ImGui_EndPopup then reaper.ImGui_EndPopup(ctx) end
end

local function handle_shortcuts(ctx, state)
  Shortcuts.handle(ctx, state, {
    undo = function() undo_last(state) end,
    selected_count = function() return selected_count(state) end,
    clear_selected = function() clear_selected(state) end,
    activate = function(p)
      if state.browse_mode == "manage" then toggle_selected(state, p)
      else local ok, msg = insert_plugin(p, state); state.message = msg end
    end,
    favorite = function(p)
      set_favorite(p, not p.favorite)
      invalidate_data(state)
      state.message = (p.favorite and "已收藏：" or "已取消收藏：") .. Catalog.display_name(p)
    end,
  })
end

function M.draw(ctx, state)
  sync_flags()
  Skin.background(ctx)
  hover_state.hovered = false
  handle_shortcuts(ctx, state)
  draw_alias_popup(ctx, state)
  draw_tags_popup(ctx, state)
  draw_collections_popup(ctx, state)
  draw_command_palette(ctx, state)
  draw_settings_popup(ctx, state)

  local avail = content_width(ctx)
  local sidebar_w = state.sidebar_collapsed and 58 or Layout.sidebar_width(avail)

  local sidebar_colors = push_colors(ctx, {
    { reaper.ImGui_Col_ChildBg, C.sidebar_bg },
  })
  local sidebar_flags = (reaper.ImGui_ChildFlags_Borders and reaper.ImGui_ChildFlags_Borders()) or child_flags
  local sidebar_open = reaper.ImGui_BeginChild(ctx, "fx_sidebar", sidebar_w, 0, sidebar_flags)
  if sidebar_open then
    if state.sidebar_collapsed then draw_sidebar_collapsed(ctx, state)
    else draw_sidebar(ctx, state) end
  end
  reaper.ImGui_EndChild(ctx)
  pop_colors(ctx, sidebar_colors)

  reaper.ImGui_SameLine(ctx, 0, S.md)
  -- 主面板不显示边框，但必须显式启用 WindowPadding，否则内容会贴边、
  -- 右侧统计文字会被裁切，而且和左侧带边框面板的内边距不一致。
  local main_flags = child_flags
  if reaper.ImGui_ChildFlags_AlwaysUseWindowPadding then
    main_flags = reaper.ImGui_ChildFlags_AlwaysUseWindowPadding()
  end
  local main_open = reaper.ImGui_BeginChild(ctx, "fx_main", 0, 0, main_flags)
  if main_open then
    draw_header(ctx, state)
    draw_filters(ctx, state)
    draw_actions(ctx, state)
    local grid_open = reaper.ImGui_BeginChild(ctx, "fxgrid_scroll", 0, 0, child_flags)
    if grid_open then
      draw_grid_area(ctx, state)
    end
    reaper.ImGui_EndChild(ctx)
  end
  reaper.ImGui_EndChild(ctx)

  local over_tooltip = false
  if not hover_state.hovered then
    if tooltip_state.rect and reaper.ImGui_GetMousePos then
      local mx, my = reaper.ImGui_GetMousePos(ctx)
      local r = tooltip_state.rect
      if mx and my then
        over_tooltip = mx >= r[1] and mx <= r[3] and my >= r[2] and my <= r[4]
      end
    end
    if not over_tooltip then
      hover_state.ident, hover_state.plugin = nil, nil
      hover_state.rect = nil
      tooltip_state.rect = nil
    end
  end
  if state.tooltip_enabled ~= false and (hover_state.hovered or over_tooltip)
    and hover_state.plugin then
    local ready = true
    if reaper.ImGui_GetTime then
      local delay = tonumber(state.tooltip_delay) or TIP_DELAY
      ready = ((reaper.ImGui_GetTime(ctx) or 0) - hover_state.since) >= delay
    end
    if ready then draw_detail_tooltip(ctx, hover_state.plugin)
    else tooltip_state.rect = nil end
  elseif state.tooltip_enabled == false then
    hover_state.ident, hover_state.plugin, hover_state.rect = nil, nil, nil
    tooltip_state.rect = nil
  end
end

return M
