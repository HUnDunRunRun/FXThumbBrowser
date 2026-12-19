local M = {}

local Config  = require("fxthumb_config")
local Catalog = require("fxthumb_catalog")
local TaskLock = require("fxthumb_tasklock")
local Platform = require("fxthumb_platform")

local MAX_ACTIVE = 2
local THROTTLE = 0.5
local CURL_TIMEOUT = 12
local USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"

local state = nil

local function now()
  if reaper and reaper.time_precise then
    local ok, t = pcall(reaper.time_precise)
    if ok and t then return t end
  end
  return os.time()
end

local function trim(s)
  return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function norm(s)
  return (tostring(s or ""):lower():gsub("[^%w]", ""))
end

local function urlencode(s)
  return (tostring(s or ""):gsub("([^%w%-_%.~])", function(c)
    return string.format("%%%02X", string.byte(c))
  end))
end

local function sha1(s)
  if Config.hash then return Config.hash(s) end
  local h = 0
  for i = 1, #s do h = (h * 31 + s:byte(i)) % 2147483647 end
  return string.format("%08x", h)
end

local function utf8_char(cp)
  cp = tonumber(cp) or 0
  if cp < 0x80 then return string.char(cp) end
  if cp < 0x800 then
    return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)
  end
  if cp < 0x10000 then
    return string.char(0xE0 + math.floor(cp / 4096),
      0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
  end
  return string.char(0xF0 + math.floor(cp / 262144),
    0x80 + math.floor(cp / 4096) % 64,
    0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

local function html_unescape(s)
  s = tostring(s or "")
  s = s:gsub("&#[xX](%x+);", function(h) return utf8_char(tonumber(h, 16)) end)
  s = s:gsub("&#(%d+);", function(n) return utf8_char(tonumber(n, 10)) end)
  local map = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'", nbsp = " " }
  s = s:gsub("&(%a+);", function(n) return map[n] or ("&" .. n .. ";") end)
  return s
end

local function strip_html(s)
  s = tostring(s or "")
  s = s:gsub("<script[^>]*>.-</script>", " ")
  s = s:gsub("<style[^>]*>.-</style>", " ")
  s = s:gsub("<[^>]+>", " ")
  s = html_unescape(s)
  s = s:gsub("%s+", " ")
  return trim(s)
end

local function tokens(s)
  local out, seen = {}, {}
  for w in tostring(s or ""):lower():gmatch("[%w]+") do
    if (#w >= 2 or w:match("%d")) and not seen[w] then
      seen[w] = true
      out[#out + 1] = w
    end
  end
  return out
end

local function score_text(text, query)
  local plain = tostring(text or "")
  local lt = " " .. plain:lower():gsub("[^%w]+", " ") .. " "
  local score = 0
  local qn = norm(query)
  if qn ~= "" and norm(plain):find(qn, 1, true) then score = score + 100 end
  for _, t in ipairs(tokens(query)) do
    if lt:find(" " .. t .. " ", 1, true) then score = score + 10 end
  end
  return score
end

-- 搜索结果必须真的指向"查询的这个插件"，不能因为页面里出现 channel strip /
-- compressor 之类的通用词就接受一个完全不同的产品（例如 MetricAB ->
-- Sculpt 的旧误判）。
local function product_match(query, ...)
  local qt = tokens(query)
  if #qt == 0 then return true end
  local parts = {}
  for i = 1, select("#", ...) do
    parts[#parts + 1] = tostring(select(i, ...) or "")
  end
  local hay = norm(table.concat(parts, " "))
  local hit = 0
  for _, t in ipairs(qt) do
    if hay:find(t, 1, true) then hit = hit + 1 end
  end
  local need = (#qt <= 2) and #qt or math.ceil(#qt * 0.7)
  return hit >= need
end

-- 取出对象里某个字段的原始值（字符串 / 数组 / 简单对象均可），遇到顶层逗号停止。
local function get_json_raw(obj, field)
  local key = '"' .. field .. '"'
  local p = obj:find(key, 1, true)
  if not p then return nil end
  local i = p + #key
  while i <= #obj and obj:sub(i, i) ~= ":" do i = i + 1 end
  if i > #obj then return nil end
  i = i + 1
  while i <= #obj and obj:sub(i, i):match("%s") do i = i + 1 end
  if i > #obj then return nil end
  local start = i
  if obj:sub(i, i) == '"' then
    i = i + 1
    local esc = false
    while i <= #obj do
      local c = obj:sub(i, i)
      if esc then esc = false
      elseif c == "\\" then esc = true
      elseif c == '"' then break end
      i = i + 1
    end
    return obj:sub(start, i)
  end
  local depth = 0
  local in_str, esc = false, false
  while i <= #obj do
    local c = obj:sub(i, i)
    if in_str then
      if esc then esc = false
      elseif c == "\\" then esc = true
      elseif c == '"' then in_str = false end
    else
      if c == '"' then in_str = true
      elseif c == "{" or c == "[" then depth = depth + 1
      elseif c == "}" or c == "]" then
        if depth > 0 then depth = depth - 1 end
        if depth == 0 then
          i = i + 1
          break
        end
      elseif c == "," and depth == 0 then
        break
      end
    end
    i = i + 1
  end
  return trim(obj:sub(start, i - 1))
end

local function decode_quoted(s)
  s = tostring(s or "")
  if s:sub(1, 1) == '"' then s = s:sub(2) end
  if s:sub(-1) == '"' then s = s:sub(1, -2) end
  local i, out = 1, {}
  while i <= #s do
    local c = s:sub(i, i)
    if c == "\\" then
      local n = s:sub(i + 1, i + 1)
      if n == "u" then
        local cp = tonumber(s:sub(i + 2, i + 5), 16)
        if cp then
          if cp >= 0xD800 and cp <= 0xDBFF and s:sub(i + 6, i + 7) == "\\u" then
            local low = tonumber(s:sub(i + 8, i + 11), 16)
            if low and low >= 0xDC00 and low <= 0xDFFF then
              cp = 0x10000 + (cp - 0xD800) * 1024 + (low - 0xDC00)
              i = i + 12
            else
              i = i + 6
            end
          else
            i = i + 6
          end
          out[#out + 1] = utf8_char(cp)
        else
          i = i + 6
        end
      else
        local map = { n = "\n", r = "\r", t = "\t", b = "\b", f = "\f",
          ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
        out[#out + 1] = map[n] or n
        i = i + 2
      end
    else
      out[#out + 1] = c
      i = i + 1
    end
  end
  return table.concat(out)
end

local function get_json_string(obj, field)
  local raw = get_json_raw(obj, field)
  if not raw or raw:sub(1, 1) ~= '"' then return nil end
  return decode_quoted(raw)
end

local function get_json_strings(obj, field)
  local raw = get_json_raw(obj, field)
  if not raw or raw == "" then return {} end
  local out = {}
  if raw:sub(1, 1) == '"' then
    local s = decode_quoted(raw)
    if s ~= "" then out[1] = s end
  elseif raw:sub(1, 1) == "[" then
    local i = 1
    while i <= #raw do
      local a = raw:find('"', i, true)
      if not a then break end
      local j = a + 1
      local esc = false
      while j <= #raw do
        local c = raw:sub(j, j)
        if esc then esc = false
        elseif c == "\\" then esc = true
        elseif c == '"' then break end
        j = j + 1
      end
      local s = decode_quoted(raw:sub(a, math.min(#raw, j)))
      if s ~= "" then out[#out + 1] = s end
      i = j + 1
    end
  end
  return out
end

local function scan_objects(json, lb)
  local objs = {}
  local i = lb + 1
  local depth, start = 0, nil
  local in_str, esc = false, false
  while i <= #json do
    local c = json:sub(i, i)
    if in_str then
      if esc then esc = false
      elseif c == "\\" then esc = true
      elseif c == '"' then in_str = false end
    else
      if c == '"' then in_str = true
      elseif c == "{" then
        if depth == 0 then start = i end
        depth = depth + 1
      elseif c == "}" then
        if depth > 0 then
          depth = depth - 1
          if depth == 0 and start then
            objs[#objs + 1] = json:sub(start, i)
            start = nil
          end
        end
      elseif c == "]" and depth == 0 then
        break
      end
    end
    i = i + 1
  end
  return objs
end

local function find_array_objects(json, key)
  local p = json:find('"' .. key .. '"', 1, true)
  if not p then return {} end
  local lb = json:find("[", p + #key, true)
  if not lb then return {} end
  return scan_objects(json, lb)
end

local function root_array_objects(json)
  local lb = json:find("[", 1, true)
  if not lb then return {} end
  return scan_objects(json, lb)
end

local function absolute_url(host, path)
  path = tostring(path or "")
  if path == "" then return "" end
  if path:match("^https?://") then return (path:gsub("%?.*$", "")) end
  if path:sub(1, 1) ~= "/" then path = "/" .. path end
  return "https://" .. (host or "") .. (path:gsub("%?.*$", ""))
end

local function adapter_for(host)
  host = tostring(host or ""):lower()
  if host == "www.plugin-alliance.com" or host == "www.uaudio.com"
     or host == "www.izotope.com" then
    return "shopify"
  end
  if host == "www.waves.com" then return "waves" end
  if host == "www.fabfilter.com" or host == "www.soundtoys.com" then
    return "wordpress"
  end
  return "bing"
end

local function build_url(host, adapter, query)
  local q = urlencode(query)
  if adapter == "shopify" then
    return "https://" .. host .. "/search/suggest.json?q=" .. q
      .. "&resources%5Btype%5D=product&resources%5Blimit%5D=10"
  elseif adapter == "waves" then
    return "https://" .. host .. "/search?q=" .. q
  elseif adapter == "wordpress" then
    return "https://" .. host .. "/?s=" .. q
  end
  return "https://www.bing.com/search?q=" .. q .. "&mkt=en-US&setlang=en-US&FORM=BESBTB"
end

local function page_provider(host, adapter)
  if host and host ~= "" then return host end
  return adapter or "web"
end

local function result_meta(host, adapter, url, r, title, extra)
  local meta = {
    provider = page_provider(host, adapter),
    url = url or "",
    title = title or "",
    kinds = r and r.kinds or { "Other" },
    use_cases = r and r.use_cases or {},
    confidence = r and r.confidence or 0.2,
    source = r and r.source or "fallback",
    categories = r and r.categories or {},
    checked_at = os.date("%Y-%m-%d %H:%M:%S"),
  }
  for k, v in pairs(extra or {}) do meta[k] = v end
  return meta
end

local function classify_product(meta)
  local r = Catalog.classify_meta(meta)
  return r.kind, r
end

-- Shopify：官方产品搜索 JSON（产品标题/正文/标签/type）优先，失败才回退文本规则。
local function parse_shopify(text, query, host)
  local products = find_array_objects(text, "products")
  local best, best_score = nil, -1
  for _, obj in ipairs(products) do
    local title = get_json_string(obj, "title") or ""
    local body = get_json_string(obj, "body") or ""
    local ptype = get_json_string(obj, "type") or ""
    local tags = get_json_strings(obj, "tags")
    local tags_text = table.concat(tags, " ")
    local vendor = get_json_string(obj, "vendor") or ""
    local plain = strip_html(title .. " " .. body .. " " .. tags_text .. " " .. ptype)
    local sc = score_text(plain, query) + score_text(title, query)
    local url = absolute_url(host, get_json_string(obj, "url") or get_json_string(obj, "handle") or "")
    if product_match(query, title, url, vendor) and (not best or sc > best_score) then
      best = {
        title = title, body = body, ptype = ptype, tags = tags, tags_text = tags_text,
        url = url, vendor = vendor,
      }
      best_score = sc
    end
  end
  if not best then return nil end
  local url = best.url
  local plain_body = strip_html(best.body)
  local meta = {
    title = best.title,
    description = plain_body,
    body = plain_body,
    text = plain_body,
    vendor = best.vendor,
    use_case_text = best.title .. " " .. plain_body .. " " .. (best.tags_text or "") .. " " .. best.ptype,
    tags = best.tags,
    categories = {},
  }
  -- product type 是 Shopify 的官方分类字段，先直接映射；标题里偶尔也带厂商分类名。
  if best.ptype ~= "" then meta.categories[#meta.categories + 1] = best.ptype end
  for _, c in ipairs(Catalog.detect_categories(best.title .. " " .. best.ptype)) do
    meta.categories[#meta.categories + 1] = c
  end
  local kind, r = classify_product(meta)
  local out = result_meta(host, "shopify", url, r, best.title)
  -- 官方结构化分类不清楚时再抓一次产品页，尝试页面里的分类/描述/JSON-LD。
  if url ~= "" and (kind == "Other" or r.source == "fallback"
      or r.source == "rule" or r.source == "online_text") then
    out.follow_url = url
  end
  return kind, url, best.title, out
end

local function parse_waves(text, query, host)
  local p = text:find("initial-search-results", 1, true)
  if not p then return nil end
  local tag_end = text:find(">", p, true)
  if not tag_end then return nil end
  local close = text:find("</div>", tag_end, true)
  if not close then return nil end
  local json = html_unescape(text:sub(tag_end + 1, close - 1))
  local objs = root_array_objects(json)
  local best, best_score = nil, -1
  for _, obj in ipairs(objs) do
    local name = get_json_string(obj, "documentName") or ""
    local desc = get_json_string(obj, "documentPageDescription") or ""
    local path = get_json_string(obj, "documentUrlPath") or ""
    local item_url = absolute_url(host, path)
    local plain = strip_html(name .. " " .. desc)
    local sc = score_text(plain, query) + score_text(name, query)
    if product_match(query, name, item_url) and (not best or sc > best_score) then
      best = { name = name, desc = desc, path = path }
      best_score = sc
    end
  end
  if not best then return nil end
  local url = absolute_url(host, best.path)
  local meta = {
    title = best.name,
    description = best.desc,
    text = best.desc,
    vendor = "Waves",
    use_case_text = best.name .. " " .. best.desc,
    tags = {},
    categories = Catalog.detect_categories(best.name),
  }
  local kind, r = classify_product(meta)
  local out = result_meta(host, "waves", url, r, best.name)
  if url ~= "" then out.follow_url = url end
  return kind, url, best.name, out
end

local function extract_links(html)
  local links = {}
  for href, inner in tostring(html or ""):gmatch('<a%s+[^>]-href=["\']([^"\']+)["\'][^>]*>(.-)</a>') do
    local text = strip_html(inner)
    if text ~= "" and not href:match("^#") and not href:match("^javascript:") then
      links[#links + 1] = { href = href, text = text }
    end
  end
  return links
end

local function best_link(links, query)
  local best, best_score = nil, -1
  for _, link in ipairs(links) do
    if not product_match(query, link.text, link.href) then
      -- skip navigation / unrelated search results
    else
    local sc = score_text(link.text .. " " .. link.href, query)
    local lh = link.href:lower()
    if lh:find("/product", 1, true) or lh:find("/plugin", 1, true) then sc = sc + 20 end
    if lh:find("/news", 1, true) or lh:find("/blog", 1, true) then sc = sc - 15 end
    if lh:match("%.css$") or lh:match("%.js$") then sc = sc - 100 end
    if sc > best_score then best, best_score = link, sc end
    end
  end
  if best_score <= 0 then return nil end
  return best
end

local function parse_wordpress(text, query, host)
  local links = extract_links(text)
  local link = best_link(links, query)
  if not link then return nil end
  local plain = strip_html(text)
  local center = nil
  if link then
    local anchor = link.text:lower()
    if anchor ~= "" then
      local p = plain:lower():find(anchor, 1, true)
      if p then center = p end
    end
  end
  if not center then
    local q = tostring(query or ""):lower()
    if q ~= "" then center = plain:lower():find(q, 1, true) end
  end
  if not center then
    for _, t in ipairs(tokens(query)) do
      local p = plain:lower():find(t, 1, true)
      if p then center = p; break end
    end
  end
  if not center then return nil end
  local a = math.max(1, center - 450)
  local b = math.min(#plain, center + 1600)
  local window = plain:sub(a, b)
  local url = link and absolute_url(host, link.href) or ""
  local title = link and link.text or ""
  local meta = {
    title = title,
    description = window,
    text = window,
    use_case_text = title .. " " .. window,
    tags = {},
    categories = Catalog.detect_categories(title .. " " .. window),
  }
  local kind, r = classify_product(meta)
  local out = result_meta(host, "wordpress", url, r, title)
  if url ~= "" then out.follow_url = url end
  return kind, url, title, out
end

local function parse_bing(text, query, host)
  local best, best_score, best_url, best_title = nil, -1, "", ""
  for block in tostring(text or ""):gmatch('<li class="b_algo"[^>]*>(.-)</li>') do
    local title = ""
    local href = ""
    local a = block:match('href=["\']([^"\']+)["\']')
    local t = block:match("<h2[^>]*>(.-)</h2>")
    if t then title = strip_html(t) end
    if a then href = a end
    local plain = strip_html(block)
    local sc = score_text(plain, query) + score_text(title, query)
    local lh = href:lower()
    if not (lh:match("%.css$") or lh:match("%.js$") or lh:find("javascript:", 1, true))
       and product_match(query, title, href) and sc > best_score then
      best, best_score, best_url, best_title = plain, sc, href, title
    end
  end
  if not best or best_score <= 0 then return nil end
  local url = best_url ~= "" and best_url or ("https://" .. (host or "www.bing.com"))
  local meta = {
    title = best_title,
    description = best,
    text = best,
    use_case_text = best_title .. " " .. best,
    tags = {},
    categories = Catalog.detect_categories(best_title),
  }
  local kind, r = classify_product(meta)
  local out = result_meta(host or "www.bing.com", "bing", url, r, best_title)
  return kind, url, best_title, out
end

-- 抓取具体产品页后解析：优先 meta/og/JSON-LD/title/h1 的结构化信息，
-- 再结合正文窗口做文本规则判断。
local function find_meta_content(html, key)
  local lh = html:lower()
  local out = {}
  for tag in lh:gmatch("<meta[^>]+>") do
    local name = tag:match('name=["\']([^"\']+)["\']') or tag:match('property=["\']([^"\']+)["\']')
    if name and name:lower() == key then
      local content = tag:match('content=["\']([^"\']*)["\']') or tag:match("content='([^']*)'")
      if content and content ~= "" then out[#out + 1] = html_unescape(content) end
    end
  end
  return out
end

local function extract_title(html)
  local t = html:match("<title[^>]*>(.-)</title>")
  if t then return strip_html(t) end
  return ""
end

local function extract_h1(html)
  local h = html:match("<h1[^>]*>(.-)</h1>")
  if h then return strip_html(h) end
  return ""
end

local function parse_page(text, query, host, page_url, title_hint)
  local html = tostring(text or "")
  local title = extract_title(html)
  if title == "" then title = title_hint or "" end
  local h1 = extract_h1(html)
  local descriptions = find_meta_content(html, "og:description")
  for _, d in ipairs(find_meta_content(html, "description")) do descriptions[#descriptions + 1] = d end
  local description = table.concat(descriptions, " ")

  local cats, tags = {}, {}
  for block in html:gmatch('<script[^>]*application/ld%+json[^>]*>(.-)</script>') do
    local name = get_json_string(block, "name")
    if name and name ~= "" and title == "" then title = name end
    local d = get_json_string(block, "description")
    if d and d ~= "" then description = description .. " " .. d end
    for _, c in ipairs(get_json_strings(block, "category")) do cats[#cats + 1] = c end
    for _, c in ipairs(get_json_strings(block, "product_type")) do cats[#cats + 1] = c end
    for _, c in ipairs(get_json_strings(block, "keywords")) do
      for part in tostring(c):gmatch("[^,]+") do tags[#tags + 1] = trim(part) end
    end
  end
  -- 产品页的 head/nav/header/footer 里常带整站分类菜单（例如
  -- "Consoles & Channel Strips"）；只保留正文，避免导航词把标题里的
  -- 具体功能类型覆盖成 Channel Strip 等错误大类。
  local content_html = html
    :gsub("<head[^>]*>.-</head>", " ")
    :gsub("<nav[^>]*>.-</nav>", " ")
    :gsub("<header[^>]*>.-</header>", " ")
    :gsub("<footer[^>]*>.-</footer>", " ")
  local plain = strip_html(content_html)
  if query and query ~= "" and not product_match(query, title, h1, page_url or "",
      plain:sub(1, 4000)) then
    return nil
  end
  local center = nil
  local q = tostring(query or ""):lower()
  if q ~= "" then center = plain:lower():find(q, 1, true) end
  if not center and title ~= "" then center = plain:lower():find(title:lower(), 1, true) end
  if not center then
    for _, t in ipairs(tokens(query)) do
      local p = plain:lower():find(t, 1, true)
      if p then center = p; break end
    end
  end
  local window
  if center then
    window = plain:sub(math.max(1, center - 600), math.min(#plain, center + 2400))
  else
    window = plain:sub(1, 3000)
  end

  local structured = title .. " " .. h1 .. " " .. table.concat(cats, " ") .. " " .. table.concat(tags, " ")
  for _, c in ipairs(Catalog.detect_categories(structured)) do cats[#cats + 1] = c end

  local meta = {
    title = title,
    description = description,
    text = window,
    body = window,
    use_case_text = structured,
    tags = tags,
    categories = cats,
  }
  local kind, r = classify_product(meta)
  local url = page_url or ""
  local out = result_meta(host, "page", url, r, title)
  out.categories = r.categories or cats
  return kind, url, title, out
end

-- 导出给测试使用：不触网，只测响应解析和类型判断。
function M.parse_response(adapter, text, query, host, title_hint)
  if adapter == "shopify" then return parse_shopify(text, query, host) end
  if adapter == "waves" then return parse_waves(text, query, host) end
  if adapter == "wordpress" then return parse_wordpress(text, query, host) end
  if adapter == "bing" then return parse_bing(text, query, host) end
  if adapter == "page" then return parse_page(text, query, host, nil, title_hint) end
  return nil
end

function M.parse_page(text, query, host, page_url, title_hint)
  return parse_page(text, query, host, page_url, title_hint)
end

function M.adapter_for(host) return adapter_for(host) end
function M.build_url(host, adapter, query) return build_url(host, adapter, query) end

local jobs_seq = 0
local function jobs_dir()
  local d = Config.data_dir .. "/online_jobs"
  reaper.RecursiveCreateDirectory(d, 0)
  return d
end

local function spawn(job, url, stage)
  jobs_seq = jobs_seq + 1
  local base = sha1(job.key) .. "_" .. tostring(jobs_seq)
  local dir = jobs_dir()
  local out = dir .. "/" .. base .. ".out"
  local status = dir .. "/" .. base .. ".status"
  local tmp = dir .. "/" .. base .. ".tmp"
  local pidfile = dir .. "/" .. base .. ".pid"
  os.remove(out)
  os.remove(status)
  os.remove(tmp)
  os.remove(pidfile)
  local cmd = Platform.curl .. " -g -L -sS --compressed -m " .. tostring(CURL_TIMEOUT)
    .. " -A " .. Config.shell_quote(USER_AGENT)
    .. " " .. Config.shell_quote(url)
    .. " -o " .. Config.shell_quote(out)
    .. "; printf '%s' $? > " .. Config.shell_quote(tmp)
    .. "; mv -f " .. Config.shell_quote(tmp) .. " " .. Config.shell_quote(status)
  local launch = "( " .. cmd .. " ) & echo $! > " .. Config.shell_quote(pidfile)
  os.execute("sh -c " .. Config.shell_quote(launch) .. " >/dev/null 2>&1")
  job.out, job.status, job.tmp, job.pidfile = out, status, tmp, pidfile
  job.url, job.stage = url, stage or "search"
  state.active[job.key] = job
  state.active_count = (state.active_count or 0) + 1
  state.last_spawn = now()
end

local function cleanup_job(job, kill_process)
  if job.pidfile then
    if kill_process then
      local f = io.open(job.pidfile, "r")
      local pid = f and f:read("*l") or nil
      if f then f:close() end
      if pid and pid:match("^%d+$") then
        os.execute("kill " .. pid .. " 2>/dev/null")
      end
    end
    os.remove(job.pidfile)
  end
  if job.status then os.remove(job.status) end
  if job.out then os.remove(job.out) end
  if job.tmp then os.remove(job.tmp) end
end

local function make_job(p)
  local name = Catalog.search_name(p)
  local vendor = p.vendor or ""
  local host = Catalog.vendor_domain(vendor)
  local adapter = host and adapter_for(host) or "bing"
  local query = name
  if query == "" then query = p.base or p.name or "" end
  local build_query = query
  if adapter == "bing" and vendor ~= "" then build_query = query .. " " .. vendor end
  return {
    key = Catalog.online_key(p),
    plugin = p,
    query = query,
    name = name,
    vendor = vendor,
    host = host,
    adapter = adapter,
    stage = "search",
    url = build_url(host, adapter, build_query),
  }
end

function M.start(plugins, callbacks)
  if state and state.running then
    return false, "联网识别正在进行，请稍候或先停止"
  end
  local groups, queue = {}, {}
  for _, p in ipairs(plugins or {}) do
    if not p.kind_custom and not p.online_checked then
      local job = make_job(p)
      if job.key ~= "|" and not groups[job.key] then
        groups[job.key] = true
        queue[#queue + 1] = job
      end
    end
  end
  if #queue == 0 then
    return false, "没有待联网识别的插件（已校对的可在卡片右键单独重查）"
  end
  local locked, lock_msg = TaskLock.acquire("online")
  if not locked then return false, lock_msg end
  state = {
    running = true,
    queue = queue,
    next_index = 1,
    active = {},
    active_count = 0,
    total = #queue,
    done = 0,
    found = 0,
    missed = 0,
    callbacks = callbacks or {},
    last_spawn = now() - THROTTLE,
  }
  return true, "开始联网校对类型：共 " .. tostring(#queue) .. " 组"
end

function M.start_single(p, callbacks)
  if state and state.running then
    return false, "联网识别正在进行，请稍候或先停止"
  end
  local locked, lock_msg = TaskLock.acquire("online")
  if not locked then return false, lock_msg end
  local job = make_job(p)
  state = {
    running = true,
    queue = { job },
    next_index = 1,
    active = {},
    active_count = 0,
    total = 1,
    done = 0,
    found = 0,
    missed = 0,
    callbacks = callbacks or {},
    last_spawn = now() - THROTTLE,
  }
  return true, "正在联网识别：" .. (job.name ~= "" and job.name or p.name or "")
end

function M.stop()
  if not state then return end
  for _, job in pairs(state.active or {}) do
    cleanup_job(job, true)
  end
  state.running = false
  state.queue = {}
  state.active = {}
  state.active_count = 0
  state.callbacks = {}
  TaskLock.release()
end

function M.is_running()
  return state ~= nil and state.running == true
end

local function finish_job(job, kind, url, title, meta)
  local cb = state.callbacks or {}
  local accepted = kind and kind ~= "Other"
    and (not meta or (tonumber(meta.confidence) or 0) >= 0.45)
  if accepted then
    local source = (meta and (meta.provider or meta.url)) or url or job.host or job.adapter
    Catalog.store_online_result(job.key, kind, source, meta or { url = url })
    state.found = state.found + 1
    if cb.on_result then cb.on_result(job.key, kind, source, job.plugin, meta) end
  else
    state.missed = state.missed + 1
  end
  state.done = state.done + 1
  if cb.on_progress then
    cb.on_progress(state.done, state.total, job.plugin, kind, title)
  end
end

function M.tick()
  if not state or not state.running then return end
  local cb = state.callbacks or {}
  for key, job in pairs(state.active) do
    local st = io.open(job.status, "r")
    if st then
      local code = st:read("*l")
      st:close()
      local text = ""
      local f = io.open(job.out, "r")
      if f then text = f:read("*a") or ""; f:close() end
      cleanup_job(job, false)
      state.active[key] = nil
      state.active_count = math.max(0, (state.active_count or 1) - 1)

      local kind, url, title, meta
      if tostring(code) == "0" and text ~= "" then
        if job.stage == "page" then
          kind, url, title, meta = parse_page(text, job.query, job.host, job.follow_url, job.follow_title)
        else
          kind, url, title, meta = M.parse_response(job.adapter, text, job.query, job.host)
        end
      end

      local follow = meta and meta.follow_url
      if follow and follow ~= "" and job.stage ~= "page" then
        -- 搜索响应只拿到候选链接时，继续抓官方产品页作为强证据。
        job.fallback_kind, job.fallback_url, job.fallback_title, job.fallback_meta = kind, url, title, meta
        job.stage = "page"
        job.follow_url = follow
        job.follow_title = title or ""
        spawn(job, follow, "page")
      else
        if (not kind or kind == "Other") and job.fallback_kind then
          kind, url, title, meta = job.fallback_kind, job.fallback_url, job.fallback_title, job.fallback_meta
        end
        finish_job(job, kind, url, title, meta)
      end
    end
  end

  while (state.active_count or 0) < MAX_ACTIVE and state.next_index <= #state.queue do
    if now() - (state.last_spawn or 0) < THROTTLE then break end
    local job = state.queue[state.next_index]
    state.next_index = state.next_index + 1
    if job and not state.active[job.key] then spawn(job, job.url, "search") end
  end

  if (state.active_count or 0) == 0 and state.next_index > #state.queue then
    local done, found, missed = state.done, state.found, state.missed
    local final_cb = cb
    state.running = false
    state.queue = {}
    state.active = {}
    TaskLock.release()
    if final_cb.on_done then final_cb.on_done(done, found, missed) end
  end
end

return M
