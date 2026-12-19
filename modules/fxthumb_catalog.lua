local M = {}

local Config = require("fxthumb_config")
local Collections = require("fxthumb_collections")
local Tags = require("fxthumb_tags")
local Rules = require("fxthumb_rules")
local Overrides = require("fxthumb_catalog_overrides")
local OnlineCache = require("fxthumb_catalog_cache")
local CrashGuard = require("fxthumb_crash_guard")

-- 插件格式前缀（VST3/AU/CLAP...），不是"类型分类"本身
local TYPE_PREFIXES = {
  { "VST3i:", "VST3i" }, { "VST3:", "VST3" }, { "VST:", "VST" },
  { "AUi:", "AUi" }, { "AU:", "AU" }, { "CLAP:", "CLAP" },
  { "JS:", "JS" }, { "DXi:", "DXi" }, { "DX:", "DX" }, { "LV2:", "LV2" },
}

-- 功能类型只描述"插件做什么"；使用场景单独一维，避免把 Guitar / Mastering / Mixing
-- 这类用途混进功能类型。
M.KINDS = {
  "All", "EQ", "Compressor", "Dynamics", "Saturator", "Distortion",
  "Reverb", "Delay", "Modulation", "Filter", "Channel Strip", "Amp/Cab",
  "Analyzer", "Pitch", "Spatial", "Instrument", "Restoration", "Utility", "Other",
}

M.USE_CASES = {
  "All", "Guitar & Bass", "Vocals", "Drums", "Keys / Synth", "Piano",
  "Strings", "Brass", "Mastering", "Mixing", "Sound Design", "Virtual Instruments",
}

local KIND_SET, USE_CASE_SET = {}, {}
for _, k in ipairs(M.KINDS) do KIND_SET[k] = true end
for _, k in ipairs(M.USE_CASES) do USE_CASE_SET[k] = true end

local function valid_kind(k)
  return k ~= nil and k ~= "All" and KIND_SET[k] == true
end

local function valid_use_case(k)
  return k ~= nil and k ~= "All" and USE_CASE_SET[k] == true
end

-- 旧版本的 Guitar / Bass / Mastering / Mixing 等属于使用场景，不是功能类型；
-- 用于兼容旧的手动覆盖文件和旧筛选状态。
M.LEGACY_USE_CASE = {
  Guitar = "Guitar & Bass", Bass = "Guitar & Bass", Drums = "Drums",
  Vocals = "Vocals", Mastering = "Mastering", Mixing = "Mixing",
}

local LEGACY_KIND = {
  Guitar = "Amp/Cab", Bass = "Amp/Cab",
  Drums = "Other", Vocals = "Other", Mastering = "Other", Mixing = "Other",
}

local function catkey(s)
  return (tostring(s or ""):lower():gsub("&", " and "):gsub("[^%w]+", " ")
    :gsub("^%s+", ""):gsub("%s+$", ""))
end

-- REAPER 原始 category -> 功能类型 / 使用场景（本地 fxtags，不是厂商网页分类）
local CATEGORY_MAP = {
  ["eq"] = "EQ", ["dynamics eq"] = "EQ", ["eq dynamics"] = "EQ",
  ["compressor"] = "Compressor", ["compression"] = "Compressor",
  ["dynamics"] = "Dynamics",
  ["dynamics multiband"] = "Dynamics", ["multiband"] = "Dynamics",
  ["gate"] = "Dynamics", ["expander"] = "Dynamics",
  ["distortion"] = "Distortion", ["overdrive"] = "Distortion",
  ["reverb"] = "Reverb", ["room"] = "Reverb",
  ["delay"] = "Delay", ["echo"] = "Delay",
  ["modulation"] = "Modulation",
  ["filter"] = "Filter", ["filter eq"] = "Filter",
  ["channel strip"] = "Channel Strip", ["console"] = "Channel Strip",
  ["amp"] = "Amp/Cab", ["cab"] = "Amp/Cab", ["guitar amp"] = "Amp/Cab",
  ["bass amp"] = "Amp/Cab", ["amp cab"] = "Amp/Cab",
  ["analyzer"] = "Analyzer", ["analysis"] = "Analyzer", ["meter"] = "Analyzer",
  ["tuner"] = "Analyzer",
  ["tuning"] = "Pitch", ["pitch shift"] = "Pitch", ["pitch correction"] = "Pitch",
  ["harmonics"] = "Saturator",
  ["surround"] = "Spatial", ["spatial"] = "Spatial", ["spatial panner"] = "Spatial",
  ["stereo"] = "Spatial", ["external"] = "Spatial",
  ["synth"] = "Instrument", ["instrument synth"] = "Instrument",
  ["sampler"] = "Instrument", ["generator"] = "Instrument",
  ["instrument"] = "Instrument",
  ["restoration"] = "Restoration",
  ["tools"] = "Utility", ["tool"] = "Utility",
  ["other"] = "Other", ["effects"] = "Other", ["waves"] = "Other",
  ["studioverge"] = "Other",
}

local CATEGORY_USE_CASE = {
  ["guitar"] = "Guitar & Bass", ["bass"] = "Guitar & Bass",
  ["guitar and bass"] = "Guitar & Bass", ["amp"] = "Guitar & Bass",
  ["drums"] = "Drums", ["drum"] = "Drums", ["percussion"] = "Drums",
  ["vocals"] = "Vocals", ["vocal"] = "Vocals", ["voice"] = "Vocals",
  ["mastering"] = "Mastering", ["master"] = "Mastering",
  ["mixing"] = "Mixing", ["mix"] = "Mixing",
  ["virtual instruments"] = "Virtual Instruments", ["virtual instrument"] = "Virtual Instruments",
  ["keys"] = "Keys / Synth", ["keys synth"] = "Keys / Synth", ["synth"] = "Keys / Synth",
  ["piano"] = "Piano", ["strings"] = "Strings", ["brass"] = "Brass",
  ["sound design"] = "Sound Design",
}

-- 厂商官网/官方 taxonomy。键统一用 catkey 规范化（& -> and，去标点）。
local VENDOR_CATEGORY_MAP = {
  -- Plugin Alliance / Waves / Universal Audio 的官方分类
  ["consoles and channel strips"] = { kinds = { "Channel Strip" }, kind = "Channel Strip" },
  ["channel strip plugins"] = { kinds = { "Channel Strip" }, kind = "Channel Strip" },
  ["compressor and limiter"] = { kinds = { "Compressor", "Dynamics" }, kind = "Compressor" },
  ["compressors gates deessers"] = { kinds = { "Compressor", "Dynamics" } },
  ["limiters"] = { kinds = { "Compressor", "Dynamics" }, kind = "Dynamics" },
  ["character and saturation"] = { kinds = { "Saturator", "Distortion" }, kind = "Saturator" },
  ["harmonic enhancers"] = { kinds = { "Saturator", "Distortion" }, kind = "Saturator" },
  ["saturation and distortion"] = { kinds = { "Saturator", "Distortion" } },
  ["eq"] = { kinds = { "EQ" }, kind = "EQ" },
  ["equalizers"] = { kinds = { "EQ" }, kind = "EQ" },
  ["dynamic eq and resonance suppression"] = { kinds = { "EQ" }, kind = "EQ" },
  ["reverb and delay"] = { kinds = { "Reverb", "Delay" } },
  ["reverbs"] = { kinds = { "Reverb" }, kind = "Reverb" },
  ["delays"] = { kinds = { "Delay" }, kind = "Delay" },
  ["modulation plugins"] = { kinds = { "Modulation" }, kind = "Modulation" },
  ["pitch and time"] = { kinds = { "Pitch" }, kind = "Pitch" },
  ["stereo imaging"] = { kinds = { "Spatial" }, kind = "Spatial" },
  ["surround plugins"] = { kinds = { "Spatial" }, kind = "Spatial" },
  ["meters"] = { kinds = { "Analyzer" }, kind = "Analyzer" },
  ["utility and metering"] = { kinds = { "Utility", "Analyzer" } },
  ["effects"] = {},
  ["analog modeled plugins"] = { tags = { "Analog Modeled" } },
  ["vocal"] = { use_cases = { "Vocals" } },
  ["vocals"] = { use_cases = { "Vocals" } },
  ["mastering"] = { use_cases = { "Mastering" } },
  ["mixing"] = { use_cases = { "Mixing" } },
  ["guitar and bass"] = { use_cases = { "Guitar & Bass" } },
  ["virtual instruments"] = { kinds = { "Instrument" }, use_cases = { "Virtual Instruments" } },
  ["bass"] = { use_cases = { "Guitar & Bass" } },
  ["brass"] = { use_cases = { "Brass" } },
  ["drums"] = { use_cases = { "Drums" } },
  ["guitar acoustic"] = { use_cases = { "Guitar & Bass" } },
  ["guitar electric"] = { use_cases = { "Guitar & Bass" } },
  ["keys synth"] = { use_cases = { "Keys / Synth" } },
  ["piano"] = { use_cases = { "Piano" } },
  ["sound design"] = { use_cases = { "Sound Design" } },
  ["strings"] = { use_cases = { "Strings" } },
}

-- 用于从页面标题/面包屑/结构化字段中识别厂商分类，不会在整页导航里乱扫。
local CATEGORY_PHRASES = {
  "Consoles & Channel Strips", "Channel Strip Plugins", "Compressor & Limiter",
  "Compressors, Gates, DeEssers", "Character & Saturation", "Harmonic Enhancers",
  "Saturation & Distortion", "Dynamic EQ & Resonance Suppression", "Equalizers",
  "Reverb & Delay", "Reverbs", "Delays", "Modulation Plugins", "Pitch & Time",
  "Stereo Imaging", "Surround Plugins", "Meters", "Utility & Metering",
  "Analog Modeled Plugins", "Vocal", "Vocals", "Mastering", "Mixing",
  "Guitar & Bass", "Virtual Instruments", "Guitar (Acoustic)", "Guitar (Electric)",
  "Keys / Synth", "Piano", "Strings", "Brass", "Drums", "Sound Design", "Bass",
}

-- 没有官方分类时的名称/文本规则。每个规则独立计分，不再简单"第一条命中即返回"。
-- 功能类型与使用场景是两套独立规则。
local FUNCTION_RULES = {
  -- Channel Strip 必须是明确的通道条/控台产品名，不能因为产品描述里出现
  -- "strip" 就压过标题中的 Compressor / EQ 等具体功能。
  { kind = "Channel Strip", weight = 5,
    words = { "console", "consoles", "consolestrip" },
    subs = { "channelstrip", "channel strip", "bx_console", "bx console",
      "console emulation" } },
  { kind = "Amp/Cab", weight = 4,
    words = { "amp", "amps", "amplifier", "amplifiers", "cab", "cabs", "cabinet", "cabinets", "combo" },
    subs = { "ampeg", "svt", "bassman", "darkglass", "sansamp", "gallien", "guitar rig",
      "amplitube", "bias amp", "neural dsp", "archetype", "mesa boogie", "marshall", "jcm",
      "fender", "diezel", "engl" } },
  { kind = "EQ", weight = 4,
    words = { "eq", "equalizer", "equaliser", "equalization", "parametric", "graphic" },
    subs = { "pro q", "pro-q", "nband eq", "n band eq", "graphic eq", "parametric eq" } },
  { kind = "Compressor", weight = 4,
    words = { "compressor", "compress", "comp", "glue", "1176", "la2a", "opto", "opticom",
      "fairchild", "dbx", "cl1b", "vca", "buscomp" },
    subs = { "bus comp", "dyncomp", "la-2a", "la 2a" } },
  { kind = "Dynamics", weight = 3,
    words = { "limiter", "limit", "gate", "expander", "multiband", "transient", "deesser",
      "desser", "duck", "ducker", "maximizer" },
    subs = { "de-esser", "multiband", "limiter", "transient" } },
  { kind = "Saturator", weight = 3,
    words = { "saturator", "saturation", "tape", "cassette", "reel", "warmth",
      "harmonic", "harmonics", "softclip" },
    subs = { "tape sat", "tube sat", "valve sat", "soft clip", "tape recorder",
      "reel to reel", "reel-to-reel" } },
  { kind = "Distortion", weight = 3,
    words = { "distortion", "distort", "fuzz", "overdrive", "crunch", "clipper",
      "clip", "drive", "pedal" },
    subs = { "distortion pedal", "fuzz pedal", "overdrive pedal" } },
  { kind = "Reverb", weight = 4,
    words = { "reverb", "verb", "convolution", "hall", "plate", "chamber", "chambers", "spring", "room" },
    subs = { "reverb" } },
  { kind = "Delay", weight = 4,
    words = { "delay", "echo" },
    subs = { "tape echo", "ping pong" } },
  { kind = "Modulation", weight = 4,
    words = { "chorus", "flanger", "phaser", "phasor", "tremolo", "vibrato",
      "modulation", "rotary", "dimension" },
    subs = { "uni vibe", "uni-vibe", "chorus", "flanger", "phaser" } },
  { kind = "Filter", weight = 3,
    words = { "filter", "lowpass", "highpass", "bandpass", "shelf", "shelving", "notch" },
    subs = { "low pass", "high pass", "band pass", "lowpass", "highpass" } },
  { kind = "Pitch", weight = 3,
    words = { "pitch", "autotune", "autotuna", "vocoder", "harmony", "harmonies", "harmonizer" },
    subs = { "auto tune", "pitch shift", "pitch correction" } },
  { kind = "Spatial", weight = 3,
    words = { "surround", "spatial", "panner", "panning", "width",
      "widener", "imager", "binaural", "ambisonic" },
    subs = { "mid side", "m/s", "stereo imaging", "stereo imager" } },
  { kind = "Analyzer", weight = 3,
    words = { "analyzer", "analyser", "spectrum", "meter", "metering", "loudness", "tuner" },
    subs = { "analyzer", "analyser", "meter" } },
  { kind = "Instrument", weight = 3,
    words = { "synth", "synthesizer", "sampler", "rompler", "instrument", "instruments",
      "keyboard", "beatmaker" },
    subs = { "drum machine", "virtual instrument", "sample library" } },
  { kind = "Restoration", weight = 4,
    words = { "restoration", "denoise", "declick", "declip", "dehum", "repair", "restore" },
    subs = { "de noise", "de click", "de crackle", "de hum", "de-noise" } },
  { kind = "Utility", weight = 2,
    words = { "utility", "tool", "tools", "gain", "trim", "volume", "router", "mixer", "compare" },
    subs = { "ab compare", "a b compare" } },
}

local USE_CASE_RULES = {
  { case = "Guitar & Bass", weight = 4,
    words = { "guitar", "guitars", "bass", "amp", "amps", "amplifier", "cab", "cabs",
      "cabinet", "guitar rig" },
    subs = { "ampeg", "svt", "bassman", "darkglass", "sansamp", "gallien", "amplitube",
      "guitar rig", "bias amp", "neural dsp", "archetype", "mesa boogie", "marshall",
      "fender", "jcm", "b15n", "v4b" } },
  { case = "Vocals", weight = 3,
    words = { "vocal", "vocals", "vox", "voice", "singer", "deesser" },
    subs = { "vocal rider", "de esser", "de-esser", "pitch correction", "autotune" } },
  { case = "Drums", weight = 3,
    words = { "drum", "drums", "kick", "snare", "tom", "percussion", "beat", "cymbal" },
    subs = { "drum machine", "beatmaker" } },
  { case = "Keys / Synth", weight = 3,
    words = { "key", "keys", "keyboard", "synth", "synthesizer", "organ", "rhodes", "wurlitzer" },
    subs = { "keys synth", "keys / synth" } },
  { case = "Piano", weight = 4,
    words = { "piano", "pianos", "upright" },
    subs = { "grand piano", "upright piano" } },
  { case = "Strings", weight = 4,
    words = { "string", "strings", "violin", "viola", "cello", "orchestra", "orchestral" },
    subs = { "string section" } },
  { case = "Brass", weight = 4,
    words = { "brass", "trumpet", "sax", "saxophone", "horn", "horns", "trombone", "tuba" },
    subs = { "brass section" } },
  { case = "Mastering", weight = 3,
    words = { "mastering", "master", "loudness", "maximizer", "ozone" },
    subs = { "mastering", "maximizer" } },
  { case = "Mixing", weight = 3,
    words = { "mixing", "mix", "mixer" },
    subs = { "mixing", "mix bus" } },
  { case = "Sound Design", weight = 3,
    words = { "texture", "granular", "creative" },
    subs = { "sound design", "sounddesign" } },
  { case = "Virtual Instruments", weight = 3,
    words = { "virtual", "rompler", "sampler", "synth", "synthesizer", "instrument", "instruments" },
    subs = { "virtual instrument", "sample library", "kontakt" } },
}

local FUNCTION_PRIORITY = {
  "Channel Strip", "Amp/Cab", "EQ", "Compressor", "Dynamics", "Saturator", "Distortion",
  "Reverb", "Delay", "Modulation", "Filter", "Pitch", "Spatial", "Analyzer",
  "Instrument", "Restoration", "Utility",
}
local USE_CASE_PRIORITY = {
  "Guitar & Bass", "Vocals", "Drums", "Keys / Synth", "Piano", "Strings", "Brass",
  "Mastering", "Mixing", "Sound Design", "Virtual Instruments",
}

local NOT_VENDOR = {
  stereo = true, mono = true, free = true, demo = true, vst = true, vst3 = true,
  au = true, clap = true, js = true, instrument = true, instruments = true,
}

local KNOWN_VENDORS = {
  "Universal Audio", "Plugin Alliance", "Soundtoys", "Valhalla DSP", "MeldaProduction",
  "Native Instruments", "Spectrasonics", "FabFilter", "iZotope", "Waves", "Arturia",
  "Xfer Records", "Softube", "Brainworx", "Slate Digital", "Acustica Audio", "u-he",
  "ToneBoosters", "oeksound", "Kilohearts", "Voxengo", "Cockos", "Kiive Audio",
  "Lindell Audio", "Chandler Limited", "Black Box Analog Design", "Fuse Audio Labs",
  "Wavesfactory", "TBProAudio", "Maizesoft", "Serato Audio Research",
}

local function trim(s)
  return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function norm(s)
  if not s then return "" end
  return (tostring(s):lower():gsub("[^%w]", ""))
end

local function strip_vendor(s)
  return (tostring(s or ""):gsub("%s*%([^%)]+%)%s*$", ""))
end

local function canon_vendor(s)
  local v = trim(s)
  v = v:gsub("%s*%([^%)]*%)%s*$", "")
  return trim(v)
end

local function words(s)
  s = tostring(s or ""):gsub("(%u)(%u%l)", "%1 %2")
  s = s:gsub("(%l)(%u)", "%1 %2") -- AUGraphicEQ / AUDelay -> AU Graphic EQ / AU Delay
  s = s:gsub("(%a)(%d)", "%1 %2")
  return " " .. s:lower():gsub("[^%w]+", " ") .. " "
end

local function has_word(w, x)
  return w:find(" " .. x .. " ", 1, true) ~= nil
end

local function has_sub(s, x)
  return s:find(x, 1, true) ~= nil
end

local function contains(list, value)
  for _, x in ipairs(list or {}) do
    if x == value then return true end
  end
  return false
end

local function append_unique(list, seen, value)
  if value and value ~= "" and not seen[value] then
    seen[value] = true
    list[#list + 1] = value
  end
end

local function score_rules(rules, field, s, w)
  local low = s:lower()
  local out = {}
  for _, rule in ipairs(rules) do
    local hits = 0
    for _, x in ipairs(rule.words or {}) do
      if has_word(w, x) then hits = hits + 1 end
    end
    for _, x in ipairs(rule.subs or {}) do
      if has_sub(low, x) then hits = hits + 1 end
    end
    if hits > 0 then
      out[#out + 1] = { value = rule[field], score = hits * (rule.weight or 1) }
    end
  end
  return out
end

local function ordered_scores(scores, priority)
  local by_value = {}
  for _, item in ipairs(scores) do
    local cur = by_value[item.value]
    if not cur or item.score > cur then by_value[item.value] = item.score end
  end
  local out = {}
  for value, score in pairs(by_value) do out[#out + 1] = { value = value, score = score } end
  local order = {}
  for i, v in ipairs(priority or {}) do order[v] = i end
  table.sort(out, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    local ia, ib = order[a.value] or 999, order[b.value] or 999
    if ia ~= ib then return ia < ib end
    return a.value < b.value
  end)
  return out
end

-- 对一段文本（插件名、产品页描述、官方产品文本）做独立规则评分。
function M.classify_text_full(text, opts)
  return Rules.classify_text_full(text, opts)
end

local function map_fxtags_categories(categories)
  local kinds, seen, use_cases, seen_case = {}, {}, {}, {}
  for _, c in ipairs(categories or {}) do
    local key = catkey(c)
    local k = CATEGORY_MAP[key]
    if k and valid_kind(k) then append_unique(kinds, seen, k) end
    local u = CATEGORY_USE_CASE[key]
    if valid_use_case(u) then append_unique(use_cases, seen_case, u) end
    -- 有些 fxtags 会直接把厂商 taxonomy 的复合分类写进来
    local vendor = VENDOR_CATEGORY_MAP[key]
    if vendor then
      if vendor.kind and valid_kind(vendor.kind) then append_unique(kinds, seen, vendor.kind) end
      for _, kk in ipairs(vendor.kinds or {}) do
        if valid_kind(kk) then append_unique(kinds, seen, kk) end
      end
      for _, uu in ipairs(vendor.use_cases or {}) do
        if valid_use_case(uu) then append_unique(use_cases, seen_case, uu) end
      end
    end
  end
  return kinds, use_cases
end

local function map_vendor_categories(categories)
  local kinds, seen, use_cases, seen_case, tags = {}, {}, {}, {}, {}
  local pinned = nil
  for _, c in ipairs(categories or {}) do
    local key = catkey(c)
    local m = VENDOR_CATEGORY_MAP[key]
    if m then
      if m.kind and valid_kind(m.kind) then
        append_unique(kinds, seen, m.kind)
        pinned = pinned or m.kind
      end
      for _, kk in ipairs(m.kinds or {}) do
        if valid_kind(kk) then append_unique(kinds, seen, kk) end
      end
      for _, uu in ipairs(m.use_cases or {}) do
        if valid_use_case(uu) then append_unique(use_cases, seen_case, uu) end
      end
      for _, t in ipairs(m.tags or {}) do append_unique(tags, {}, t) end
    end
  end
  return kinds, use_cases, tags, pinned
end

local function choose_primary(kinds, preferred, priority)
  if preferred and contains(kinds, preferred) then return preferred end
  local order = {}
  for i, k in ipairs(priority or {}) do order[k] = i end
  local best, best_rank = nil, 999
  for _, k in ipairs(kinds or {}) do
    local r = order[k] or 999
    if r < best_rank then best, best_rank = k, r end
  end
  return best or "Other"
end

-- 兼容旧调用：只返回一个功能类型
function M.classify_text(text)
  local r = M.classify_text_full(text)
  return valid_kind(r.kind) and r.kind or "Other"
end

-- 供联网解析使用：合并官方结构化分类、页面标题/描述/文本。
-- meta = { title=, description=, body=, text=, categories={...}, tags={...} }
local function clean_meta_text(s)
  s = tostring(s or "")
  s = s:gsub("<[^>]->", " ")
  s = s:gsub("&amp;", " and ")
  s = s:gsub("&nbsp;", " ")
  s = s:gsub("&quot;", '"')
  s = s:gsub("&#39;", "'")
  s = s:gsub("&apos;", "'")
  s = s:gsub("&lt;", " ")
  s = s:gsub("&gt;", " ")
  s = s:gsub("&#x27;", "'")
  return s:gsub("%s+", " ")
end

function M.classify_meta(meta)
  meta = meta or {}
  local categories = {}
  local seen_cat = {}
  for _, c in ipairs(meta.categories or {}) do append_unique(categories, seen_cat, tostring(c)) end
  for _, t in ipairs(meta.tags or {}) do append_unique(categories, seen_cat, tostring(t)) end
  local cat_kinds, cat_use_cases, tags, pinned = map_vendor_categories(categories)
  local text = clean_meta_text(table.concat({
    tostring(meta.title or ""), tostring(meta.description or ""),
    tostring(meta.text or ""), tostring(meta.body or ""),
  }, " "))
  local tr = Rules.classify_text_full(text, { low_trust = true })
  local title_text = clean_meta_text(meta.title or "")
  local title_tr = Rules.classify_name(title_text, meta.vendor or "", "")
  local use_case_text = meta.use_case_text or text
  local use_tr = (use_case_text == text) and tr
    or Rules.classify_text_full(clean_meta_text(use_case_text), { low_trust = true })

  local kind, kinds, source, confidence
  local seen = {}
  if #cat_kinds > 0 then
    kinds, seen = {}, {}
    for _, k in ipairs(cat_kinds) do append_unique(kinds, seen, k) end
    for _, k in ipairs(tr.kinds or {}) do
      if k ~= "Other" and #kinds < 3 then append_unique(kinds, seen, k) end
    end
    -- 官方分类给出的是"大类"时，让名称/描述在已命中的类型里细化主类型；
    -- 例如 Character & Saturation 下名为 Distortion 的插件应主显示 Distortion。
    -- 官方分类与标题冲突时，若标题明确指出了官方分类中的具体功能，
    -- 用更具体的那一个（如分类里同时有 Dynamics/Compressor）。
    local title_specific = title_tr.kind and title_tr.kind ~= "Other"
      and (tonumber(title_tr.confidence) or 0) >= 0.85
    if title_tr.kind and title_tr.kind ~= "Other" and contains(cat_kinds, title_tr.kind) then
      kind = title_tr.kind
    elseif title_specific and not contains(cat_kinds, title_tr.kind) then
      -- 官方分类有时是营销大类（如把 MC77 放在 Consoles & Channel Strips），
      -- 但产品标题里的强规则（具体型号/产品族）更具体，优先采用标题。
      kind = title_tr.kind
    elseif tr.kind and contains(cat_kinds, tr.kind) then
      kind = tr.kind
    elseif pinned and contains(cat_kinds, pinned) then
      kind = pinned
    else
      kind = choose_primary(cat_kinds, nil, FUNCTION_PRIORITY)
    end
    source, confidence = "vendor", 0.95
  elseif title_tr.kind and title_tr.kind ~= "Other" then
    -- 标题是最直接的产品身份/功能证据；正文里泛泛的 "channel strip"
    -- 或导航文字不能覆盖标题中的 "Compressor" 等具体功能。
    kind, kinds = title_tr.kind, title_tr.kinds
    for _, k in ipairs(tr.kinds or {}) do
      if k ~= "Other" and #kinds < 3 then append_unique(kinds, seen, k) end
    end
    source, confidence = "title", math.max(title_tr.confidence or 0.75, 0.75)
  elseif tr.kind and tr.kind ~= "Other" then
    kind = tr.kind
    kinds = tr.kinds
    source, confidence = "online_text", 0.55
  else
    kind, kinds = "Other", { "Other" }
    source, confidence = "fallback", 0.2
  end

  local use_cases, seen_case = {}, {}
  if #cat_use_cases > 0 then
    for _, u in ipairs(cat_use_cases) do append_unique(use_cases, seen_case, u) end
    confidence = math.max(confidence or 0, 0.9)
  end
  for _, u in ipairs(use_tr.use_cases or {}) do
    if #use_cases < 3 then append_unique(use_cases, seen_case, u) end
  end

  return {
    kind = kind,
    kinds = kinds,
    use_cases = use_cases,
    confidence = confidence or 0.2,
    source = source or "fallback",
    categories = categories,
    tags = tags,
    matched = tr.matched,
  }
end

local function classify_local(raw_cats, base, ident, vendor)
  local kinds, use_cases = map_fxtags_categories(raw_cats)
  local tr = Rules.classify_text_full((base or "") .. " " .. (ident or ""), { low_trust = true })
  local name_tr = Rules.classify_name(base or "", vendor or "", ident or "")
  local kind, source, confidence
  local seen, all_kinds = {}, {}
  -- 本地确定性名称规则优先：Waves 产品族、具体型号/品牌（如 MC77、Ampeg）
  -- 不能在线上的正文噪音或粗糙 fxtags 下面被误改。
  if name_tr.kind and name_tr.kind ~= "Other" then
    kind, all_kinds = name_tr.kind, name_tr.kinds or { name_tr.kind }
    source, confidence = name_tr.source or "rule", name_tr.confidence or 0.75
    for _, k in ipairs(kinds) do
      if k ~= "Other" and #all_kinds < 3 then append_unique(all_kinds, seen, k) end
    end
  elseif #kinds > 0 then
    -- 名称没有确定规则时，才使用 REAPER metadata 的类别。
    for _, k in ipairs(kinds) do append_unique(all_kinds, seen, k) end
    kind = choose_primary(kinds, nil, FUNCTION_PRIORITY)
    for _, k in ipairs(tr.kinds or {}) do
      if k ~= "Other" and #all_kinds < 3 then append_unique(all_kinds, seen, k) end
    end
    source, confidence = "metadata", 0.8
  elseif tr.kind and tr.kind ~= "Other" then
    kind, all_kinds = tr.kind, tr.kinds
    source, confidence = tr.source, tr.confidence
  else
    kind, all_kinds = "Other", { "Other" }
    source, confidence = "fallback", 0.2
  end

  local all_cases, seen_case = {}, {}
  -- 名称驱动的使用场景优先，避免旧的 fxtags/正文把明确的乐器词挤掉。
  for _, u in ipairs(name_tr.use_cases or {}) do
    if #all_cases < 3 then append_unique(all_cases, seen_case, u) end
  end
  if #use_cases > 0 then
    for _, u in ipairs(use_cases) do
      if #all_cases < 3 then append_unique(all_cases, seen_case, u) end
    end
    confidence = math.max(confidence or 0, 0.8)
  end
  for _, u in ipairs(tr.use_cases or {}) do
    if #all_cases < 3 then append_unique(all_cases, seen_case, u) end
  end
  if #all_cases == 0 and kind == "Amp/Cab" then all_cases[1] = "Guitar & Bass"
  elseif #all_cases == 0 and kind == "Instrument" then all_cases[1] = "Virtual Instruments" end

  return {
    kind = kind,
    kinds = all_kinds,
    use_cases = all_cases,
    use_case_matches = #(name_tr.use_case_matches or {}) > 0
      and name_tr.use_case_matches or (tr.use_case_matches or {}),
    source = source,
    use_case_source = #(name_tr.use_cases or {}) > 0 and "rule"
      or (#use_cases > 0 and "metadata"
        or ((name_tr.kind ~= "Other" or tr.kind ~= "Other") and "rule" or "fallback")),
    confidence = confidence or 0.2,
    categories = raw_cats or {},
  }
end

local function fxtags_keys(key)
  local out, seen = {}, {}
  local function add(s)
    local n = norm(s)
    if n ~= "" and not seen[n] then
      seen[n] = true
      out[#out + 1] = n
    end
  end
  add(key)
  add(key:gsub("%.[^%.]+$", ""))
  local after = key:match(":%s*(.+)$")
  if after then
    add(after)
    add(strip_vendor(after))
  end
  return out
end

-- 读取 REAPER 自带的插件标签库：category = 功能分类，developer = 厂商
local function read_fxtags()
  local path = reaper.GetResourcePath() .. "/reaper-fxtags.ini"
  local f = io.open(path, "r")
  if not f then return {}, {} end

  local cats, devs = {}, {}
  local section = ""
  for line in f:lines() do
    local sec = line:match("^%s*%[(.-)%]%s*$")
    if sec then
      section = sec
    else
      local k, v = line:match("^([^=]+)=(.*)$")
      if k and v then
        k, v = trim(k), trim(v)
        if k ~= "" and v ~= "" then
          local keys = fxtags_keys(k)
          if section == "category" then
            local list = {}
            for raw in v:gmatch("[^|]+") do
              local c = trim(raw)
              if c ~= "" and not contains(list, c) then list[#list + 1] = c end
            end
            for _, key in ipairs(keys) do
              cats[key] = cats[key] or {}
              for _, c in ipairs(list) do
                if not contains(cats[key], c) then cats[key][#cats[key] + 1] = c end
              end
            end
          elseif section == "developer" then
            for _, key in ipairs(keys) do
              if devs[key] == nil or devs[key] == "" then devs[key] = v end
            end
          end
        end
      end
    end
  end
  f:close()
  return cats, devs
end

local function detect_type(name)
  for _, entry in ipairs(TYPE_PREFIXES) do
    if name:sub(1, #entry[1]) == entry[1] then return entry[2] end
  end
  return "Other"
end

local function detect_vendor(name)
  local vendor = trim(name:match("%(([^%)]+)%)$") or "")
  local lv = vendor:lower()
  if vendor == "" or NOT_VENDOR[lv] or #vendor > 48
     or lv:match("^%d.*ch$") or lv:find("channel") then return "" end
  return canon_vendor(vendor)
end

local function base_name(name)
  local n = name
  for _, entry in ipairs(TYPE_PREFIXES) do
    if n:sub(1, #entry[1]) == entry[1] then
      n = n:sub(#entry[1] + 1)
      break
    end
  end
  n = n:gsub("%s*%([^%)]+%)$", "")
  return n
end

local function lookup(keys, map)
  for _, key in ipairs(keys) do
    if map[key] then return map[key] end
  end
  return nil
end

local function plugin_keys(p)
  local out, seen = {}, {}
  local function add(s)
    local n = norm(s)
    if n ~= "" and not seen[n] then
      seen[n] = true
      out[#out + 1] = n
    end
  end
  local after = p.ident:match(":%s*(.+)$") or p.ident
  add(after)
  add(strip_vendor(after))
  add(p.base)
  add(strip_vendor(p.name))
  add(p.ident)
  add(p.name)
  return out
end

local function custom_override(map, p)
  return Overrides.custom(map, p)
end

local function clear_override_matches(map, p)
  Overrides.clear_matches(map, p)
end

-- 旧接口保留，内部调用新的双维分类
local function pick_kinds(categories, base, ident)
  local r = classify_local(categories, base, ident, "")
  return r.kind, r.kinds
end

local function vendor_for(p, keys, devs)
  -- REAPER 自带的 JSFX 没有厂商元数据，统一归到 JS，避免插件名里的
  -- Waveshaper / Waves 等产品词或 fxtags 里同名插件的开发者条目误识别。
  if p.type == "JS" then return "JS" end

  local from_tags = lookup(keys, devs)
  if from_tags and from_tags ~= "" then return canon_vendor(from_tags) end

  local v = detect_vendor(p.name)
  if v ~= "" then return v end

  local prefix = p.ident:match("^%s*([^:]+):")
  if prefix then
    prefix = trim(prefix)
    local is_format = false
    for _, entry in ipairs(TYPE_PREFIXES) do
      if prefix:gsub(":$", "") == entry[1]:gsub(":$", "") then is_format = true break end
    end
    local lp = prefix:lower()
    if not is_format and prefix ~= "" and not NOT_VENDOR[lp]
       and not lp:match("^%d.*ch$") and not lp:find("channel") then
      return canon_vendor(prefix)
    end
  end

  local s = ((p.name or "") .. " " .. (p.ident or "")):lower()
  for _, known in ipairs(KNOWN_VENDORS) do
    local needle = known:lower()
    local from = 1
    while true do
      local i, j = s:find(needle, from, true)
      if not i then break end
      local before = i > 1 and s:sub(i - 1, i - 1) or ""
      local after = j < #s and s:sub(j + 1, j + 1) or ""
      local function word_char(c)
        return c ~= "" and c:match("[%w]") ~= nil
      end
      if not word_char(before) and not word_char(after) then return known end
      from = j + 1
    end
  end
  return ""
end

local VENDOR_DOMAINS = {
  pluginalliance = "www.plugin-alliance.com",
  brainworx = "www.plugin-alliance.com",
  universal = "www.uaudio.com",
  universalaudio = "www.uaudio.com",
  waves = "www.waves.com",
  fabfilter = "www.fabfilter.com",
  soundtoys = "www.soundtoys.com",
  izotope = "www.izotope.com",
  valhalla = "valhalladsp.com",
  valhalladsp = "valhalladsp.com",
  nativeinstruments = "www.native-instruments.com",
  arturia = "www.arturia.com",
  softube = "www.softube.com",
  slatedigital = "www.slatedigital.com",
  acusticaaudio = "www.acustica-audio.com",
  uhe = "www.u-he.com",
  toneboosters = "www.toneboosters.com",
  kilohearts = "www.kilohearts.com",
  voxengo = "www.voxengo.com",
  xferrecords = "xferrecords.com",
  cockos = "www.cockos.com",
  meldaproduction = "www.meldaproduction.com",
  tbproaudio = "www.tbproaudio.de",
  wavesfactory = "www.wavesfactory.com",
  oeksound = "oeksound.com",
  maizesoft = "www.maizesoft.com",
  everworks = "www.everworks.com",
  lisa = "www.l-acoustics.com",
  lacoustics = "www.l-acoustics.com",
  serato = "serato.com",
  seratoaudioresearch = "serato.com",
  kiiveaudio = "www.kiiveaudio.com",
  lindellaudio = "www.lindellaudio.com",
  chandlerlimited = "www.chandlerlimited.com",
  fuseaudiolabs = "www.fuseaudiolabs.com",
  blackboxanalogdesign = "www.blackboxanalogdesign.com",
  spectrasonics = "www.spectrasonics.net",
}

function M.vendor_domain(vendor)
  if not vendor or vendor == "" then return nil end
  return VENDOR_DOMAINS[norm(vendor)]
end

function M.search_name(p)
  local s = trim(p.base or strip_vendor(p.name))
  local v = p.vendor or ""
  if v ~= "" then
    local lv, ls = v:lower(), s:lower()
    if ls:sub(1, #lv) == lv then
      s = s:sub(#lv + 1):gsub("^[%s%-_:–—]+", "")
    end
  end
  s = s:gsub("%s*%(.-%)%s*$", "")
  s = s:gsub("%s+[Mm]ono/Stereo%s*$", "")
  s = s:gsub("%s+[Ss]tereo/Mono%s*$", "")
  s = s:gsub("%s+[Mm]ono%s*$", "")
  s = s:gsub("%s+[Ss]tereo%s*$", "")
  return trim(s)
end

function M.online_key(p)
  local v = norm(p.vendor)
  local n = norm(M.search_name(p))
  if n == "" then n = norm(p.base or p.name) end
  return v .. "|" .. n
end

function M.load_online_kinds()
  return OnlineCache.load_online_kinds(valid_kind)
end

function M.store_online_result(key, kind, source, meta)
  return OnlineCache.store_online_result(key, kind, source, meta, valid_kind, contains)
end

function M.apply_effective_kind(p)
  local auto_kind = valid_kind(p.auto_kind) and p.auto_kind or "Other"
  local auto_conf = tonumber(p.auto_confidence) or 0
  local auto_use_cases = p.auto_use_cases or {}
  local online_kind = (p.online_checked and valid_kind(p.online_kind)) and p.online_kind or nil
  local online_conf = tonumber(p.online_confidence) or 0
  local online_use_cases = p.online_use_cases or {}
  -- 官方结构化分类证据（vendor，>=0.9）优先于本地规则；
  -- 否则本地强规则（型号/品牌、>=0.85）优先于普通在线标题/正文。
  local official_online = online_kind and online_kind ~= "Other" and online_conf >= 0.9
  local local_strong = auto_kind ~= "Other"
    and (p.auto_source == "metadata" or p.auto_source == "rule" or p.auto_source == "vendor")
    and auto_conf >= 0.85
  local prefer_online = online_kind and online_kind ~= "Other"
    and (auto_kind == "Other"
      or official_online
      or ((not local_strong) and online_conf >= 0.75))
  if valid_kind(p.kind_custom) then
    p.kind = p.kind_custom
    p.kinds = { p.kind_custom }
    p.kind_source = "custom"
  elseif prefer_online then
    p.kind = online_kind
    p.kinds = p.online_kinds or { online_kind }
    p.kind_source = "online"
  else
    p.kind = auto_kind
    p.kinds = p.auto_kinds or { p.kind }
    p.kind_source = p.auto_source or "auto"
  end

  if valid_use_case(p.use_case_custom) then
    p.use_cases = { p.use_case_custom }
    p.use_case_source = "custom"
  elseif #online_use_cases > 0 and p.online_checked
         and (official_online
           or (#auto_use_cases == 0 and p.auto_use_case_source ~= "metadata")
           or ((not local_strong) and online_conf >= 0.75)) then
    p.use_cases = online_use_cases
    p.use_case_source = "online"
  else
    p.use_cases = auto_use_cases
    p.use_case_source = p.auto_use_case_source or "auto"
  end
end

function M.apply_online_result(p, kind, source, meta)
  if not valid_kind(kind) then return end
  meta = meta or {}
  p.online_kind = kind
  p.online_kinds = meta.kinds or { kind }
  p.online_use_cases = meta.use_cases or {}
  p.online_source = source or ""
  p.online_provider = meta.provider or source or ""
  p.online_url = meta.url or source or ""
  p.online_confidence = tonumber(meta.confidence) or 0.5
  p.online_categories = meta.categories or {}
  p.online_checked_at = meta.checked_at or os.date("%Y-%m-%d %H:%M:%S")
  p.online_checked = true
  M.apply_effective_kind(p)
end

function M.set_custom_kind(p, kind)
  local map = Config.load_map(Config.kind_overrides_file)
  if kind == nil or kind == "" then
    clear_override_matches(map, p)
    p.kind_custom = nil
  elseif valid_kind(kind) then
    -- 同一插件的其他格式共享这次手动分类；旧的独立格式覆盖一并清理。
    clear_override_matches(map, p)
    map[p.ident] = kind
    p.kind_custom = kind
  else
    return false
  end
  Config.save_map(Config.kind_overrides_file, map)
  M.apply_effective_kind(p)
  return true
end

function M.clear_custom_kind(p)
  return M.set_custom_kind(p, nil)
end

function M.set_custom_use_case(p, use_case)
  local map = Config.load_map(Config.use_case_overrides_file)
  if use_case == nil or use_case == "" or use_case == "All" then
    clear_override_matches(map, p)
    p.use_case_custom = nil
  elseif valid_use_case(use_case) then
    clear_override_matches(map, p)
    map[p.ident] = use_case
    p.use_case_custom = use_case
  else
    return false
  end
  Config.save_map(Config.use_case_overrides_file, map)
  M.apply_effective_kind(p)
  return true
end

function M.clear_custom_use_case(p)
  return M.set_custom_use_case(p, nil)
end

function M.set_custom_vendor(p, vendor)
  local map = Config.load_map(Config.vendor_overrides_file)
  local v = trim(vendor or "")
  if v == "" or v == "All" then
    clear_override_matches(map, p)
    p.vendor_custom = nil
    p.vendor = p.auto_vendor or ""
  else
    clear_override_matches(map, p)
    v = canon_vendor(v)
    map[p.ident] = v
    p.vendor_custom = v
    p.vendor = v
  end
  Config.save_map(Config.vendor_overrides_file, map)
  return true
end

function M.clear_custom_vendor(p)
  return M.set_custom_vendor(p, nil)
end

function M.scan()
  Config.ensure_dirs()
  CrashGuard.reload()
  local favorites = Config.load_set(Config.favorites_file)
  local aliases = Config.load_map(Config.aliases_file)
  local skip = Config.load_set(Config.skip_file)
  local overrides = Config.load_map(Config.overrides_file)
  local kind_customs = Config.load_map(Config.kind_overrides_file)
  local use_case_customs = Config.load_map(Config.use_case_overrides_file)
  local vendor_customs = Config.load_map(Config.vendor_overrides_file)
  local online_cache = M.load_online_kinds()
  local cats, devs = read_fxtags()

  local plugins = {}
  local function append(name, ident, format)
    if not name or not ident or ident == "" then return end
    local clean = base_name(name)
    local p = {
      name = name,
      ident = ident,
      base = clean,
      type = format or detect_type(name),
      vendor = "",
      kind = "Other", kinds = {}, use_cases = {},
      auto_vendor = "", vendor_custom = nil,
      auto_kind = "Other", auto_kinds = {}, auto_use_cases = {},
      auto_use_case_matches = {}, use_case_matches = {},
      auto_source = "fallback", auto_use_case_source = "fallback", auto_confidence = 0.2,
      kind_source = "auto", use_case_source = "auto",
      kind_custom = nil, use_case_custom = nil,
      online_checked = false, online_kind = nil, online_kinds = {},
      online_use_cases = {}, online_source = "", online_provider = "",
      online_url = "", online_confidence = 0, online_categories = {},
      online_checked_at = "",
      alias = aliases[ident] or "",
      favorite = favorites[ident] == true,
      skipped = skip[ident] == true,
      quarantined = false, quarantine_reason = "", quarantine_label = "",
      thumb_override = overrides[ident],
    }
    local keys = plugin_keys(p)
    p.auto_vendor = vendor_for(p, keys, devs)
    p.vendor = p.auto_vendor
    local custom_vendor = custom_override(vendor_customs, p)
    custom_vendor = trim(custom_vendor or "")
    if custom_vendor ~= "" then
      p.vendor_custom = custom_vendor
      p.vendor = custom_vendor
    end
    local raw_cats = lookup(keys, cats)
    local result = classify_local(raw_cats, clean, ident, p.auto_vendor)
    p.auto_kind, p.auto_kinds = result.kind, result.kinds
    p.auto_use_cases = result.use_cases
    p.auto_use_case_matches = result.use_case_matches or {}
    p.use_case_matches = p.auto_use_case_matches
    p.auto_source, p.auto_use_case_source = result.source, result.use_case_source
    p.auto_confidence, p.auto_categories = result.confidence, result.categories
    local custom_kind = custom_override(kind_customs, p)
    if valid_kind(custom_kind) then
      p.kind_custom = custom_kind
    elseif LEGACY_KIND[custom_kind] and valid_kind(LEGACY_KIND[custom_kind]) then
      p.kind_custom = LEGACY_KIND[custom_kind]
      p.use_case_custom = p.use_case_custom or M.LEGACY_USE_CASE[custom_kind]
    end
    local custom_use_case = custom_override(use_case_customs, p)
    if valid_use_case(custom_use_case) then p.use_case_custom = custom_use_case end
    local entry = online_cache[M.online_key(p)]
    if entry then
      p.online_checked = true
      p.online_kind = entry.kind
      p.online_kinds = entry.kinds
      p.online_use_cases = entry.use_cases
      p.online_source = entry.source
      p.online_provider = entry.provider
      p.online_url = entry.url
      p.online_confidence = entry.confidence
      p.online_checked_at = entry.checked_at
    end
    M.apply_effective_kind(p)
    CrashGuard.refresh(p)
    plugins[#plugins + 1] = p
  end

  if reaper.APIExists("EnumInstalledFX") then
    local i = 0
    while true do
      local ok, name, ident = reaper.EnumInstalledFX(i)
      if not ok then break end
      append(name, ident)
      i = i + 1
    end
  else
    local seen = {}
    local function parse_ini(prefix, typ)
      local idx = 0
      while true do
        local fn = reaper.EnumerateFiles(reaper.GetResourcePath(), idx)
        if not fn then break end
        idx = idx + 1
        if fn:sub(1, #prefix) == prefix and fn:sub(-4) == ".ini" then
          local f = io.open(reaper.GetResourcePath() .. "/" .. fn, "r")
          if f then
            for line in f:lines() do
              local key, val = line:match("^([^=]+)=(.*)$")
              local name = val and val:match("([^,]+)$") or key
              if name and not seen[name] then
                seen[name] = true
                append(name, name, typ)
              end
            end
            f:close()
          end
        end
      end
    end
    parse_ini("reaper-vstplugins", "VST")
    parse_ini("reaper-auplugins", "AU")
    parse_ini("reaper-clap", "CLAP")
  end

  Collections.attach(plugins)
  Tags.attach(plugins)

  table.sort(plugins, function(a, b)
    return (a.alias ~= "" and a.alias or a.name):lower() < (b.alias ~= "" and b.alias or b.name):lower()
  end)

  return plugins
end

function M.display_name(p)
  if p.alias and p.alias ~= "" then return p.alias end
  return p.name
end

function M.find_by_name(plugins, name)
  for _, p in ipairs(plugins) do
    if p.name == name then return p end
  end
  local clean = Config.clean_name(name)
  for _, p in ipairs(plugins) do
    if Config.clean_name(p.name) == clean then return p end
  end
  return nil
end

function M.kind_matches(p, kind)
  if not kind or kind == "All" then return true end
  if p.kind == kind then return true end
  for _, k in ipairs(p.kinds or {}) do
    if k == kind then return true end
  end
  return false
end

function M.use_case_matches(p, use_case)
  if not use_case or use_case == "All" then return true end
  for _, u in ipairs(p.use_cases or {}) do
    if u == use_case then return true end
  end
  return false
end

function M.vendors(plugins)
  local set, out = {}, {}
  for _, p in ipairs(plugins) do
    local v = p.vendor or ""
    if v ~= "" and not set[v] then
      set[v] = true
      out[#out + 1] = v
    end
  end
  table.sort(out, function(a, b) return a:lower() < b:lower() end)
  return out
end

function M.group_key(p, mode)
  if mode == "kind" then return p.kind or "Other" end
  if mode == "vendor" then return (p.vendor ~= "" and p.vendor or "未知厂商") end
  return nil
end

-- 从结构化字段/标题/面包屑中识别已知厂商分类短语，供联网页面解析使用。
function M.detect_categories(text)
  local s = tostring(text or "")
  local low = s:lower()
  local out, seen = {}, {}
  for _, phrase in ipairs(CATEGORY_PHRASES) do
    local key = phrase:lower()
    local p = 1
    while true do
      local a, b = low:find(key, p, true)
      if not a then break end
      if not seen[phrase] then
        seen[phrase] = true
        out[#out + 1] = phrase
      end
      p = b + 1
    end
  end
  return out
end

function M.valid_kind(k) return valid_kind(k) end
function M.valid_use_case(k) return valid_use_case(k) end
function M.catkey(s) return catkey(s) end

return M
