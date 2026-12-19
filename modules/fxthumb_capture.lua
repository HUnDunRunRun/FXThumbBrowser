local M = {}

local Config = require("fxthumb_config")
local Store  = require("fxthumb_store")
local TaskLock = require("fxthumb_tasklock")
local Platform = require("fxthumb_platform")
local CrashGuard = require("fxthumb_crash_guard")

local batch = nil
local THUMB_MAX_SIZE = 960
local capture_seq = 0

local function read_text(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("*a") or ""
  f:close()
  return s
end

local function file_size(path)
  local f = io.open(path, "rb")
  if not f then return 0 end
  local n = f:seek("end") or 0
  f:close()
  return n
end

local function debug(msg)
  Config.append_log(Config.data_dir .. "/capture_debug.log",
    os.date("%H:%M:%S ") .. tostring(msg) .. "\n")
end

local function attempt_log(msg)
  Config.append_log(Config.data_dir .. "/capture_attempt.log",
    os.date("%Y-%m-%d %H:%M:%S ") .. tostring(msg) .. "\n")
end

local function run(cmd)
  local h = io.popen(cmd, "r")
  if not h then return "" end
  local out = h:read("*a") or ""
  h:close()
  return out
end

local function write_temp_script(body)
  local path = os.tmpname()
  local f = io.open(path, "w")
  if not f then return nil end
  f:write(body)
  f:close()
  return path
end

local function applescript_bounds()
  local body = [[
tell application "System Events"
  tell process "REAPER"
    repeat with w in windows
      try
        set wt to name of w
        if wt contains "FX:" or wt contains "VST3:" or wt contains "VST:" or wt contains "AU:" or wt contains "CLAP:" or wt contains "JS:" then
          set p to position of w
          set s to size of w
          return ((item 1 of p) as text) & "," & ((item 2 of p) as text) & "," & ((item 1 of s) as text) & "," & ((item 2 of s) as text)
        end if
      end try
    end repeat
  end tell
end tell
return "NOT_FOUND"
]]
  local path = write_temp_script(body)
  if not path then return nil end
  local out = run(Platform.osascript .. " " .. Config.shell_quote(path))
  os.remove(path)
  out = out:gsub("%s+$", "")
  if out == "" or out == "NOT_FOUND" then return nil end
  local x, y, w, h = out:match("^(-?%d+),(-?%d+),(%d+),(%d+)$")
  if not x then return nil end
  return tonumber(x), tonumber(y), tonumber(w), tonumber(h)
end

local function screen_height_topdown()
  if not reaper.JS_Window_GetViewportFromRect then return nil end
  local vl, vt, vr, vb = reaper.JS_Window_GetViewportFromRect(0, 0, 0, 0, false)
  debug("viewport=" .. tostring(vl) .. "," .. tostring(vt) .. "," .. tostring(vr) .. "," .. tostring(vb))
  if not vt or not vb then return nil end
  if Platform.is_macos() or vt > vb then vt, vb = vb, vt end
  return math.abs(vb - vt)
end

local function window_rect(hwnd)
  if hwnd and reaper.JS_Window_GetRect then
    local ok, l, t, r, b = reaper.JS_Window_GetRect(hwnd)
    debug("JS rect ok=" .. tostring(ok) .. " l=" .. tostring(l) .. " t=" .. tostring(t) ..
      " r=" .. tostring(r) .. " b=" .. tostring(b))
    if ok and l and t and r and b and r > l and b ~= t then
      if b < t then
        local sh = screen_height_topdown()
        if sh then
          local x, y, w, h = l, sh - t, r - l, math.abs(t - b)
          debug("flipped rect=" .. x .. "," .. y .. "," .. w .. "," .. h .. " screenH=" .. sh)
          return x, y, w, h
        end
      else
        return l, t, r - l, b - t
      end
    end
  end
  local ax, ay, aw, ah = applescript_bounds()
  debug("AppleScript rect=" .. tostring(ax) .. "," .. tostring(ay) .. "," .. tostring(aw) .. "," .. tostring(ah))
  return ax, ay, aw, ah
end

-- macOS CGWindowList 辅助：按 REAPER 进程、标题和窗口矩形找到目标窗口的 CGWindowID。
-- 用 -l <id> 抓取单个窗口，桌面上的其他窗口/弹窗不会进入缩略图。
local WINDOW_LOOKUP_JS = [=[
ObjC.import('CoreGraphics');
function run(argv) {
  var title = argv.length > 0 ? String(argv[0]) : '';
  var tx = Number(argv[1] || 0), ty = Number(argv[2] || 0);
  var tw = Number(argv[3] || 0), th = Number(argv[4] || 0);
  var arr = $.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly, 0);
  var n = $.CFArrayGetCount(arr);
  function pick(matchTitle) {
    var best = null, bestScore = 1e18;
    for (var i = 0; i < n; i++) {
      var info = ObjC.deepUnwrap(ObjC.castRefToObject($.CFArrayGetValueAtIndex(arr, i)));
      var owner = String(info.kCGWindowOwnerName || '');
      if (owner.toUpperCase().indexOf('REAPER') < 0) continue;
      var name = String(info.kCGWindowName || '');
      if (matchTitle && title && name.indexOf(title) < 0) continue;
      var b = info.kCGWindowBounds || {};
      var x = Number(b.X || 0), y = Number(b.Y || 0), w = Number(b.Width || 0), h = Number(b.Height || 0);
      if (w < 40 || h < 40) continue;
      // 不是按标题命中时，只接受目标矩形附近的窗口；
      // 找不到插件窗口时绝不退回 REAPER 主宿主窗口。
      if (!matchTitle) {
        if (name === 'REAPER' || name.indexOf(' - REAPER v') >= 0) continue;
        var dx = Math.abs(x - tx), dy = Math.abs(y - ty);
        var dw = Math.abs(w - tw), dh = Math.abs(h - th);
        if (dx > 80 || dy > 80 ||
            dw > Math.max(80, tw * 0.2) || dh > Math.max(80, th * 0.2)) continue;
      }
      var score = Math.abs(x - tx) + Math.abs(y - ty) + Math.abs(w - tw) + Math.abs(h - th);
      if (matchTitle && title && name === title) score -= 5;
      if (score < bestScore) { bestScore = score; best = {id:Number(info.kCGWindowNumber||0), x:x, y:y, w:w, h:h}; }
    }
    return best;
  }
  var best = (title && pick(true)) || pick(false);
  if (!best) return '';
  return [best.id, best.x, best.y, best.w, best.h].join('\t');
}
]=]

-- 校验截图：拒绝纯黑/纯色/极小/几乎无变化的失焦、未绘制或加载中的画面。
local IMAGE_CHECK_JS = [=[
ObjC.import('AppKit');
function run(argv) {
  var path = argv.length > 0 ? String(argv[0]) : '';
  if (!path) return 'BAD:no-path';
  var rep = $.NSBitmapImageRep.imageRepWithContentsOfFile(path);
  if (!rep) return 'BAD:unreadable';
  var w = Number(rep.pixelsWide), h = Number(rep.pixelsHigh);
  if (w < 60 || h < 40) return 'BAD:tiny ' + w + 'x' + h;
  var sx = Math.max(1, Math.floor(w / 48));
  var sy = Math.max(1, Math.floor(h / 48));
  var n = 0, sum = 0, sum2 = 0, mn = 1, mx = 0;
  var seen = {}, distinct = 0;
  for (var y = 0; y < h; y += sy) {
    for (var x = 0; x < w; x += sx) {
      var c = rep.colorAtXY(x, y);
      var r = Number(c.redComponent), g = Number(c.greenComponent), b = Number(c.blueComponent);
      var l = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      sum += l; sum2 += l * l;
      if (l < mn) mn = l;
      if (l > mx) mx = l;
      var k = Math.round(r * 7) + ',' + Math.round(g * 7) + ',' + Math.round(b * 7);
      if (!seen[k]) { seen[k] = 1; distinct++; }
      n++;
    }
  }
  var mean = sum / Math.max(1, n);
  var sd = Math.sqrt(Math.max(0, sum2 / Math.max(1, n) - mean * mean));
  if (distinct < 3 || (mx - mn) < 0.05 || sd < 0.018) {
    return 'BAD:blank w=' + w + ' h=' + h + ' sd=' + sd.toFixed(3) + ' range=' + (mx - mn).toFixed(2) + ' distinct=' + distinct;
  }
  return 'OK\t' + w + '\t' + h + '\t' + sd.toFixed(3) + '\t' + distinct;
}
]=]

local function ensure_helper(name, body)
  Config.ensure_dirs()
  local path = Config.data_dir .. "/" .. name
  if read_text(path) ~= body then
    local f = io.open(path, "w")
    if not f then return nil end
    f:write(body)
    f:close()
  end
  return path
end

local function window_title(hwnd)
  if not hwnd or not reaper.JS_Window_GetTitle then return "" end
  local ok, a, b = pcall(reaper.JS_Window_GetTitle, hwnd, "")
  if not ok then return "" end
  if type(a) == "string" and a ~= "" then return a end
  if type(b) == "string" and b ~= "" then return b end
  return ""
end

local function build_capture_job(dest, hwnd, opts)
  opts = opts or {}
  if not Platform.supports_capture() then
    local msg = Platform.capture_unavailable_message()
    Config.set_ext("last_capture_error", msg)
    return nil, msg
  end
  if hwnd then
    if reaper.JS_Window_SetForeground then pcall(reaper.JS_Window_SetForeground, hwnd) end
    if reaper.JS_Window_SetFocus then pcall(reaper.JS_Window_SetFocus, hwnd) end
    debug("brought FX window to front (window capture)")
  end
  local title = window_title(hwnd)
  local x, y, w, h = window_rect(hwnd)
  debug("final rect=" .. tostring(x) .. "," .. tostring(y) .. "," .. tostring(w) .. "," .. tostring(h) .. " title=" .. tostring(title))
  if not x or w < 80 or h < 60 then
    local msg = "找不到 FX 窗口边界（x=" .. tostring(x) .. " y=" .. tostring(y) ..
      " w=" .. tostring(w) .. " h=" .. tostring(h) .. "）"
    Config.set_ext("last_capture_error", msg)
    return nil, msg
  end
  local lookup = ensure_helper("window_lookup.js", WINDOW_LOOKUP_JS)
  local checker = ensure_helper("image_check.js", IMAGE_CHECK_JS)
  if not lookup or not checker then
    local msg = "无法写入截图辅助脚本"
    Config.set_ext("last_capture_error", msg)
    return nil, msg
  end

  capture_seq = capture_seq + 1
  local tag = tostring(os.time()) .. "_" .. tostring(capture_seq)
  local base = Config.data_dir .. "/capture_job_" .. tag
  local job = {
    dest = dest,
    status = base .. ".status",
    status_tmp = base .. ".status.tmp",
    log = base .. ".log",
    pid_file = base .. ".pid",
    script = base .. ".sh",
    temp_base = base .. ".cap",
    lookup = lookup,
    checker = checker,
    title = title,
    x = x, y = y, w = w, h = h,
    min_size = opts.min_size or 2500,
    wait_min = opts.wait_min or 0.65,
    retries = opts.retries or 3,
    watches = 0,
  }
  local body = "#!" .. Platform.sh .. "\n"
    .. "PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH\n"
    .. "OSA=" .. Platform.osascript .. "\n"
    .. "SCR=" .. Platform.screencapture .. "\n"
    .. "SIPS=" .. Platform.sips .. "\n"
    .. "LOOKUP=" .. Config.shell_quote(job.lookup) .. "\n"
    .. "CHECK=" .. Config.shell_quote(job.checker) .. "\n"
    .. "DEST=" .. Config.shell_quote(job.dest) .. "\n"
    .. "TMPBASE=" .. Config.shell_quote(job.temp_base) .. "\n"
    .. "LOG=" .. Config.shell_quote(job.log) .. "\n"
    .. "STATUS=" .. Config.shell_quote(job.status) .. "\n"
    .. "STATUS_TMP=" .. Config.shell_quote(job.status_tmp) .. "\n"
    .. "TITLE=" .. Config.shell_quote(job.title) .. "\n"
    .. "X=" .. tostring(x) .. "\nY=" .. tostring(y) .. "\nW=" .. tostring(w) .. "\nH=" .. tostring(h) .. "\n"
    .. "MIN_SIZE=" .. tostring(job.min_size) .. "\n"
    .. "RETRIES=" .. tostring(job.retries) .. "\n"
    .. "get_win() { \"$OSA\" -l JavaScript \"$LOOKUP\" \"$TITLE\" \"$X\" \"$Y\" \"$W\" \"$H\" 2>/dev/null | head -n 1; }\n"
    .. "sleep " .. tostring(job.wait_min) .. "\n"
    .. "attempt=0\n"
    .. "lastmsg='截图失败'\n"
    .. "while [ \"$attempt\" -lt \"$RETRIES\" ]; do\n"
    .. "  attempt=$((attempt + 1))\n"
    .. "  window_id=''\n"
    .. "  prev=''\n"
    .. "  stable=0\n"
    .. "  j=0\n"
    .. "  while [ \"$j\" -lt 10 ]; do\n"
    .. "    info=$(get_win)\n"
    .. "    wid=$(printf '%s' \"$info\" | cut -f1)\n"
    .. "    b=$(printf '%s' \"$info\" | cut -f2-5)\n"
    .. "    if [ -n \"$wid\" ] && [ \"$wid\" != \"0\" ]; then\n"
    .. "      if [ \"$b\" = \"$prev\" ]; then stable=$((stable + 1)); else stable=0; fi\n"
    .. "      prev=\"$b\"\n"
    .. "      window_id=\"$wid\"\n"
    .. "    else\n"
    .. "      stable=0\n"
    .. "      prev=''\n"
    .. "      window_id=''\n"
    .. "    fi\n"
    .. "    [ \"$stable\" -ge 2 ] && break\n"
    .. "    j=$((j + 1))\n"
    .. "    sleep 0.15\n"
    .. "  done\n"
    .. "  tmp=\"${TMPBASE}_${attempt}.png\"\n"
    .. "  rm -f \"$tmp\"\n"
    .. "  if [ -n \"$window_id\" ]; then\n"
    .. "    \"$SCR\" -x -o -l \"$window_id\" \"$tmp\" >> \"$LOG\" 2>&1\n"
    .. "  elif [ -n \"$TITLE\" ]; then\n"
    .. "    lastmsg=\"找不到目标插件窗口，已跳过宿主画面\"\n"
    .. "    printf '%s\\n' \"$lastmsg\" >> \"$LOG\"\n"
    .. "  else\n"
    .. "    \"$SCR\" -x -R\"$X,$Y,$W,$H\" \"$tmp\" >> \"$LOG\" 2>&1\n"
    .. "  fi\n"
    .. "  size=$(stat -f%z \"$tmp\" 2>/dev/null || echo 0)\n"
    .. "  if [ -f \"$tmp\" ] && [ \"$size\" -ge \"$MIN_SIZE\" ]; then\n"
    .. "    \"$SIPS\" -Z " .. THUMB_MAX_SIZE .. " \"$tmp\" >/dev/null 2>&1\n"
    .. "    q=$(\"$OSA\" -l JavaScript \"$CHECK\" \"$tmp\" 2>/dev/null | head -n 1)\n"
    .. "    case \"$q\" in\n"
    .. "      OK*)\n"
    .. "        mv -f \"$tmp\" \"$DEST\" 2>> \"$LOG\"\n"
    .. "        printf 'DONE:OK %s\\n' \"$q\" > \"$STATUS_TMP\"\n"
    .. "        mv -f \"$STATUS_TMP\" \"$STATUS\"\n"
    .. "        exit 0\n"
    .. "        ;;\n"
    .. "      *)\n"
    .. "        lastmsg=\"截图校验未通过：$q\"\n"
    .. "        ;;\n"
    .. "    esac\n"
    .. "  else\n"
    .. "    if [ -f \"$tmp\" ]; then\n"
    .. "      lastmsg=\"截图失败或文件过小（$size 字节）\"\n"
    .. "    fi\n"
    .. "  fi\n"
    .. "  rm -f \"$tmp\"\n"
    .. "  case \"$attempt\" in 1) sleep 0.4;; 2) sleep 0.8;; 3) sleep 1.2;; esac\n"
    .. "done\n"
    .. "printf 'DONE:FAIL %s\\n' \"$lastmsg\" > \"$STATUS_TMP\"\n"
    .. "mv -f \"$STATUS_TMP\" \"$STATUS\"\n"
  local sf = io.open(job.script, "w")
  if not sf then
    local msg = "无法写入截图任务脚本"
    Config.set_ext("last_capture_error", msg)
    return nil, msg
  end
  sf:write(body)
  sf:close()
  return job
end

local function cleanup_capture_job(job)
  if not job then return end
  if job.pid_file and not read_text(job.status) then
    local pid = (read_text(job.pid_file) or ""):match("%d+")
    if pid then
      pcall(function()
        os.execute("sh -c 'kill -TERM " .. pid .. " 2>/dev/null; pkill -TERM -P " .. pid ..
          " 2>/dev/null; true' >/dev/null 2>&1")
      end)
    end
  end
  if job.temp_base then
    os.execute("rm -f " .. Config.shell_quote(job.temp_base) .. "_*.png >/dev/null 2>&1")
  end
  for _, path in ipairs({ job.status, job.status_tmp, job.log, job.pid_file, job.script }) do
    if path then os.remove(path) end
  end
end

local function start_capture_job(dest, hwnd)
  local job, err = build_capture_job(dest, hwnd)
  if not job then return false, err end
  local cmd = "(" .. Platform.sh .. " " .. Config.shell_quote(job.script) .. " > "
    .. Config.shell_quote(job.log) .. " 2>&1 & echo $! > "
    .. Config.shell_quote(job.pid_file) .. ")"
  os.execute(cmd)
  debug("async capture started status=" .. job.status .. " dest=" .. dest)
  return true, job
end

local function poll_capture_job(job)
  job.watches = (job.watches or 0) + 1
  local status = read_text(job.status)
  if status == nil then
    if job.watches > 900 then
      local msg = "截图超时"
      Config.set_ext("last_capture_error", msg)
      return true, false, msg
    end
    return false
  end
  local line = status:match("[^\r\n]+") or ""
  if line:match("^DONE:OK") then
    if file_size(job.dest) >= 1000 then
      debug("capture window async dest=" .. job.dest .. " status=" .. line)
      Config.set_ext("last_capture_error", "")
      return true, true, "已保存 " .. job.dest
    end
    local msg = "截图文件异常"
    Config.set_ext("last_capture_error", msg)
    return true, false, msg
  end
  if line:match("^DONE:FAIL") then
    local msg = line:match("^DONE:FAIL%s*(.*)") or "截图失败"
    Config.set_ext("last_capture_error", msg)
    debug("FAIL " .. msg)
    return true, false, msg
  end
  -- 兼容旧任务状态：只写 DONE，再按文件大小判定。
  local size = file_size(job.dest)
  if size >= 1000 then
    Config.set_ext("last_capture_error", "")
    return true, true, "已保存 " .. job.dest
  end
  local log = (read_text(job.log) or ""):gsub("%s+$", "")
  local msg = "截图失败：" .. (log ~= "" and log or "无输出，请检查 REAPER 的屏幕录制权限")
  Config.set_ext("last_capture_error", msg)
  return true, false, msg
end

function M.capture_region(dest, hwnd)
  local job, err = build_capture_job(dest, hwnd)
  if not job then return false, err end
  run(Platform.sh .. " " .. Config.shell_quote(job.script) .. " 2>&1")
  local _, ok, msg = poll_capture_job(job)
  cleanup_capture_job(job)
  return ok, msg
end


function M.paste_clipboard(plugin)
  Config.ensure_dirs()
  if not Platform.supports_capture() then
    return false, Platform.capture_unavailable_message()
  end
  local dest = Store.thumb_path(plugin)
  local escaped = dest:gsub("\\", "\\\\"):gsub('"', '\\"')
  local body = [[
set pngData to the clipboard as «class PNGf»
set outPath to "]] .. escaped .. [["
set f to open for access POSIX file outPath with write permission
set eof f to 0
write pngData to f
close access f
]]
  local path = write_temp_script(body)
  if not path then return false, "无法写入临时脚本" end
  local out = run(Platform.osascript .. " " .. Config.shell_quote(path) .. " 2>&1")
  os.remove(path)
  local f = io.open(dest, "rb")
  if not f then return false, "剪贴板里没有 PNG 图像: " .. out end
  f:close()
  os.execute(Platform.sips .. " -Z " .. THUMB_MAX_SIZE .. " " .. Config.shell_quote(dest) .. " >/dev/null 2>&1")
  Store.invalidate(plugin.ident)
  return true, "已从剪贴板保存缩略图"
end

function M.capture_open_fx(plugins)
  local track = reaper.GetSelectedTrack(0, 0)
  if not track then return false, "请先选中一个轨道" end
  local count = reaper.TrackFX_GetCount(track)
  for i = 0, count - 1 do
    local hwnd = reaper.TrackFX_GetFloatingWindow(track, i)
    if hwnd then
      local _, name = reaper.TrackFX_GetFXName(track, i, "")
      local plugin = require("fxthumb_catalog").find_by_name(plugins, name)
      if not plugin then
        plugin = { name = name, ident = name, base = name, alias = "" }
      end
      Config.ensure_dirs()
      local ok, msg = M.capture_region(Store.thumb_path(plugin), hwnd)
      if ok then Store.invalidate(plugin.ident) end
      return ok, msg, plugin
    end
  end
  return false, "当前轨道没有打开的浮动 FX 窗口"
end

function M.is_batch_running() return batch ~= nil end

-- 崩溃留下的临时音轨（固定名称 __FXThumb）在下次启动时清理。
function M.cleanup_orphan_tracks()
  if not (reaper.CountTracks and reaper.GetTrack and reaper.GetTrackName
      and reaper.DeleteTrack) then
    return 0
  end
  local removed = 0
  for i = reaper.CountTracks(0) - 1, 0, -1 do
    local tr = reaper.GetTrack(0, i)
    if tr then
      local _, name = reaper.GetTrackName(tr)
      if name == "__FXThumb" then
        reaper.DeleteTrack(tr)
        removed = removed + 1
      end
    end
  end
  return removed
end

local function mark_skipped(p)
  if not p then return end
  local s = Config.load_set(Config.skip_file)
  s[p.ident] = true
  Config.save_set(Config.skip_file, s)
  p.skipped = true
end

local function read_inflight(plugins)
  local line = Config.read_lines(Config.inflight_file)[1] or ""
  if line == "" then return nil end
  local idx_s, ident = line:match("^(%d+)\t?(.*)$")
  local idx = tonumber(idx_s or line)
  if not idx then return nil end
  local p = nil
  if ident and ident ~= "" then
    for _, q in ipairs(plugins or {}) do
      if q.ident == ident then p = q break end
    end
  end
  if not p and plugins then p = plugins[idx] end
  return idx, p
end

-- 上次批量抓取在加载某个插件时导致 REAPER 崩溃时，重启后把它加入跳过清单。
-- 插件初始化阶段直接 abort 属于宿主进程级崩溃，脚本无法在加载当帧捕获，只能下次安全恢复。
function M.recover_crash(plugins)
  if batch then return nil end
  M.cleanup_orphan_tracks()
  local idx, p = read_inflight(plugins)
  if not idx then return nil end
  Config.write_lines(Config.inflight_file, {})
  if not p then return nil end
  local n = tonumber(Config.read_lines(Config.progress_file)[1] or "0") or 0
  if idx <= n then return nil end
  if Store.thumb_exists(p, true) then
    Config.write_lines(Config.progress_file, { tostring(math.max(n, idx)) })
    return nil
  end
  CrashGuard.add(p, "加载插件时导致 REAPER 崩溃（上次抓取 #" .. tostring(idx) .. "）")
  Config.set_ext("last_crash_skipped", p.name)
  debug("auto-quarantine crashed plugin " .. tostring(idx) .. " " .. p.name .. " ident=" .. tostring(p.ident))
  attempt_log("recovered-crash idx=" .. tostring(idx) .. " ident=" .. tostring(p.ident))
  return p
end

local function cleanup_batch()
  if not batch then return end
  if batch.capture then
    cleanup_capture_job(batch.capture)
    batch.capture = nil
  end
  if batch.temp and reaper.ValidatePtr(batch.temp, "MediaTrack*") then
    reaper.DeleteTrack(batch.temp)
  end
  if batch.prev and reaper.ValidatePtr(batch.prev, "MediaTrack*") then
    reaper.SetOnlyTrackSelected(batch.prev)
  end
  Config.write_lines(Config.inflight_file, {})
  batch = nil
  TaskLock.release()
end

function M.stop()
  if not batch then return end
  if not batch.single then
    local done_index = batch.current and math.max(0, batch.index - 1) or batch.index
    Config.write_lines(Config.progress_file, { tostring(math.max(0, done_index)) })
  end
  cleanup_batch()
end

function M.skip_current()
  if not batch or not batch.current then return false, "当前没有正在抓取的插件" end
  local p = batch.current
  mark_skipped(p)
  if batch.capture then
    cleanup_capture_job(batch.capture)
    batch.capture = nil
  end
  if not batch.single then
    Config.write_lines(Config.progress_file, { tostring(batch.index) })
  end
  Config.write_lines(Config.inflight_file, {})
  batch.skipped = batch.skipped + 1
  batch.current = nil
  batch.phase = "advance"
  return true, "已跳过并加入跳过清单：" .. p.name
end

local function finish_capture(ok)
  if not batch then return end
  local p = batch.current
  if batch.capture then
    cleanup_capture_job(batch.capture)
    batch.capture = nil
  end
  if p and batch.temp and reaper.ValidatePtr(batch.temp, "MediaTrack*") and batch.fx then
    reaper.TrackFX_Show(batch.temp, batch.fx, 2)
    reaper.TrackFX_Delete(batch.temp, batch.fx)
  end
  if ok then
    batch.done = batch.done + 1
    if p then Store.invalidate(p.ident) end
  else
    batch.skipped = batch.skipped + 1
  end
  if batch.on_progress then batch.on_progress(batch.index, #batch.list, p, ok) end
  if not batch.single then
    Config.write_lines(Config.progress_file, { tostring(batch.index) })
  end
  Config.write_lines(Config.inflight_file, {})
  batch.current = nil
  batch.capture = nil
  batch.phase = "advance"
end

local function advance()
  batch.index = batch.index + 1
  if batch.index > #batch.list then
    if not batch.single then
      Config.write_lines(Config.progress_file, { "0" })
    end
    local cb = batch.on_done
    local done, skipped = batch.done, batch.skipped
    cleanup_batch()
    if cb then cb(done, skipped) end
    return
  end
  local p = batch.list[batch.index]
  CrashGuard.refresh(p)
  if p.quarantined or ((not batch.force) and (p.skipped or Store.thumb_exists(p))) then
    batch.phase = "advance"
    return
  end
  batch.current = p
  batch.phase = "load"
end

function M.start_batch(plugins, on_progress, on_done, resume, force)
  if batch then return false, "已有批量任务在运行" end
  if reaper.GetPlayState() & 1 ~= 0 then
    return false, "请在停止播放/录音后再批量抓取"
  end
  Config.ensure_dirs()
  if #plugins == 1 and plugins[1] then
    CrashGuard.refresh(plugins[1])
    if plugins[1].quarantined then
      return false, "该插件已被崩溃隔离：" .. tostring(plugins[1].name or plugins[1].ident)
        .. "。请在设置里解除隔离后再试"
    end
  end
  local locked, lock_msg = TaskLock.acquire("capture")
  if not locked then return false, lock_msg end
  M.recover_crash(plugins)
  local start = 1
  if resume then
    local n = tonumber(Config.read_lines(Config.progress_file)[1] or "0") or 0
    start = math.max(1, n + 1)
  end
  Config.write_lines(Config.inflight_file, {})
  batch = {
    list = plugins, index = math.max(0, start - 1), phase = "advance",
    done = 0, skipped = 0, wait = 0, temp = nil, prev = reaper.GetSelectedTrack(0, 0),
    on_progress = on_progress, on_done = on_done,
    single = (#plugins == 1), force = force == true,
  }
  debug("batch start from " .. start .. " of " .. #plugins .. (force and " (force)" or ""))
  return true, "批量抓取已开始"
end

function M.start_single(plugin, on_done)
  return M.start_batch({ plugin }, nil, on_done, false, true)
end

-- 以当前分辨率重新抓取所有已有缩略图（跳过清单里的插件不参与，避免重复触发崩溃项）。
function M.recapture_existing(plugins, on_progress, on_done)
  local list = {}
  for _, p in ipairs(plugins or {}) do
    CrashGuard.refresh(p)
    if not p.skipped and not p.quarantined and Store.thumb_exists(p) then
      list[#list + 1] = p
    end
  end
  if #list == 0 then return false, "没有已抓取的缩略图", 0 end
  local ok, msg = M.start_batch(list, on_progress, on_done, false, true)
  if not ok then return false, msg, #list end
  return true, "开始重抓 " .. #list .. " 张已有缩略图（960px）", #list
end

function M.tick()
  if not batch then return end
  local p = batch.current
  if batch.phase == "advance" then
    advance()
    return
  elseif batch.phase == "load" then
    if not batch.temp or not reaper.ValidatePtr(batch.temp, "MediaTrack*") then
      reaper.InsertTrackAtIndex(reaper.CountTracks(0), true)
      batch.temp = reaper.GetTrack(0, reaper.CountTracks(0) - 1)
      if batch.temp and reaper.GetSetMediaTrackInfo_String then
        reaper.GetSetMediaTrackInfo_String(batch.temp, "P_NAME", "__FXThumb", true)
      end
      reaper.SetOnlyTrackSelected(batch.temp)
    end
    Config.write_lines(Config.inflight_file, { tostring(batch.index) .. "\t" .. tostring(p.ident) })
    attempt_log("attempt idx=" .. tostring(batch.index) .. " ident=" .. tostring(p.ident)
      .. " name=" .. tostring(p.name))
    local idx = reaper.TrackFX_AddByName(batch.temp, p.ident, false, -1)
    if idx < 0 then
      attempt_log("load-fail idx=" .. tostring(batch.index) .. " ident=" .. tostring(p.ident))
      batch.skipped = batch.skipped + 1
      Config.write_lines(Config.inflight_file, {})
      batch.current = nil
      batch.phase = "advance"
      return
    end
    attempt_log("loaded idx=" .. tostring(batch.index) .. " ident=" .. tostring(p.ident)
      .. " fx=" .. tostring(idx))
    batch.fx = idx
    reaper.TrackFX_Show(batch.temp, idx, 3)
    debug("load " .. batch.index .. " idx=" .. idx .. " ident=" .. p.ident)
    batch.wait = 36
    batch.phase = "wait"
    return
  elseif batch.phase == "wait" then
    batch.wait = batch.wait - 1
    if batch.wait > 0 then return end
    local hwnd = reaper.TrackFX_GetFloatingWindow(batch.temp, batch.fx)
    debug("wait done " .. batch.index .. " hwnd=" .. tostring(hwnd))
    if hwnd then
      local started, job_or_msg = start_capture_job(Config.thumb_path(p.ident), hwnd)
      if started then
        batch.capture = job_or_msg
        batch.phase = "capture"
        return
      end
      Config.set_ext("last_capture_error", tostring(job_or_msg))
      debug("async capture start failed " .. tostring(job_or_msg))
    else
      debug("no floating window for " .. p.name)
      Config.set_ext("last_capture_error", "找不到浮动 FX 窗口")
    end
    finish_capture(false)
  elseif batch.phase == "capture" then
    local job = batch.capture
    if not job then
      finish_capture(false)
      return
    end
    local done, ok = poll_capture_job(job)
    if not done then return end
    finish_capture(ok)
  end
end

return M
