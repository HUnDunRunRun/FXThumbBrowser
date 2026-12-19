-- UTF-8-safe text utilities shared by the browser UI and tests.
-- All truncation happens on code point boundaries; invalid byte sequences are
-- replaced with "?" instead of being allowed to leak a broken half character
-- into ImGui's text renderer.

local M = {}

local function has_utf8()
  return type(utf8) == "table" and utf8.len and utf8.offset and utf8.codepoint
end

local function char_len(byte)
  if byte < 0x80 then return 1 end
  if byte >= 0xC2 and byte <= 0xDF then return 2 end
  if byte >= 0xE0 and byte <= 0xEF then return 3 end
  if byte >= 0xF0 and byte <= 0xF4 then return 4 end
  return nil
end

function M.sanitize(s)
  if s == nil then return "" end
  s = tostring(s)
  if not has_utf8() then return s end
  if utf8.len(s) then return s end
  local out = {}
  local i, n = 1, #s
  while i <= n do
    local len = char_len(s:byte(i) or 0)
    local ok = false
    if len and i + len - 1 <= n then
      ok = pcall(utf8.codepoint, s, i, i + len - 1)
    end
    if ok then
      out[#out + 1] = s:sub(i, i + len - 1)
      i = i + len
    else
      out[#out + 1] = "?"
      i = i + 1
    end
  end
  return table.concat(out)
end

function M.strlen(s)
  s = M.sanitize(s)
  if has_utf8() and utf8.len then
    local n = utf8.len(s)
    if n then return n end
  end
  return #s
end

-- Return the first `n` code points, never splitting a multibyte sequence.
function M.prefix(s, n)
  s = M.sanitize(s)
  if n == nil or n <= 0 then return "" end
  if has_utf8() then
    local len = utf8.len(s)
    if not len then return s end
    if len <= n then return s end
    local cut = utf8.offset(s, n + 1)
    if not cut then return s end
    return s:sub(1, cut - 1)
  end
  return s:sub(1, n)
end

function M.trunc(s, n)
  s = M.sanitize(s)
  n = tonumber(n) or 0
  if n <= 0 then return "" end
  local len = M.strlen(s)
  if len <= n then return s end
  return M.prefix(s, n - 1) .. "…"
end

M.has_utf8 = has_utf8

return M
