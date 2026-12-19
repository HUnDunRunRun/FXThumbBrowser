# FX Thumb Browser for REAPER

[中文](README.md) | [English](README.en.md)

一个可停靠的 ReaImGui 可视化插件浏览器。用缩略图卡片代替记插件名，点卡片直接插入选中轨道。浮动运行时窗口保持置顶，REAPER 最大化或进入全屏后仍显示在主窗口之上；停靠到 REAPER Docker 时按 Docker 顺序显示。

## 展示

![主界面](docs/screenshots/main.webp)

![浏览器设置](docs/screenshots/settings.webp)

![命令下拉](docs/screenshots/commands.webp)

> macOS 置顶说明：源码包自带一个很小的原生扩展 `native/reaper_fxthumb_window_arm64.dylib`，让未停靠窗口加入当前 macOS 全屏 Space（`NSWindowCollectionBehaviorCanJoinAllSpaces | FullScreenAuxiliary`）并使用浮动层级，避免 REAPER 进入原生全屏时浏览器被放到桌面 Space 或切回桌面。运行 `scripts/install.sh` 会把该扩展复制到 REAPER 的 `UserPlugins/`；**首次安装或更新扩展后需要重启 REAPER**。扩展未加载时脚本会自动退回 ReaImGui 的普通置顶。

环境：macOS Tahoe 26.7.3 / REAPER 7.86 / ReaImGui（已装）/ js_ReaScriptAPI（可选）。自动抓图目前仅支持 macOS；Windows/Linux 可正常浏览、插入、筛选与手动贴图。

## 安装

1. 把整个 `FXThumbBrowser` 文件夹复制到：
   `~/Library/Application Support/REAPER/Scripts/`
2. REAPER → Actions → Show action list → New action → Load ReaScript…
3. 选择 `FXThumbBrowser.lua` 并运行。
4. 建议右键工具栏 → Customize toolbar → Add…，把这个动作做成按钮。

## 首次使用

- 面板会列出全部已安装插件。卡片显示插件名、类型、格式、厂商；有缩略图的直接显示图片。
- 搜索框支持别名、插件名、厂商、功能类型和使用场景，搜索框末尾的 × 可一键清除当前搜索；“收藏”按钮、顶部“厂商”“用途”下拉和格式下拉都可以过滤。
- 左侧固定栏按**功能类型**（EQ / Compressor / Saturator / Distortion / Reverb / Delay 等）、**使用场景**（Guitar & Bass / Vocals / Mastering / Mixing 等）和**厂商**筛选，带数量；侧栏各分类可折叠，厂商列表支持关键词搜索。筛选栏的“视图”菜单可切换分组方式、排序方式以及浏览/管理模式，顶部“厂商”下拉可直接选择和搜索厂商。
- 快速访问默认折叠，展开后包含“全部插件 / 最近 / 常用 / 待补图 / 待分类”chip；侧栏左上角可收起，设置里可切换“跳过项（全部/隐藏/仅显示）”“仅显示待补图”“显示已合并的隐藏格式”“自动合并同插件多格式”。
- 同一插件的多个格式自动合并时，代表格式按固定优先级选择：`AU > AUi > VST3 > VST3i > VSTi > VST > CLAP > JS > 其他`；同优先级保持原扫描顺序。手动合并组也按此规则选代表，被隐藏的其他格式仍可通过右键“插入其他格式”插入。
- 分类拆成正交的两维：**功能类型**描述插件做什么，**使用场景**描述适合放在哪里；名称会按词语边界与短语关联自动识别使用场景，覆盖 vocal / vox / singer / de-esser、drum / kick / snare / percussion / 808/909、guitar / gtr / bass / amp / cab / pedal、synth / keys / keyboard / organ / hammond / rhodes / mellotron、piano / strings / brass 等全称和常见缩写，并处理 `Vox` 品牌与 `vox` 人声、`organic` 与 `organ` 等歧义。名称规则优先于 REAPER 元数据和页面文本。数据优先级为：手动指定 > 厂商官网结构化分类 > 本地确定性名称规则（如 Waves 产品族、具体型号/品牌）> REAPER 自带 `reaper-fxtags.ini`（`[category]`）> 联网产品页标题/描述 > 文本关键词；一个插件可同时命中多个功能类型和使用场景。
- **点卡片**：插入到当前选中轨道；没有选中轨道时自动新建。按住 Shift 点击会强制新建轨道；设置里可切换插入目标（选中轨道 / 第一个轨道 / 每次新建轨道）。卡片右上角小圆点为收藏，点击即可切换收藏且不会触发行插入。被隔离的插件仍显示在网格中，但卡片会压暗、红框并显示“已隔离”徽章，点击、回车和右键插入都会被阻止；可在卡片右键菜单手动加入/解除隔离。
- **多选与管理模式**：点击顶部“模式”切到管理，可点选多张卡片进行批量标签、加入集合、合并/取消合并和撤销；集合与标签会以小色点在卡片预览右下角显示。
- 右键卡片：
  - 收藏 / 取消收藏
  - 插件类型 / 使用场景 / 插件厂商：给这张卡片手动指定功能类型、使用场景或厂商，或恢复自动识别
  - 联网识别类型 / 用途：按厂商官网搜索并抓取产品页，修正功能类型和使用场景
  - 抓取这张卡片的缩略图（自动开一个临时轨加载插件并截图）
  - 从剪贴板粘贴图片（先截图到剪贴板，再贴给它）
  - 清除缩略图
  - 批量抓取时跳过
  - 设置别名（按你自己的记忆命名）
  - 合并所选插件 / 取消合并
  - 插入到新轨道 / 插入其他格式（合并组内）
  - 编辑标签、加入/移出集合
- **键盘**：`/` 或 `Ctrl+F` 聚焦搜索，方向键在网格中移动焦点，`Enter` 插入（管理模式下切换选择），`Space` 切换收藏，`Ctrl+K` 打开命令下拉，`F5` 刷新插件列表，`Delete` 清除多选，`Ctrl+Z` 撤销上一次操作。命令下拉精简为刷新、重置筛选、切换模式、打开设置、管理集合、撤销和清除多选七项，锚定在顶部命令图标下方，点击外部或 `Esc` 关闭。
- **数据备份**：设置里可导出/导入收藏、别名、覆盖、使用统计、集合、标签、合并与跳过清单；导入前会二次确认，导入写入失败会自动恢复原数据。搜索、别名、标签和集合名称完整支持中文与 UTF-8；别名、标签、集合和设置弹窗都可点击外部或按 `Esc` 关闭。
- **浏览器设置**：顶部齿轮按钮打开非模态设置弹窗，左侧为“常规 / 显示 / 数据 / 隔离”垂直导航，右侧是带边框的可滚动内容区，选项使用统一等宽网格对齐；点击弹窗外或按 `Esc` 关闭。隔离页会同时列出抓取日志中的崩溃插件、内置已知崩溃插件（如 En-Space control）以及用户手动隔离的插件，并可逐项解除隔离。数据安全采用临时文件原子写入，抓取与联网日志超过 1MB 自动轮转；“清空使用统计”也会进入撤销栈。自动合并组请在设置中关闭“自动合并同插件多格式”后拆分，手动合并组仍可在卡片右键“拆分合并组”。
- **界面语言**：设置 → 常规 → 界面语言可在中文 / English 之间即时切换；界面文字、按钮、提示、设置和命令下拉都会同步切换，选择结果保存在 ExtState `FXThumbBrowser / language`，下次启动自动恢复。英文界面的使用说明见 [README.en.md](README.en.md)。

## 类型修正与联网识别

- 手动类型优先级最高，保存在 `data/kind_overrides.txt`；重启、刷新后仍然有效，同一插件在 AU/VST3/VST 等不同格式下共享同一个手动类型。
- 手动厂商保存在 `data/vendor_overrides.txt`；JSFX 固定归入 `JS`，不会被 fxtags 中同名 Waves 插件的 developer 条目或产品名里的 `Waveshaper` 误判为 Waves。
- 手动使用场景保存在 `data/use_case_overrides.txt`；同一插件不同格式同样共享手动用途；类型/使用场景优先级：手动 > 官网结构化分类 > 本地强名称规则 > REAPER 元数据 > 联网标题/描述 > 兜底关键词；在线普通文本证据不会覆盖本地强规则（例如 Ampeg 型号仍归 Amp/Cab，Waves 产品族仍按官方产品名归类）。
- “联网识别类型 / 用途”会按插件厂商去官网查找产品页，优先解析 Shopify product JSON、Waves 搜索页 JSON、Waves/FabFilter/Soundtoys 搜索页、厂商产品页的 JSON-LD/分类/描述，最后回退 Bing；结果缓存在 `data/online_kinds.txt`（当前为 v4 缓存；v3 及更旧版本会自动失效，需要重新点击“联网识别类型”）。
- 工具栏的“联网识别”按钮与“抓取 ▾”并排显示，可一键联网识别全部插件，运行中按钮变为“停止联网”；进度显示在右侧状态区。结果返回后自动刷新筛选与分组，重复格式的同名插件会一起更新。
- 联网只读官网公开页面，不上传插件数据。

## 界面与配色

- 默认采用“内容优先”的近黑石墨深色系统：界面退到中性低饱和色，缩略图与类型色才是视觉中心。蓝色为唯一主强调色，绿/红/琥珀为语义状态色，收藏为金色；集合/标签使用确定性配色小圆点区分。设置 → 显示 → 界面皮肤可在六套主题间切换：默认、液态玻璃·浅色、液态玻璃·深色、模拟硬件·暖灰面板、模拟硬件·暗黑机架、经典 Pro Tools；皮肤只改变颜色、圆角、边框与装饰层，不移动控件或改变交互（经典 Pro Tools 允许控件略微紧凑，但网格、侧栏宽度和卡片布局保持受控）。
- 布局为**左侧分类栏 + 顶部固定区 + 下方滚动网格**：左侧是固定标题与快捷 chips，以及可滚动的功能类型 / 使用场景 / 可搜索厂商分组；分组标题吸顶，滚动到下一组时自动切换并保持可点击；顶部第一行是品牌标题、搜索、数量统计以及用矢量线条绘制的设置/命令图标（不依赖字体符号），第二行是格式 / 厂商 / 用途筛选、“视图”菜单、重置，右侧是“抓取 ▾”、并排的“联网识别”按钮与刷新按钮；卡片级重抓、剪贴板贴图等只放在卡片右键菜单中；状态信息只在有消息时显示在操作栏下方。滚动时顶部和左侧都保持可见。工具栏按统一控件高度和固定基线对齐，卡片网格使用等宽卡片、统一行高的手工布局（不再依赖 ImGui 表格），左右留同样边距，最右一列不再被裁切。
- 卡片缩略图按原始比例完整显示（contain）、居中、不裁剪不拉伸，也尽量不放大超过原始像素；统一圆角、1px 细边框、左上类型徽章、悬停 2px 蓝色描边。鼠标停留约 0.3 秒后弹出详情信息卡（完整名称、类型徽章与格式/厂商对齐、按比例预览图、操作提示）；卡片标题和详情标题超出宽度时，鼠标移到卡片或标题行上自动左右往返滚动，离开即回到开头，详情弹窗移开即消失；所有间距走 4pt 网格。
- 所有皮肤共用一套交互反馈语义 token：悬停、按下、选中、键盘焦点、菜单项和滚动条各有独立颜色；侧栏行/分组、卡片、工具栏按钮、下拉菜单项和滚动条在按下时会切换到比悬停更深或更饱和的底色与描边，松开即恢复，布局与控件位置不变。
- 字阶为 micro / small / normal / bold / title / hero 六级，默认 macOS 冬青黑体（Hiragino Sans GB），中文清晰；设置里可切换 90% / 100% / 115% 字体缩放，也可调整悬停详情提示开关与延迟。皮肤附带克制的轻量动效：液态玻璃采用慢速低对比环境光与卡片顶部边缘的悬停高光，模拟硬件保留指示灯呼吸，经典 Pro Tools 不做环境动画、只保留倒角与静态机架质感；默认皮肤完全保留原样式。皮肤选择写入 ExtState `FXThumbBrowser / ui_skin`。若字体渲染异常，可在 ExtState 中把 `FXThumbBrowser / custom_font` 设为 `0` 后重启脚本。
- 视觉参考：Apple HIG（深色不纯黑、降低长时视觉疲劳）、Material 3 / Fluent（统一 token 与语义色）、Spotify 的暗色内容优先、Plugin Dex 的网格浏览体验，以及 UI Design System / 界面设计工坊 Skill 的 4pt 网格、字阶、对比度与组件状态方法。

## 性能与文本安全

- 所有文本在进入 ImGui 前先做 UTF-8 校验与非法字节替换；测量、截断和标题跑马灯都按完整码点（UTF-8 字符）处理，不再按字节切开中文或异常搜索结果，避免搜索结果或悬停标题出现乱码。
- 文本宽度、`fit_text` 结果、类型徽章尺寸、图片尺寸和图片缺失状态都有缓存；缓存带字体、缩放、皮肤或数据版本上下文，字体切换时自动失效。
- 卡片网格只绘制当前视口附近的行，不再为全部插件创建控件；焦点移动仍会滚动到目标行。搜索输入带 120ms 防抖，并在无回扫描/筛选任务时采样一次输入时间，避免长列表逐键重建时卡顿。
- 跑马灯与卡片文字使用裁剪区而非逐帧拼接字符串，只有 `ImGui_DrawList_PushClipRect` 可用时才启用裁剪，缺少该 API 时自动退回静态截断。

## 权限（macOS）

抓图会用到系统能力，第一次使用时请给 REAPER 授权：

- 系统设置 → 隐私与安全性 → **屏幕录制**：勾选 REAPER。
- 系统设置 → 隐私与安全性 → **辅助功能**：勾选 REAPER（用于读取 FX 浮动窗口边界）。
- 如果安装了 `js_ReaScriptAPI`（ReaPack），脚本会优先用它取窗口矩形，辅助功能权限就不是必须的了。

## 数据位置

所有数据都在 `~/Library/Application Support/REAPER/Scripts/FXThumbBrowser/`：

- `thumbs/`：生成的 PNG 缩略图
- `data/favorites.txt`：收藏清单
- `data/aliases.txt`：别名，`ident<TAB>别名`
- `data/skip.txt`：批量抓取跳过清单
- `data/kind_overrides.txt`：手动指定的插件功能类型
- `data/use_case_overrides.txt`：手动指定的使用场景
- `data/vendor_overrides.txt`：手动指定的插件厂商
- `data/online_kinds.txt`：联网识别结果缓存（v4，含功能类型、使用场景、来源、URL 与置信度；v3 及更旧缓存、低置信度结果不会直接采用，需重新联网识别）
- `data/overrides.txt`：手动指定缩略图路径
- `data/external_dirs.txt`：外部缩略图搜索目录，默认包含 REAPER / ReaPrettyBrowser 常见缩略图目录和 Steinberg 快照目录；设置里可一键重建外部图库索引，或按插件名从外部目录导入缩略图（不覆盖已有本地图）
- `data/batch_progress.txt`：批量抓取断点
- `data/recapture_requested.txt`：一次性升级标记；存在时面板下次加载会自动重抓已有缩略图（等待停止播放后执行），完成后删除
- `data/window_debug.log`：窗口折叠/展开与尺寸恢复诊断日志
- `data/capture_debug.log`：缩略图抓取任务诊断日志
- `data/capture_attempt.log`：抓取加载插件前的尝试记录（用于定位导致 REAPER 崩溃的插件）
- `data/crash_quarantine.txt`：崩溃隔离清单（加载时导致 REAPER 退出的插件会记录原因；用户也可右键卡片手动加入隔离，原因以“手动隔离”开头）；内置的已知崩溃插件（En-Space control、L-ISA Group/Source Control）也会在设置 → 隔离中列出并允许解除，解除后记入 `data/crash_builtin_off.txt`
- `data/window_lookup.js`、`data/image_check.js`：运行时生成的窗口查找和截图质量校验辅助脚本

REAPER 的 ExtState 里保存搜索词、格式过滤、类型过滤、厂商过滤、分组方式、列数、Dock ID。
Phase 2 新增数据文件：`data/usage.tsv`（最近/常用使用记录）、`data/collections.tsv`（集合）、`data/tags.tsv`（标签）、`data/merges.tsv`（手动合并组）；所有文件均已在“设置 → 数据备份 / 导入导出”中覆盖。

## 批量抓取

点“抓取 ▾”菜单里的“批量抓取缺失缩略图”会在临时轨道上逐个加载插件、打开浮动窗口、截图、统一缩到最大 960px、保存 PNG，然后删除临时轨并恢复原选轨。截图在后台任务中执行，不阻塞界面，抓取过程中主按钮会变成“暂停抓取”，旁边出现“跳过当前”。截图会按目标 FX 窗口单独抓取（不会把桌面上的其他窗口拍进去），启动后等待窗口就绪/稳定，并在写入前校验画面，纯黑、空白或过小的失败截图会自动重试；重抓失败时保留原来的缩略图，成功后立即刷新当前卡片。已有缩略图可在“抓取 ▾”菜单中用“重抓已有缩略图”按新分辨率覆盖（跳过清单中的插件不参与）。

- 建议在空闲工程里执行；脚本会拒绝在播放/录音时启动。
- 中断后在“抓取 ▾”菜单点“继续抓取”从 `batch_progress.txt` 恢复；若某个插件在加载时把 REAPER 直接带崩溃，重启脚本后会把该插件加入崩溃隔离并从断点继续，避免重复崩溃（例如本机的 En-Space control 会在 VST3 `createInstance` 初始化阶段 abort，L-ISA Group/Source Control 和 TBTECH Cenozoix Compressor 的 VST2 版本也在内置隔离名单中；Cenozoix 的 VST3 版本不受影响）。隔离（自动崩溃隔离、内置隔离、手动隔离）与普通“跳过”分开管理，可在设置 → 隔离里查看原因、解除隔离后重试；抓取崩溃遗留的 `__FXThumb` 临时轨道会在下次启动时清理。
- 抓不到图或会崩的插件，右键加入跳过清单。

## 已知限制

- 这是独立 Dock 面板，不修改 REAPER 原生 FX 浏览器。
- AUv3、桥接插件、GPU 界面可能截成黑窗；用“从剪贴板粘贴图片”兜底。
- 功能类型 / 使用场景 / 厂商分类依赖 `reaper-fxtags.ini`、厂商官网结构化数据和页面文本；没有标签且无法识别的插件仍可能落到 `Other` 或空使用场景。
- 联网识别依赖厂商官网页面结构；站点改版、网络不可用或厂商不在支持列表时会退回关键词结果，可用右键“插件类型”/“使用场景”手动指定。
- 本机已装 `js_ReaScriptAPI`，抓图会优先用原生窗口 API + `screencapture`；窗口查找和截图校验使用 macOS 自带的 JXA/AppKit（首次运行会写入 `data/window_lookup.js` 和 `data/image_check.js`）。
- 自动截图、AppleScript 窗口定位和剪贴板图片读取仅支持 macOS；平台能力集中在 `fxthumb_platform.lua`，其他平台仍可加载界面并使用手动贴图兜底。

## 开发与测试

- 全部模块位于 `modules/`，测试位于 `tests/`；在项目根目录运行 `./tests/run_all.sh` 可执行全部回归测试。
- `scripts/install.sh` 将项目文件同步到 REAPER 的 `Scripts/FXThumbBrowser`，`scripts/check_install.sh` 用于检查安装副本与仓库是否一致。
- 主要模块：`FXThumbBrowser.lua`（入口）、`fxthumb_i18n`（中英文界面字典与显示包装）、`fxthumb_text`（UTF-8 校验、测量与截断）、`fxthumb_ui`（主界面与弹窗/上下文菜单）、`fxthumb_ui_common`（通用 ImGui 控件/文本测量）、`fxthumb_ui_sidebar`（侧栏与快速筛选）、`fxthumb_ui_toolbar`（标题栏/过滤栏/操作栏）、`fxthumb_ui_grid`（卡片、网格与悬停预览）、`fxthumb_shortcuts`（键盘）、`fxthumb_window`（窗口状态）、`fxthumb_layout` / `fxthumb_theme` / `fxthumb_skin_palettes` / `fxthumb_skin`（布局、主题、皮肤色板与装饰层）、`fxthumb_catalog` / `fxthumb_catalog_overrides` / `fxthumb_catalog_cache`（扫描、覆盖与联网缓存）、`fxthumb_view`（筛选视图）、`fxthumb_capture` / `fxthumb_online` / `fxthumb_tasklock`（后台任务）、`fxthumb_platform`（平台能力/命令适配）、`fxthumb_import`（外部缩略图导入）、`fxthumb_collections` / `fxthumb_tags` / `fxthumb_merges` / `fxthumb_dataio` / `fxthumb_usage`（数据模型）。

## 项目仓库

- GitHub: https://github.com/HUnDunRunRun/FXThumbBrowser
- 语言：界面支持中文 / English；文档提供 [中文](README.md) 与 [English](README.en.md)。
- 测试：`./tests/run_all.sh`；安装与一致性检查：`./scripts/install.sh`、`./scripts/check_install.sh`。
