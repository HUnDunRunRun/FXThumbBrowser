local M = {}

function M.os()
  local name = ""
  if reaper.GetOS then name = tostring(reaper.GetOS() or "") end
  if name == "" and jit and jit.os then name = tostring(jit.os) end
  return name:lower()
end

function M.is_macos()
  local name = M.os()
  return name:find("mac", 1, true) ~= nil or name:find("osx", 1, true) ~= nil
end

function M.is_windows()
  return M.os():find("win", 1, true) ~= nil
end

function M.is_linux()
  return M.os():find("linux", 1, true) ~= nil
end

function M.supports_capture()
  return M.is_macos()
end

function M.capture_unavailable_message()
  if M.is_windows() then
    return "当前平台暂不支持自动抓图（仅 macOS），可使用“剪贴板贴图”手动补图"
  end
  if M.is_linux() then
    return "当前平台暂不支持自动抓图（仅 macOS），可使用“剪贴板贴图”手动补图"
  end
  return "当前平台暂不支持自动抓图（仅 macOS），可使用“剪贴板贴图”手动补图"
end

M.sh = "/bin/sh"
M.osascript = "/usr/bin/osascript"
M.screencapture = "/usr/sbin/screencapture"
M.sips = "/usr/bin/sips"
M.curl = "curl"

return M
