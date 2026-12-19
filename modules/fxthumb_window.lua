-- Window size/collapse state machine for the docked FX Thumb Browser.
-- Keeps the "force a sane size after startup and after expanding" workaround
-- in one testable place. Diagnostics are opt-in via ExtState(window_debug=1).

local Config = require("fxthumb_config")

local M = {}

M.DEFAULT_W, M.DEFAULT_H = 1100, 720
M.NORMAL_MIN_W, M.NORMAL_MIN_H = 600, 400
M.COLLAPSED_H = 100
M.TOPMOST_INTERVAL = 0.35

-- Floating windows use the optional native helper extension on macOS. The
-- helper sets NSWindow collectionBehavior to CanJoinAllSpaces |
-- FullScreenAuxiliary and lifts the native level to NSFloatingWindowLevel.
-- That is what lets the browser join REAPER's native fullscreen Space instead
-- of being ordered on the desktop Space (which triggers Space switches).
-- Only call it when the state changes; repeatedly ordering the window is what
-- caused the desktop jump in the previous approach.
function M:maintain_topmost(visible, enabled)
  if not visible then return end
  if not reaper.FXThumb_SetWindowBehavior then return end
  if self.topmost_applied == enabled then return end
  -- Dock state starts with no native topmost application; avoid pointless
  -- failed lookups every frame when the browser is docked from startup.
  if not enabled and self.topmost_applied ~= true then return end
  local ok, ret = pcall(reaper.FXThumb_SetWindowBehavior, "FX Thumb Browser", enabled and 1 or 0)
  if ok and ret and ret ~= 0 then self.topmost_applied = enabled end
end

-- Build the ImGui window flags for the main browser window.
-- Undocked/floating windows opt into TopMost so REAPER maximizing/fullscreen
-- cannot put the browser behind the main window. Docked windows keep the
-- normal docker ordering.
function M.flags(opts)
  opts = opts or {}
  local flags = 0
  if reaper.ImGui_WindowFlags_None then flags = reaper.ImGui_WindowFlags_None() or 0 end
  if opts.topmost ~= false and reaper.ImGui_WindowFlags_TopMost then
    local ok, top = pcall(reaper.ImGui_WindowFlags_TopMost)
    if ok and type(top) == "number" then flags = flags | top end
  end
  return flags
end

function M.new(ctx, opts)
  opts = opts or {}
  local self = {
    ctx = ctx,
    debug_enabled = opts.debug_enabled == true,
    debug_file = opts.debug_file or (Config.data_dir .. "/window_debug.log"),
    restore_w = opts.width or M.DEFAULT_W,
    restore_h = opts.height or M.DEFAULT_H,
    startup_frames = opts.startup_frames or 20,
    force_restore_frames = 0,
    record_delay = 0,
    was_collapsed = false,
    pending_restore = false,
    frame_no = 0,
  }
  setmetatable(self, { __index = M })
  self:debug(string.format("BOOT keep=%.1fx%.1f", self.restore_w, self.restore_h))
  return self
end

function M:debug(msg)
  if not self.debug_enabled then return end
  local f = io.open(self.debug_file, "a")
  if not f then return end
  f:write(os.date("%H:%M:%S "), string.format("[f=%d] %s\n", self.frame_no, tostring(msg)))
  f:close()
end

function M:cond_always()
  if reaper.ImGui_Cond_Always then return reaper.ImGui_Cond_Always() end
  return nil
end

function M:set_next_size(w, h, cond)
  if reaper.ImGui_SetNextWindowSize then
    reaper.ImGui_SetNextWindowSize(self.ctx, w, h, cond)
  end
end

function M:apply_restore(reason)
  self.pending_restore = false
  self.force_restore_frames = 3
  self.record_delay = 30
  local cond = self:cond_always()
  if reaper.ImGui_SetNextWindowCollapsed then
    reaper.ImGui_SetNextWindowCollapsed(self.ctx, false, cond)
  end
  self:set_next_size(self.restore_w, self.restore_h, cond)
  self:debug(string.format("RESTORE_SET reason=%s target=%.1fx%.1f",
    tostring(reason), self.restore_w, self.restore_h))
end

function M:remember_size()
  if not reaper.ImGui_GetWindowSize then return end
  local w, h = reaper.ImGui_GetWindowSize(self.ctx)
  if w and h and w >= M.NORMAL_MIN_W and h >= M.NORMAL_MIN_H then
    if math.abs(w - self.restore_w) > 0.5 or math.abs(h - self.restore_h) > 0.5 then
      self.restore_w, self.restore_h = w, h
      self:debug(string.format("RECORD_SIZE %.1fx%.1f", self.restore_w, self.restore_h))
    end
  end
end

-- Call before ImGui_Begin. Applies the size/collapse overrides for this frame.
function M:before_begin()
  local cond = self:cond_always()
  if self.force_restore_frames > 0 then
    self.force_restore_frames = self.force_restore_frames - 1
    if reaper.ImGui_SetNextWindowCollapsed then
      reaper.ImGui_SetNextWindowCollapsed(self.ctx, false, cond)
    end
    self:set_next_size(self.restore_w, self.restore_h, cond)
    self:debug(string.format("RESTORE_APPLY left=%d target=%.1fx%.1f",
      self.force_restore_frames, self.restore_w, self.restore_h))
  elseif self.pending_restore then
    self:apply_restore("expand")
  elseif self.startup_frames > 0 then
    self.startup_frames = self.startup_frames - 1
    self.record_delay = 12
    self:set_next_size(M.DEFAULT_W, M.DEFAULT_H, cond)
    self:debug(string.format("STARTUP_SET left=%d target=%dx%d",
      self.startup_frames, M.DEFAULT_W, M.DEFAULT_H))
  end
end

-- Call after ImGui_Begin. Updates collapse detection and records a stable size.
function M:after_begin(visible)
  local cur_w, cur_h = 0, 0
  if reaper.ImGui_GetWindowSize then
    cur_w, cur_h = reaper.ImGui_GetWindowSize(self.ctx)
    cur_w, cur_h = cur_w or 0, cur_h or 0
  end
  local height_collapsed = cur_h > 0 and cur_h < M.COLLAPSED_H
  local collapsed_now = (not visible) or height_collapsed

  if collapsed_now then
    if not self.was_collapsed then
      self:debug(string.format("COLLAPSE_BEGIN visible=%s cur=%.1fx%.1f keep=%.1fx%.1f",
        tostring(visible), cur_w, cur_h, self.restore_w, self.restore_h))
    end
    self.was_collapsed = true
  elseif self.was_collapsed then
    self.was_collapsed = false
    self.pending_restore = true
    self:debug(string.format("EXPAND_BEGIN cur=%.1fx%.1f keep=%.1fx%.1f",
      cur_w, cur_h, self.restore_w, self.restore_h))
  elseif self.record_delay > 0 then
    self.record_delay = self.record_delay - 1
  else
    self:remember_size()
  end

  self.frame_no = self.frame_no + 1
  if self.frame_no % 30 == 0 then
    self:debug(string.format(
      "STATE visible=%s cur=%.1fx%.1f heightCollapsed=%s wasCollapsed=%s pending=%s force=%d recordDelay=%d startup=%d keep=%.1fx%.1f",
      tostring(visible), cur_w, cur_h, tostring(height_collapsed),
      tostring(self.was_collapsed), tostring(self.pending_restore),
      self.force_restore_frames, self.record_delay, self.startup_frames,
      self.restore_w, self.restore_h))
  end

  return {
    width = cur_w,
    height = cur_h,
    collapsed = collapsed_now,
    height_collapsed = height_collapsed,
  }
end

-- Call after Begin when visible. Extra fallback for engines that ignore the
-- SetNextWindowSize override after an expand.
function M:after_visible(visible)
  if visible and self.force_restore_frames > 0 and reaper.ImGui_SetWindowSizeEx then
    local cond = self:cond_always()
    reaper.ImGui_SetWindowSizeEx(self.ctx, "FX Thumb Browser", self.restore_w, self.restore_h, cond)
    self:debug(string.format("RESTORE_EX target=%.1fx%.1f", self.restore_w, self.restore_h))
  end
end

return M
