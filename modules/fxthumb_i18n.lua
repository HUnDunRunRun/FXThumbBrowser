-- Bilingual UI support. Default is Chinese; setting language="en" translates
-- displayed text through a dictionary + longest-first phrase fallback.
local M = { lang = "zh", installed = false }

local EN = {
  ["  [当前]"] = "  [current]",
  [" · 已隔离"] = " · Quarantined",
  ["个插件"] = "plugins",
  ["个插件加入集合："] = " plugin(s) to collection: ",
  ["个插件，可把所选加入集合"] = " plugin(s); you can add the selection to a collection",
  ["个数据文件"] = "data files",
  ["个数据文件到 "] = "data files to ",
  [" 列"] = " columns",
  [" 张"] = " thumbnails",
  [" 组"] = " groups",
  [" 项"] = " items",
  ["张"] = "thumbnails",
  ["张已有缩略图（960px）"] = " existing thumbnails (960px)",
  ["组"] = "groups",
  ["组）"] = "groups)",
  ["项"] = "items",
  ["0.1 秒"] = "0.1 s",
  ["0.3 秒"] = "0.3 s",
  ["0.6 秒"] = "0.6 s",
  ["FX 浏览器"] = "FX Browser",
  ["REAPER 元数据"] = "REAPER metadata",
  ["VST2 版本在插件初始化阶段 abort，VST3 版本正常"] = "VST2 aborts during plugin initialization; VST3 works",
  ["VST3 初始化时插件内部 abort，导致 REAPER SIGABRT"] = "Plugin aborts internally during VST3 init, causing REAPER SIGABRT",
  ["‹ 收起侧栏"] = "‹ Collapse sidebar",
  ["★ 取消收藏"] = "★ Unfavorite",
  ["★ 收藏"] = "★ Favorite",
  ["☆ 收藏"] = "☆ Favorite",
  ["。请在设置里解除隔离后再试"] = ". Please unquarantine it in Settings and try again",
  ["」崩溃，已加入崩溃隔离；请在设置中查看原因或解除隔离后重试"] = "\" crashed; added to crash quarantine. Check the reason or unquarantine it in Settings and retry",
  ["上次抓取在「"] = "Last capture stopped at \"",
  ["不分组"] = "No grouping",
  ["从剪贴板粘贴图片"] = "Paste image from clipboard",
  ["任务锁竞争失败，请稍后重试"] = "Task lock contention; please try again later",
  ["任务锁被其他任务占用："] = "Task lock held by another task: ",
  ["使用场景"] = "Use case",
  ["使用场景："] = "Use case: ",
  ["插件厂商"] = "Vendor",
  ["已设为厂商 "] = "Vendor set to ",
  ["侧栏"] = "Sidebar",
  ["保存"] = "Save",
  ["保存名称"] = "Save name",
  ["允许联网识别类型"] = "Allow online type detection",
  ["全部"] = "All",
  ["全部厂商"] = "All vendors",
  ["全部插件"] = "All plugins",
  ["全部用途"] = "All use cases",
  ["全部类型"] = "All types",
  ["关闭"] = "Close",
  ["内置"] = "Built-in",
  ["内置隔离来自已知的启动崩溃插件；解除后仍会重新校验。"] = "Built-in isolation covers known startup-crash plugins; it will be revalidated after removal.",
  ["写入失败："] = "Write failed: ",
  ["切换浏览 / 管理模式"] = "Toggle Browse / Manage mode",
  ["删除"] = "Delete",
  ["删除集合"] = "Delete collection",
  ["刷新插件列表"] = "Refresh plugin list",
  ["刷新"] = "Refresh",
  ["停止联网"] = "Stop online detection",
  ["联网识别"] = "Online detection",
  ["抓取 ▾"] = "Capture ▾",
  ["视图 ▾"] = "View ▾",
  ["抓取当前 FX"] = "Capture current FX",
  ["管理模式"] = "Manage",
  ["解除"] = "Unquarantine",
  ["剪贴板里没有 PNG 图像: "] = "No PNG image in clipboard: ",
  ["功能类型"] = "Function type",
  ["加入多选"] = "Add to selection",
  ["加入所选"] = "Add to selection",
  ["加入隔离（保留显示，禁止浏览器加载）"] = "Quarantine (keep visible, block browser loading)",
  ["加入集合"] = "Add to collection",
  ["加载崩溃"] = "Load crash",
  ["加载插件时导致 REAPER 崩溃（上次抓取 #"] = "Loading this plugin crashed REAPER (last capture #",
  ["加载时崩溃"] = "Load crash",
  ["单击插入 · 右键管理"] = "Click to insert · Right-click to manage",
  ["卡片提示"] = "Card tooltips",
  ["厂商"] = "Vendor",
  ["取消"] = "Cancel",
  ["取消多选"] = "Clear selection",
  ["取消解除"] = "Cancel unquarantine",
  ["取消跳过"] = "Cancel skip",
  ["右键插件卡片可手动加入或解除隔离；隔离插件仍然显示，但不能从浏览器加载，也不会被批量抓取。"] = "Right-click a plugin card to manually quarantine or unquarantine it; quarantined plugins remain visible but cannot be loaded from the browser or batch-captured.",
  ["合并与隐藏格式"] = "Merge and hidden formats",
  ["合并失败"] = "Merge failed",
  ["合并所选 ("] = "Merge selected (",
  ["合并所选插件"] = "Merge selected plugins",
  ["合并插件"] = "Merge plugins",
  ["名称"] = "Name",
  ["名称不能为空"] = "Name cannot be empty",
  ["命令"] = "Commands",
  ["在管理模式中点击卡片可多选"] = "Click cards in Manage mode to multi-select",
  ["基础名 + 厂商"] = "Base name + vendor",
  ["备份、导入或维护本工具的本地数据。"] = "Back up, import, or maintain this tool's local data.",
  ["外部缩略图导入完成：导入 %d，跳过 %d，歧义 %d，未匹配 %d"] = "External thumbnail import complete: imported %d, skipped %d, ambiguous %d, unmatched %d",
  ["外部缩略图导入完成：导入 "] = "External thumbnail import complete: imported ",
  ["，跳过 "] = ", skipped ",
  ["，歧义 "] = ", ambiguous ",
  ["，未匹配 "] = ", unmatched ",
  ["大 115%"] = "Large 115%",
  ["大类"] = "Category",
  ["失败"] = "Failed",
  ["失败 "] = "Failed ",
  ["完成"] = "Done",
  ["导入会覆盖当前收藏、别名、覆盖、使用统计、集合、标签和合并，请确认。"] = "Import will overwrite current favorites, aliases, overrides, usage stats, collections, tags, and merges. Please confirm.",
  ["导入外部缩略图"] = "Import external thumbnails",
  ["导入数据"] = "Import data",
  ["导出失败："] = "Export failed: ",
  ["导出数据"] = "Export data",
  ["导出目录"] = "Export directory",
  ["小 90%"] = "Small 90%",
  ["崩溃"] = "Crash",
  ["已从剪贴板保存缩略图"] = "Thumbnail saved from clipboard",
  ["已保存 "] = "Saved ",
  ["已停止联网识别"] = "Online detection stopped",
  ["已删除集合："] = "Collection deleted: ",
  ["已加入隔离："] = "Quarantined: ",
  ["已加入集合："] = "Added to collection: ",
  ["已取消收藏："] = "Removed from favorites: ",
  ["已合并 "] = "Merged ",
  ["已导入 "] = "Imported ",
  ["已导出 "] = "Exported ",
  ["已恢复自动识别："] = "Restored auto-detection: ",
  ["已把 "] = "Added ",
  ["已拆分 "] = "Split ",
  ["已插入 "] = "Inserted ",
  ["已撤销："] = "Undone: ",
  ["已收藏："] = "Added to favorites: ",
  ["已新建集合："] = "Created collection: ",
  ["已更新跳过列表"] = "Skip list updated",
  ["已有后台任务在运行：%s（pid %s）"] = "A background task is already running: %s (pid %s)",
  ["已有后台任务在运行："] = "A background task is already running: ",
  ["（pid "] = " (pid ",
  ["已有批量任务在运行"] = "A batch task is already running",
  ["已添加标签："] = "Added tag: ",
  ["已清空使用统计"] = "Usage stats cleared",
  ["已清除多选"] = "Selection cleared",
  ["已清除缩略图"] = "Thumbnail cleared",
  ["已移除标签："] = "Removed tag: ",
  ["已解除隔离："] = "Unquarantined: ",
  ["已设为 "] = "Set to ",
  ["已跳过并加入跳过清单："] = "Skipped and added to skip list: ",
  ["已选 "] = "Selected ",
  ["已重命名集合"] = "Collection renamed",
  ["已重建外部缩略图索引（含 ReaPrettyBrowser 常见目录）"] = "External thumbnail index rebuilt (including ReaPrettyBrowser folders)",
  ["已隔离"] = "Quarantined",
  ["已隔离的插件（"] = "Quarantined plugins (",
  ["已隔离，禁止浏览器加载 · 右键解除"] = "Quarantined; browser loading blocked · right-click to unquarantine",
  ["已隔离："] = "Quarantined: ",
  ["常用"] = "Frequent",
  ["常规"] = "General",
  ["开始联网校对类型：共 "] = "Starting online type check: ",
  ["开始重抓 "] = "Starting recapture ",
  ["当前平台暂不支持自动抓图（仅 macOS），可使用“剪贴板贴图”手动补图"] = "Automatic capture is only supported on macOS; use \"Paste image from clipboard\" to add thumbnails manually",
  ["当前没有正在抓取的插件"] = "No plugin is currently being captured",
  ["当前脚本已有后台任务："] = "This script already has a background task: ",
  ["当前轨道没有打开的浮动 FX 窗口"] = "The current track has no open floating FX window",
  ["当前选中轨道"] = "Selected track",
  ["当前："] = "Current: ",
  ["待分类"] = "Needs category",
  ["待补图"] = "Needs thumbnail",
  ["待识别"] = "Needs detection",
  ["快速访问"] = "Quick access",
  ["恢复自动识别"] = "Restore auto-detection",
  ["悬停显示详情提示"] = "Show hover detail tooltip",
  ["成功"] = "Success",
  ["截图失败"] = "Screenshot failed",
  ["截图失败："] = "Screenshot failed: ",
  ["截图文件异常"] = "Screenshot file invalid",
  ["截图超时"] = "Screenshot timed out",
  ["手动"] = "Manual",
  ["手动指定"] = "Manual",
  ["手动隔离"] = "Manual quarantine",
  ["手动隔离：用户选择不在浏览器中加载"] = "Manual quarantine: user chose not to load in browser",
  ["打开设置"] = "Open settings",
  ["批量加标签"] = "Batch add tag",
  ["批量完成：成功 "] = "Batch complete: success ",
  ["批量抓取已开始"] = "Batch capture started",
  ["批量抓取已暂停，可在“抓取”菜单继续"] = "Batch capture paused; resume from the Capture menu",
  ["批量抓取时跳过"] = "Skip during batch capture",
  ["批量抓取缺失缩略图"] = "Batch capture missing thumbnails",
  ["批量添加标签"] = "Batch add tags",
  ["找不到 FX 窗口边界（x="] = "FX window bounds not found (x=",
  ["找不到导出清单："] = "Export manifest not found: ",
  ["找不到浮动 FX 窗口"] = "Floating FX window not found",
  ["抓取 "] = "Capture ",
  ["拆分合并"] = "Unmerge",
  ["拆分合并组"] = "Ungroup merge",
  ["拆分失败"] = "Unmerge failed",
  ["按厂商分组"] = "Group by vendor",
  ["按类型分组"] = "Group by type",
  ["排序："] = "Sort: ",
  ["控制类插件加载阶段曾导致 REAPER 崩溃"] = "This control plugin crashed REAPER during loading",
  ["提示延迟 "] = "Tooltip delay ",
  ["插件做什么"] = "What this plugin does",
  ["插件加载时曾导致 REAPER 崩溃"] = "This plugin crashed REAPER while loading",
  ["插件已隔离，不能从浏览器加载："] = "Plugin is quarantined and cannot be loaded from the browser: ",
  ["插件库"] = "Plugin Library",
  ["插件类型"] = "Plugin type",
  ["插入其他格式"] = "Insert other formats",
  ["插入到新轨道"] = "Insert on new track",
  ["插入到轨道"] = "Insert on track",
  ["插入失败："] = "Insert failed: ",
  ["插入目标轨道"] = "Insert target track",
  ["搜索厂商…"] = "Search vendors...",
  ["搜索插件 / 厂商 / 类型"] = "Search plugins / vendors / types",
  ["撤销上一次操作"] = "Undo last action",
  ["操作"] = "Actions",
  ["数据"] = "Data",
  ["数据备份 / 导入导出"] = "Data backup / import-export",
  ["新建集合"] = "New collection",
  ["新建集合失败"] = "Failed to create collection",
  ["无法写入临时脚本"] = "Failed to write temporary script",
  ["无法写入导出清单："] = "Failed to write export manifest: ",
  ["无法写入截图任务脚本"] = "Failed to write capture job script",
  ["无法写入截图辅助脚本"] = "Failed to write capture helper script",
  ["无输出，请检查 REAPER 的屏幕录制权限"] = "No output; check REAPER's screen recording permission",
  ["显示"] = "Display",
  ["显示已合并的隐藏格式"] = "Show merged hidden formats",
  ["暂停抓取"] = "Pause capture",
  ["暂无标签"] = "No tags",
  ["暂无被隔离的插件"] = "No quarantined plugins",
  ["暂无集合，先创建集合"] = "No collections; create one first",
  ["暂无预览 · 右键卡片可抓取"] = "No preview · Right-click card to capture",
  ["暂无预览 · 点击插入"] = "No preview · Click to insert",
  ["更改会自动保存"] = "Changes save automatically",
  ["最近"] = "Recent",
  ["最近 "] = "Recent ",
  ["未使用"] = "Unused",
  ["未知厂商"] = "Unknown vendor",
  ["未识别"] = "Unrecognized",
  ["本地规则"] = "Local rules",
  ["查看并解除所有被隔离的插件。"] = "View and remove all quarantined plugins.",
  ["查询的这个插件"] = "Look up this plugin",
  ["标准 100%"] = "Normal 100%",
  ["标签"] = "Tags",
  ["标签不存在"] = "Tag does not exist",
  ["标签不能为空"] = "Tag cannot be empty",
  ["格式"] = "Format",
  ["模拟硬件 · 暖灰"] = "Hardware · Warm Grey",
  ["模拟硬件 · 暖灰面板"] = "Hardware · Warm Grey Panel",
  ["模拟硬件 · 暗黑机架"] = "Hardware · Dark Rack",
  ["次"] = "times",
  ["正在联网识别："] = "Running online detection: ",
  ["正在重抓已有缩略图（960px）：共 "] = "Recapturing existing thumbnails (960px): ",
  ["每次新建轨道"] = "New track every time",
  ["没有匹配的厂商"] = "No matching vendors",
  ["没有匹配的命令"] = "No matching commands",
  ["没有可撤销的操作"] = "Nothing to undo",
  ["没有已抓取的缩略图"] = "No captured thumbnails",
  ["没有待联网识别的插件（已校对的可在卡片右键单独重查）"] = "No plugins need online detection (verified ones can be rechecked from the card context menu)",
  ["浏览器设置"] = "Browser Settings",
  ["浏览模式"] = "Browse mode",
  ["浏览模式与侧栏显示请直接在顶部工具栏和侧边栏切换。"] = "Switch browse mode and sidebar display directly from the top toolbar and sidebar.",
  ["液态玻璃 · 浅色"] = "Liquid Glass · Light",
  ["液态玻璃 · 深色"] = "Liquid Glass · Dark",
  ["添加标签"] = "Add tag",
  ["清单中没有可导入的数据文件"] = "No importable data files in manifest",
  ["清单包含未知文件："] = "Manifest contains unknown files: ",
  ["清单格式不支持"] = "Unsupported manifest format",
  ["清空使用统计"] = "Clear usage stats",
  ["清除多选"] = "Clear selection",
  ["清除缩略图"] = "Clear thumbnail",
  ["点击外部关闭"] = "Click outside to close",
  ["用"] = "use",
  ["用途"] = "Use case",
  ["界面与数据设置 · 自动保存 · 点击外部或按 Esc 关闭"] = "Interface and data settings · auto-saved · click outside or press Esc to close",
  ["界面字体缩放"] = "Interface font scale",
  ["界面语言"] = "Interface language",
  ["界面皮肤"] = "Interface skin",
  ["语言更改会立即应用。"] = "Language changes apply immediately.",
  ["确认导入（覆盖）"] = "Confirm import (overwrite)",
  ["确认解除"] = "Confirm unquarantine",
  ["移除标签"] = "Remove tag",
  ["移除标签："] = "Remove tag: ",
  ["第一个轨道"] = "First track",
  ["第一个轨道（当前为空，将新建）"] = "First track (currently empty; will create one)",
  ["第一条命中即返回"] = "Return on first match",
  ["管理"] = "Manage",
  ["管理集合"] = "Manage collections",
  ["管理集合…"] = "Manage collections...",
  ["类型"] = "Type",
  ["类型分类"] = "Type classification",
  ["经典 Pro Tools"] = "Classic Pro Tools",
  ["给这个插件起一个你好记的名字："] = "Give this plugin a name you'll remember: ",
  ["继续抓取"] = "Resume capture",
  ["编辑标签"] = "Edit tags",
  ["编辑标签…"] = "Edit tags...",
  ["缩略图升级任务等待中：停止播放后自动重抓已有缩略图"] = "Thumbnail upgrade queued: recapture after playback stops",
  ["缩略图升级完成：成功 "] = "Thumbnail upgrade complete: success ",
  ["缺少 ReaImGui。请先用 ReaPack 安装 ReaImGui 扩展。"] = "ReaImGui is missing. Install the ReaImGui extension via ReaPack first.",
  ["缺少数据文件："] = "Missing data file: ",
  ["网格列数"] = "Grid columns",
  ["联网校对公司官网"] = "Check vendor website online",
  ["联网识别 "] = "Online detection ",
  ["联网识别完成：找到 "] = "Online detection complete: found ",
  ["联网识别已在设置中关闭"] = "Online detection is disabled in Settings",
  ["联网识别正在进行，请稍候或先停止"] = "Online detection is running; wait or stop it first",
  ["联网识别类型"] = "Online type detection",
  ["联网识别类型 / 用途"] = "Online type / use case detection",
  ["自动"] = "Auto",
  ["自动合并同插件多格式"] = "Auto-merge multiple formats of the same plugin",
  ["自动重抓未开始："] = "Auto recapture not started: ",
  ["至少选择两个插件才能合并"] = "Select at least two plugins to merge",
  ["解除后下次抓取会再次加载该插件；若仍导致崩溃会被重新隔离。"] = "After removal, the plugin will be loaded again on the next capture; if it still crashes, it will be quarantined again.",
  ["解除隔离"] = "Unquarantine",
  ["设置别名"] = "Set alias",
  ["设置别名…"] = "Set alias...",
  ["识别："] = "Detected: ",
  ["该插件不在合并组中"] = "This plugin is not in a merge group",
  ["该插件已被崩溃隔离："] = "This plugin is quarantined after a crash: ",
  ["说明"] = "Description",
  ["请先在管理模式中选择插件"] = "Select plugins in Manage mode first",
  ["请先选中一个轨道"] = "Select a track first",
  ["请在停止播放/录音后再批量抓取"] = "Stop playback/recording before batch capture",
  ["请填写导入目录"] = "Enter an import directory",
  ["请填写导出目录"] = "Enter an export directory",
  ["请至少选择两个插件"] = "Select at least two plugins",
  ["调整网格密度、提示、合并与字体缩放。"] = "Adjust grid density, tooltips, merging, and font scaling.",
  ["跳过"] = "Skip",
  ["跳过当前"] = "Skip current",
  ["跳过项：仅显示"] = "Skipped items: only",
  ["跳过项：全部"] = "Skipped items: all",
  ["跳过项：隐藏"] = "Skipped items: hide",
  ["输入以筛选"] = "Type to filter",
  ["选中轨道"] = "Selected track",
  ["选中轨道（当前无选中，将新建）"] = "Selected track (none selected; will create one)",
  ["选择点击插件卡片时插入到哪条轨道。"] = "Choose which track receives a plugin when you click its card.",
  ["重命名"] = "Rename",
  ["重命名失败"] = "Rename failed",
  ["重命名集合"] = "Rename collection",
  ["重建外部图库索引"] = "Rebuild external thumbnail index",
  ["重抓 "] = "Recapture ",
  ["重抓完成：成功 "] = "Recapture complete: success ",
  ["重抓已有缩略图"] = "Recapture existing thumbnails",
  ["重抓缩略图 "] = "Recapture thumbnail ",
  ["重新抓取完成：成功 "] = "Recapture complete: success ",
  ["重新抓取这张卡片（覆盖）"] = "Recapture this card (overwrite)",
  ["重置"] = "Reset",
  ["重置全部筛选"] = "Reset all filters",
  ["错误"] = "Error",
  ["长条/闪烁"] = "Strip/Flicker",
  ["隔离"] = "Quarantine",
  ["集合不存在："] = "Collection does not exist: ",
  ["集合名称不能为空"] = "Collection name cannot be empty",
  ["集合已存在："] = "Collection already exists: ",
  ["默认"] = "Default",
  ["（共 "] = " (total ",
  ["（可手动点“重抓已有缩略图”）"] = " (or use \"Recapture existing thumbnails\")",
  ["（已尝试恢复原数据）"] = " (attempted to restore original data)",
  ["，失败 "] = ", failed ",
  ["，未识别 "] = ", unrecognized ",
}

local PHRASES = {}
for k, v in pairs(EN) do
  -- Single-character strings are only replaced on exact matches; phrase
  -- replacement uses longer fragments so dynamic messages translate cleanly.
  if #k >= 4 then PHRASES[#PHRASES + 1] = { k, v } end
end
table.sort(PHRASES, function(a, b) return #a[1] > #b[1] end)

local PUNCT = {
  { "：", ": " }, { "，", ", " }, { "。", ". " }, { "（", " (" },
  { "）", ")" }, { "「", "\"" }, { "」", "\"" }, { "“", "\"" },
  { "”", "\"" }, { "、", ", " }, { "；", "; " }, { "！", "! " },
  { "？", "? " },
}

local function replace_plain(s, from, to)
  local out, pos = {}, 1
  while true do
    local i, j = s:find(from, pos, true)
    if not i then
      out[#out + 1] = s:sub(pos)
      break
    end
    out[#out + 1] = s:sub(pos, i - 1)
    out[#out + 1] = to
    pos = j + 1
  end
  return table.concat(out)
end

local function translate_base(base)
  local hit = EN[base]
  if hit then return hit end
  local out = base
  for i = 1, #PHRASES do
    local p = PHRASES[i]
    if out:find(p[1], 1, true) then
      out = replace_plain(out, p[1], p[2])
    end
  end
  for i = 1, #PUNCT do
    out = replace_plain(out, PUNCT[i][1], PUNCT[i][2])
  end
  return out
end

function M.set(lang)
  M.lang = lang == "en" and "en" or "zh"
  return M.lang
end

function M.t(s)
  if M.lang ~= "en" or type(s) ~= "string" or s == "" then return s end
  local pos = s:find("##", 1, true)
  local base, suffix = s, ""
  if pos then
    base = s:sub(1, pos - 1)
    suffix = s:sub(pos)
  end
  if base == "" then return s end
  local translated = translate_base(base)
  if translated == base then return s end
  return translated .. suffix
end

-- Wrap ReaImGui display entry points once. Measurement helpers in Common
-- translate independently so layout stays consistent.
function M.install()
  if M.installed then return true end
  local function wrap(name, index)
    local orig = reaper[name]
    if type(orig) ~= "function" then return end
    reaper[name] = function(...)
      local args = table.pack(...)
      if type(args[index]) == "string" then
        args[index] = M.t(args[index])
      end
      return orig(table.unpack(args, 1, args.n))
    end
  end
  wrap("ImGui_Text", 2)
  wrap("ImGui_TextColored", 3)
  wrap("ImGui_TextDisabled", 2)
  wrap("ImGui_TextWrapped", 2)
  wrap("ImGui_TextUnformatted", 2)
  wrap("ImGui_Button", 2)
  wrap("ImGui_SmallButton", 2)
  wrap("ImGui_Selectable", 2)
  wrap("ImGui_MenuItem", 2)
  wrap("ImGui_BeginMenu", 2)
  wrap("ImGui_BeginPopup", 2)
  wrap("ImGui_OpenPopup", 2)
  wrap("ImGui_BeginCombo", 2)
  wrap("ImGui_InputText", 2)
  wrap("ImGui_InputTextWithHint", 2)
  wrap("ImGui_Checkbox", 2)
  wrap("ImGui_RadioButton", 2)
  wrap("ImGui_LabelText", 2)
  wrap("ImGui_SetTooltip", 2)
  wrap("ImGui_BulletText", 2)
  wrap("ImGui_DrawList_AddText", 5)
  -- BeginCombo preview text is an additional visible argument.
  if reaper.ImGui_BeginCombo and not M._begin_combo_wrapped then
    local combo = reaper.ImGui_BeginCombo
    reaper.ImGui_BeginCombo = function(ctx, label, preview, flags)
      if type(preview) == "string" then preview = M.t(preview) end
      if type(label) == "string" then label = M.t(label) end
      return combo(ctx, label, preview, flags)
    end
    M._begin_combo_wrapped = true
  end
  -- MenuItem shortcut strings can also be visible; translate when present.
  if reaper.ImGui_MenuItem and not M._menu_item_wrapped then
    local item = reaper.ImGui_MenuItem
    reaper.ImGui_MenuItem = function(ctx, label, shortcut, selected, enabled)
      if type(shortcut) == "string" then shortcut = M.t(shortcut) end
      return item(ctx, label, shortcut, selected, enabled)
    end
    M._menu_item_wrapped = true
  end
  M.installed = true
  return true
end

return M
