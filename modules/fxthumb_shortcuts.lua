-- Keyboard shortcuts. Kept separate from the drawing code so focus/navigation
-- rules can evolve without touching the layout and card modules.
local M = {}

local function key_value(ctx, name)
  local v = reaper["ImGui_Key_" .. name]
  if type(v) == "function" then
    local ok, result = pcall(v)
    v = ok and result or nil
  end
  return v
end

local function key_pressed(ctx, name)
  local k = key_value(ctx, name)
  if not k or not reaper.ImGui_IsKeyPressed then return false end
  local ok, result = pcall(reaper.ImGui_IsKeyPressed, ctx, k)
  return ok and result == true
end

local function key_down(ctx, name)
  local k = key_value(ctx, name)
  if not k or not reaper.ImGui_IsKeyDown then return false end
  local ok, result = pcall(reaper.ImGui_IsKeyDown, ctx, k)
  return ok and result == true
end

local function ctrl_down(ctx)
  return key_down(ctx, "LeftCtrl") or key_down(ctx, "RightCtrl")
    or key_down(ctx, "LeftSuper") or key_down(ctx, "RightSuper")
end

function M.handle(ctx, state, ops)
  if not reaper.ImGui_IsKeyPressed then return end
  ops = ops or {}
  if ctrl_down(ctx) then
    if key_pressed(ctx, "F") then state.focus_search = true end
    if key_pressed(ctx, "K") then state.open_command_palette = true end
    if key_pressed(ctx, "Z") then
      local active = reaper.ImGui_IsAnyItemActive and reaper.ImGui_IsAnyItemActive(ctx)
      if not active and ops.undo then ops.undo() end
    end
    return
  end
  local active = reaper.ImGui_IsAnyItemActive and reaper.ImGui_IsAnyItemActive(ctx)
  if active then return end
  if key_pressed(ctx, "F5") then state.rescan = true end
  if key_pressed(ctx, "Slash") then state.focus_search = true end
  local list = state.visible or {}
  local count = #list
  local cols = math.max(3, math.min(4, tonumber(state.cols) or 4))
  local idx = math.max(1, math.min(count, tonumber(state.focus_index) or 1))
  local function move_focus(delta)
    if count <= 0 then return end
    if not state.keyboard_focus then
      state.focus_index = 1
      state.keyboard_focus = true
      state.scroll_to_focus = true
      return
    end
    state.focus_index = math.max(1, math.min(count, idx + delta))
    state.scroll_to_focus = true
  end
  if key_pressed(ctx, "Right") and count > 0 then
    move_focus(1)
  end
  if key_pressed(ctx, "Left") and count > 0 then
    move_focus(-1)
  end
  if key_pressed(ctx, "Down") and count > 0 then
    move_focus(cols)
  end
  if key_pressed(ctx, "Up") and count > 0 then
    move_focus(-cols)
  end
  if key_pressed(ctx, "Enter") and count > 0 then
    local p = list[state.focus_index or 1]
    if p and ops.activate then ops.activate(p) end
  end
  if key_pressed(ctx, "Space") and count > 0 then
    local p = list[state.focus_index or 1]
    if p and ops.favorite then ops.favorite(p) end
  end
  if key_pressed(ctx, "Escape") and (state.search or "") ~= "" then
    state.search = ""
    state.refilter = true
  end
  if key_pressed(ctx, "Delete") and ops.selected_count and ops.selected_count() > 0 then
    if ops.clear_selected then ops.clear_selected() end
    state.message = "已清除多选"
  end
end

return M
