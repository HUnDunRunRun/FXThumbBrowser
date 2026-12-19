local M = {}

local TRIM = function(s)
  return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local TYPE_PREFIXES = {
  { "VST3i:", "VST3i" }, { "VST3:", "VST3" }, { "VST:", "VST" },
  { "AUi:", "AUi" }, { "AU:", "AU" }, { "CLAP:", "CLAP" },
  { "JS:", "JS" }, { "DXi:", "DXi" }, { "DX:", "DX" }, { "LV2:", "LV2" },
}

local function escape_plain(s)
  return (tostring(s or ""):gsub("([^%w])", "%%%1"))
end

local CHANNEL_SUFFIXES = {
  mono = true, stereo = true, quad = true, ["5.0"] = true, ["5.1"] = true,
  ["7.1"] = true, ambix = true, ambisonics = true, lcr = true,
  ["5.0.2"] = true, ["5.0.4"] = true, ["5.1.2"] = true, ["5.1.4"] = true,
  ["6.0"] = true, ["6.1"] = true, ["7.0"] = true, ["7.0.2"] = true,
  ["7.0.4"] = true, ["7.0.6"] = true, ["7.1.2"] = true, ["7.1.4"] = true,
  ["7.1.6"] = true, ["9.0.4"] = true, ["9.0.6"] = true, ["9.1.4"] = true,
  ["9.1.6"] = true,
}

local function strip_trailing_channel_suffix(s)
  while true do
    local head, tail = s:match("^(.-)%s+([%w%.%-/]+)$")
    if not head or head == "" then break end
    local ok = true
    for part in tail:gmatch("[^/]+") do
      if not CHANNEL_SUFFIXES[part:lower()] then ok = false break end
    end
    if not ok then break end
    s = head
  end
  return s
end

-- 去掉格式、厂商前缀、声道/多格式后缀，保留真正的产品名。
function M.normalize_name(name, vendor)
  local s = TRIM(name)
  for _, entry in ipairs(TYPE_PREFIXES) do
    if s:sub(1, #entry[1]) == entry[1] then
      s = s:sub(#entry[1] + 1)
      break
    end
  end
  s = s:gsub("%s*!!!%a+", "")
  s = s:gsub("%s*<[%w_]+>%s*$", "")
  for _ = 1, 4 do
    local n = s:gsub("%s*%b()%s*$", "")
    if n == s then break end
    s = n
  end
  local v = TRIM(vendor)
  if v ~= "" then
    s = s:gsub("^%s*" .. escape_plain(v) .. "%s*[:%-–—]?%s*", "")
  end
  s = s:gsub("^%s*Waves%s*[:%-–—]?%s*", "")
  s = s:gsub("^%s*Plugin Alliance%s*[:%-–—]?%s*", "")
  s = s:gsub("^%s*Universal Audio%s*[:%-–—]?%s*", "")
  s = s:gsub("^%s*Valhalla DSP,? LLC%s*[:%-–—]?%s*", "")
  s = s:gsub("^%s*L%-ISA%s*[:%-–—]?%s*", "")
  s = s:gsub("^%s*Freakshow Industries%s*[:%-–—]?%s*", "")
  s = s:gsub("^%s*Everworks?%s*[:%-–—]?%s*", "")
  s = s:gsub("^%s*Cockos%s*[:%-–—]?%s*", "")
  s = s:gsub("^%s*Apple%s*[:%-–—]?%s*", "")
  s = strip_trailing_channel_suffix(TRIM(s))
  return TRIM(s)
end

-- CamelCase/模型数字拆词，保留模型编号（如 Q10 -> q 10、MC 77 -> mc 77）。
local function tokenize(s)
  s = tostring(s or "")
  s = s:gsub("(%u)(%u%l)", "%1 %2")
  s = s:gsub("(%l)(%u)", "%1 %2")
  s = s:gsub("(%a)(%d)", "%1 %2")
  s = s:gsub("(%d)(%a)", "%1 %2")
  s = " " .. s:lower():gsub("[^%w]+", " ") .. " "
  return s:gsub("%s+", " ")
end

local function phrase_in(t, phrase)
  local p = tokenize(phrase)
  if t:find(p, 1, true) ~= nil then return true end
  -- 规则表里的产品名有时省掉了 CamelCase 边界（如 CLA MixDown -> cla mix down）；
  -- 两边去掉空格后再比对一次，避免大小写写法差异导致漏判。
  local tc = t:gsub(" ", "")
  local pc = p:gsub(" ", "")
  return pc ~= "" and tc:find(pc, 1, true) ~= nil
end

function M.tokenize(s)
  return tokenize(s)
end

M.FUNCTION_PRIORITY = {
  "Channel Strip", "Amp/Cab", "EQ", "Compressor", "Dynamics", "Saturator", "Distortion",
  "Reverb", "Delay", "Modulation", "Filter", "Pitch", "Spatial", "Analyzer",
  "Instrument", "Restoration", "Utility",
}

M.USE_CASE_PRIORITY = {
  "Guitar & Bass", "Vocals", "Drums", "Keys / Synth", "Piano", "Strings", "Brass",
  "Mastering", "Mixing", "Sound Design", "Virtual Instruments",
}

local VALID_KINDS = {}
for _, k in ipairs(M.FUNCTION_PRIORITY) do VALID_KINDS[k] = true end
local VALID_USE_CASES = {}
for _, k in ipairs(M.USE_CASE_PRIORITY) do VALID_USE_CASES[k] = true end
VALID_KINDS.Other = true

-- 通用功能规则。注意：营销正文里的 amp / cab / combo / amplifier 这类词
-- 被刻意移出了 Amp/Cab 规则，只保留明确的品牌/型号/设备短语，避免
-- "limiting amplifiers" 之类文案把压缩器误判成箱头。
local FUNCTION_RULES = {
  { kind = "Channel Strip", weight = 5,
    words = { "console", "consoles", "consolestrip" },
    subs = { "channelstrip", "channel strip", "bx_console", "bx console",
      "console emulation", "channel amplifier", "channel preamp" } },
  { kind = "Amp/Cab", weight = 5,
    words = { "cabinet", "cabinets" },
    subs = { "ampeg", " svt", "svt-", "svt_", "bassman", "darkglass", "sansamp",
      "gallien", "guitar rig", "bass rig", "amplitube", "bias amp", "neural dsp",
      "archetype", "mesa boogie", "marshall", "jcm", "fender", "diezel", "engl",
      "guitar amp", "bass amp", "amp simulator", "amp sim", "amp cab", "b15n", "v4b",
      "gtr amp", "guitar cabinet", "bass cabinet", "prs archon", "prs dallas", "prs v9" } },
  { kind = "EQ", weight = 4,
    words = { "eq", "equalizer", "equaliser", "equalization", "parametric", "graphic" },
    subs = { "pro q", "pro-q", "nband eq", "n band eq", "graphic eq", "parametric eq",
      "dynamic eq", "massive passive", "pultec", "api 550", "api 560" } },
  { kind = "Compressor", weight = 4,
    words = { "compressor", "compress", "comp", "glue", "1176", "la2a", "opto", "opticom",
      "fairchild", "dbx", "cl1b", "vca", "buscomp", "distressor" },
    subs = { "bus comp", "dyncomp", "la-2a", "la 2a", "dynamics processor", "mc 77", "mc77",
      "rs124", "xcomp" } },
  { kind = "Dynamics", weight = 3,
    words = { "limiter", "limit", "gate", "expander", "multiband", "transient", "deesser",
      "desser", "duck", "ducker", "maximizer", "dynamics" },
    subs = { "de-esser", "multiband", "limiter", "transient", "dynamic" } },
  { kind = "Saturator", weight = 3,
    words = { "saturator", "saturation", "tape", "cassette", "reel", "warmth",
      "harmonic", "harmonics", "softclip" },
    subs = { "tape sat", "tube sat", "valve sat", "soft clip", "tape recorder",
      "reel to reel", "reel-to-reel", "fatso", "supermassive" } },
  { kind = "Distortion", weight = 3,
    words = { "distortion", "distort", "fuzz", "overdrive", "crunch", "clipper",
      "clip", "drive", "pedal" },
    subs = { "distortion pedal", "fuzz pedal", "overdrive pedal" } },
  { kind = "Reverb", weight = 4,
    words = { "reverb", "verb", "convolution", "hall", "plate", "chamber", "chambers", "spring", "room" },
    subs = { "reverb", "verbate", "capitol studios", "sound city studios",
      "ocean way studios" } },
  { kind = "Delay", weight = 4,
    words = { "delay", "echo" },
    subs = { "tape echo", "ping pong" } },
  { kind = "Modulation", weight = 4,
    words = { "chorus", "flanger", "phaser", "phasor", "tremolo", "vibrato",
      "modulation", "rotary", "dimension" },
    subs = { "uni vibe", "uni-vibe", "chorus", "flanger", "phaser" } },
  { kind = "Filter", weight = 3,
    words = { "filter", "lowpass", "highpass", "bandpass", "shelf", "shelving", "notch",
      "hipass" },
    subs = { "low pass", "high pass", "band pass", "lowpass", "highpass", "vog" } },
  { kind = "Pitch", weight = 3,
    words = { "pitch", "autotune", "autotuna", "vocoder", "harmony", "harmonies", "harmonizer" },
    subs = { "auto tune", "pitch shift", "pitch correction", "topline vocal tune", "rea tune" } },
  { kind = "Spatial", weight = 3,
    words = { "surround", "spatial", "panner", "panning", "width",
      "widener", "imager", "binaural", "ambisonic" },
    subs = { "mid side", "m/s", "stereo imaging", "stereo imager" } },
  { kind = "Analyzer", weight = 3,
    words = { "analyzer", "analyser", "spectrum", "meter", "metering", "loudness", "tuner" },
    subs = { "analyzer", "analyser", "meter", "metric ab", "metricab" } },
  { kind = "Instrument", weight = 3,
    words = { "synth", "synthesizer", "sampler", "rompler", "instrument", "instruments",
      "keyboard", "beatmaker" },
    subs = { "drum machine", "virtual instrument", "sample library", "sampl o matic" } },
  { kind = "Restoration", weight = 4,
    words = { "restoration", "denoise", "declick", "declip", "dehum", "repair", "restore" },
    subs = { "de noise", "de click", "de crackle", "de hum", "de-noise" } },
  { kind = "Utility", weight = 2,
    words = { "utility", "tool", "tools", "gain", "trim", "volume", "router", "mixer", "compare" },
    subs = { "ab compare", "a b compare" } },
}

local USE_CASE_RULES = {
  { case = "Guitar & Bass", weight = 4,
    words = { "guitar", "guitars", "gtr", "bass", "basses", "bassist", "bassists",
      "amp", "amps", "cab", "cabs", "cabinet", "cabinets", "pedal", "pedals",
      "stompbox", "stompboxes" },
    phrases = { "guitar rig", "bass rig", "bass guitar", "electric guitar",
      "acoustic guitar", "guitar amp", "bass amp", "amp sim", "amp simulator",
      "amp head", "amp cab", "pedalboard", "tube screamer", "big muff",
      "upright bass", "double bass", "jazz bass", "precision bass", "p bass",
      "j bass", "guitar cab", "amp cabinet" },
    subs = { "ampeg", "svt", "bassman", "darkglass", "sansamp", "gallien", "amplitube",
      "guitar rig", "bias amp", "neural dsp", "archetype", "mesa boogie", "marshall",
      "fender", "jcm", "jcm800", "jcm 800", "b15n", "v4b", "amp sim", "amp simulator",
      "amp head", "pedalboard", "tube screamer", "ts808", "ts9", "big muff", "klon",
      "centaur", "archon", "prs", "5150", "friedman", "diezel", "engl", "evh",
      "orange amp", "matchless", "soldano", "helix", "tonex", "kemper", "fractal" } },
  { case = "Vocals", weight = 4,
    words = { "vocal", "vocals", "voc", "vox", "vocalist", "vocalists", "voice",
      "voices", "singer", "singers", "singing", "choir", "choirs", "chant", "chants",
      "bgv", "bgvs", "deesser", "deessers", "autotune", "autotuna" },
    phrases = { "de esser", "de-esser", "backing vocal", "backing vocals",
      "lead vocal", "lead vocals", "vocal chain", "vocal rider", "vocal tune",
      "pitch correction", "vocal booth", "vocal bender", "vocal studio" },
    subs = { "butch vig vocals", "ovox", "clarity vx", "vocal rider",
      "pitch correction", "auto tune" } },
  { case = "Drums", weight = 4,
    words = { "drum", "drums", "drummer", "drummers", "drm", "kick", "kicks",
      "snare", "snares", "tom", "toms", "hihat", "hihats", "cymbal", "cymbals",
      "percussion", "perc", "beat", "beats", "groove", "grooves", "breakbeat",
      "drumkit" },
    phrases = { "drum machine", "drum kit", "kick drum", "snare drum", "hi hat",
      "hi-hat", "808 drum", "808 drums", "808 kit", "909 drum", "electronic drums",
      "acoustic drums", "drum loop", "drum rack", "drum room", "drum bus",
      "drum trigger" },
    subs = { "drum machine", "beatmaker", "909", "808" } },
  { case = "Keys / Synth", weight = 4,
    words = { "key", "keys", "keyboard", "keyboards", "kbd", "synth", "synths",
      "synthesizer", "synthesizers", "organ", "organs", "hammond", "rhodes",
      "wurlitzer", "mellotron", "clavinet", "clav", "b3" },
    phrases = { "keys synth", "keys / synth", "hammond organ", "rhodes piano",
      "wurlitzer piano", "clavinet", "electric piano", "vox continental",
      "farfisa", "combo organ" },
    subs = { "moog", "minimoog", "juno", "jupiter", "prophet", "oberheim", "dx7",
      "cs80", "nord", "korg", "clavinet", "wurlitzer", "mellotron", "farfisa" } },
  { case = "Piano", weight = 4,
    words = { "piano", "pianos", "pno", "pianoteq", "pianocentric" },
    phrases = { "grand piano", "upright piano", "electric grand", "felt piano",
      "lofi piano", "piano library", "piano studio" },
    subs = { "grand piano", "upright piano", "pianoteq" } },
  { case = "Strings", weight = 4,
    words = { "string", "strings", "violin", "violins", "viola", "violas", "cello",
      "cellos", "contrabass", "fiddle", "fiddles", "orchestra", "orchestral",
      "orchestration" },
    phrases = { "string section", "double bass", "chamber strings", "solo strings",
      "string ensemble", "string quartet", "orchestra hit" },
    subs = { "string section", "chamber strings", "solo strings" } },
  { case = "Brass", weight = 4,
    words = { "brass", "brasses", "trumpet", "trumpets", "tpt", "sax", "saxophone",
      "saxophones", "horn", "horns", "trombone", "trombones", "tbn", "tuba", "tubas",
      "flugelhorn", "flugel", "cornet", "euphonium", "sousaphone" },
    phrases = { "brass section", "french horn", "sax section", "trumpet section",
      "horn section", "brass ensemble" },
    subs = { "brass section", "french horn" } },
  { case = "Mastering", weight = 3,
    words = { "mastering", "master", "loudness", "maximizer", "ozone", "mastered" },
    phrases = { "mastering", "loudness meter", "mastering suite" },
    subs = { "mastering", "maximizer", "mastering suite" } },
  { case = "Mixing", weight = 3,
    words = { "mixing", "mix", "mixer", "mixers", "mixbus" },
    phrases = { "mixing", "mix bus", "mixing console", "mixer" },
    subs = { "mixing", "mix bus", "mixing console" } },
  { case = "Sound Design", weight = 3,
    words = { "texture", "textures", "granular", "creative", "soundscape",
      "soundscapes" },
    phrases = { "sound design", "sound designer", "granular synth", "texture pad" },
    subs = { "sound design", "sounddesign", "granular" } },
  { case = "Virtual Instruments", weight = 3,
    words = { "virtual", "rompler", "sampler", "samplers", "synth", "synths",
      "synthesizer", "synthesizers", "instrument", "instruments", "vsti" },
    phrases = { "virtual instrument", "sample library", "sample player",
      "software instrument", "synth engine" },
    subs = { "virtual instrument", "sample library", "kontakt", "sampletank",
      "sampl o matic", "omnisphere" } },
}

local function has_word(w, x)
  return w:find(" " .. x .. " ", 1, true) ~= nil
end

local function has_sub(s, x)
  local first, last = x:sub(1, 1), x:sub(-1)
  local first_word = first:match("%w") ~= nil
  local last_word = last:match("%w") ~= nil
  local start = 1
  while true do
    local i, j = s:find(x, start, true)
    if not i then return false end
    local before = i > 1 and s:sub(i - 1, i - 1) or ""
    local after = j < #s and s:sub(j + 1, j + 1) or ""
    local before_ok = (not first_word) or (before == "" or before:match("%w") == nil)
    local after_ok = (not last_word) or (after == "" or after:match("%w") == nil)
    if before_ok and after_ok then return true end
    start = i + 1
  end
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
    local hits, seen = 0, {}
    for _, x in ipairs(rule.words or {}) do
      local term = tostring(x):lower()
      if not seen[term] and has_word(w, x) then
        seen[term] = true
        hits = hits + 1
      end
    end
    for _, x in ipairs(rule.subs or {}) do
      local term = tostring(x):lower()
      if not seen[term] and low:find(term, 1, true) then
        seen[term] = true
        hits = hits + 1
      end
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
    if not cur then
      by_value[item.value] = { value = item.value, score = item.score, terms = {} }
      cur = by_value[item.value]
    elseif item.score > cur.score then
      cur.score = item.score
    end
    if item.terms then
      for _, term in ipairs(item.terms) do
        if not contains(cur.terms, term) then cur.terms[#cur.terms + 1] = term end
      end
    end
  end
  local out = {}
  for _, item in pairs(by_value) do out[#out + 1] = item end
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

local function has_any_word(tokens, list)
  for _, word in ipairs(list) do
    if has_word(tokens, word) then return true end
  end
  return false
end

local function has_any_phrase(tokens, list)
  for _, phrase in ipairs(list) do
    if phrase_in(tokens, phrase) then return true end
  end
  return false
end

local function apply_vox_conflict(text, scores)
  local tokens = tokenize(text)
  local by = {}
  for i, item in ipairs(scores) do by[item.value] = i end
  local vi = by["Vocals"]
  if not vi then return end
  local v = scores[vi]
  local vox_used = false
  for _, term in ipairs(v.terms or {}) do
    if term == "vox" then vox_used = true break end
  end
  if not vox_used or not has_word(tokens, "vox") then return end
  local amp_ctx = has_any_word(tokens, { "amp", "amps", "amplifier", "amplifiers",
    "guitar", "guitars", "cab", "cabs", "cabinet", "cabinets", "vt", "svt" })
    or has_any_phrase(tokens, { "ac 30", "ac 15", "ac 10", "ac 4", "ac30", "ac15",
      "ac10", "ac4", "amp sim", "guitar amp", "bass amp", "amp head", "amp cab",
      "tube amp", "valve amp" })
  local key_ctx = has_any_word(tokens, { "organ", "keyboard", "keys", "key" })
    or has_any_phrase(tokens, { "vox continental", "combo organ", "farfisa" })
  local vocal_ctx = has_any_word(tokens, { "vocal", "vocals", "vocalist", "vocalists",
    "voice", "voices", "singer", "singers", "choir", "choirs", "bgv", "bgvs",
    "deesser", "deessers" })
    or has_any_phrase(tokens, { "de esser", "de-esser", "vocal chain", "vocal rider",
      "vocal tune", "pitch correction", "backing vocal", "backing vocals" })
  if vocal_ctx or (not amp_ctx and not key_ctx) then return end
  -- Vox 既可能是人声缩写，也可能是 Vox 品牌的吉他音箱/风琴。
  local kept = {}
  for _, term in ipairs(v.terms) do
    if term ~= "vox" then kept[#kept + 1] = term end
  end
  v.terms = kept
  v.score = math.max(0, (v.score or 0) - 4)
  if #kept == 0 or v.score <= 0 then
    for i, item in ipairs(scores) do
      if item.value == "Vocals" then table.remove(scores, i) break end
    end
  end
  local target = amp_ctx and "Guitar & Bass" or "Keys / Synth"
  local found = nil
  for _, item in ipairs(scores) do
    if item.value == target then found = item break end
  end
  if not found then
    found = { value = target, score = 0, terms = {} }
    scores[#scores + 1] = found
  end
  if not contains(found.terms, "vox") then found.terms[#found.terms + 1] = "vox" end
  found.score = (found.score or 0) + 6
end

local function collect_use_cases_full(text)
  local w = tokenize(text)
  local low = tostring(text or ""):lower()
  local scored = {}
  for _, rule in ipairs(USE_CASE_RULES) do
    local score, terms, seen_terms = 0, {}, {}
    local function add(term, points)
      local key = term:lower()
      if not seen_terms[key] then
        seen_terms[key] = true
        score = score + points
        terms[#terms + 1] = term:lower()
      end
    end
    for _, raw in ipairs(rule.words or {}) do
      local term = tostring(raw):lower()
      if has_word(w, term) then add(term, rule.word_weight or 4) end
    end
    for _, raw in ipairs(rule.phrases or {}) do
      if phrase_in(w, raw) then add(tostring(raw):lower(), rule.phrase_weight or 6) end
    end
    for _, raw in ipairs(rule.subs or {}) do
      if low:find(tostring(raw):lower(), 1, true) then
        add(tostring(raw):lower(), rule.sub_weight or 2)
      end
    end
    if score > 0 then
      scored[#scored + 1] = { value = rule.case, score = score, terms = terms }
    end
  end
  apply_vox_conflict(text, scored)
  local cases = ordered_scores(scored, M.USE_CASE_PRIORITY)
  local out, seen = {}, {}
  for _, item in ipairs(cases) do
    if VALID_USE_CASES[item.value] and #out < 3 then
      out[#out + 1] = { value = item.value, score = item.score, terms = item.terms or {} }
      seen[item.value] = true
    end
  end
  return out
end

local function collect_use_cases(text)
  local out = {}
  for _, item in ipairs(collect_use_cases_full(text)) do
    out[#out + 1] = item.value
  end
  return out
end

-- 对一段文本按通用规则评分；opts.low_trust 用于网页正文等低可信文本。
function M.classify_text_full(text, opts)
  opts = opts or {}
  local s = tostring(text or "")
  local w = tokenize(s)
  local funcs = ordered_scores(score_rules(FUNCTION_RULES, "kind", s, w), M.FUNCTION_PRIORITY)
  local kinds, seen = {}, {}
  for _, item in ipairs(funcs) do
    if VALID_KINDS[item.value] and #kinds < 3 then append_unique(kinds, seen, item.value) end
  end
  local use_case_matches = collect_use_cases_full(s)
  local use_cases = {}
  for _, item in ipairs(use_case_matches) do use_cases[#use_cases + 1] = item.value end
  local kind = kinds[1] or "Other"
  if kind == "Amp/Cab" and #use_cases == 0 then
    use_cases[1] = "Guitar & Bass"
    use_case_matches[1] = { value = "Guitar & Bass", score = 4, terms = { "fallback" } }
  elseif kind == "Instrument" and #use_cases == 0 then
    use_cases[1] = "Virtual Instruments"
    use_case_matches[1] = { value = "Virtual Instruments", score = 3, terms = { "fallback" } }
  elseif kind == "Instrument" and #use_cases > 0 and #use_cases < 3
      and not contains(use_cases, "Virtual Instruments") then
    use_cases[#use_cases + 1] = "Virtual Instruments"
    use_case_matches[#use_case_matches + 1] = {
      value = "Virtual Instruments", score = 3, terms = { "instrument" },
    }
  end
  local confidence
  if kind == "Other" then
    confidence = 0.2
  elseif opts.low_trust then
    confidence = 0.45
  elseif opts.title then
    confidence = 0.75
  else
    confidence = 0.65
  end
  return {
    kind = kind,
    kinds = #kinds > 0 and kinds or { "Other" },
    use_cases = use_cases,
    use_case_matches = use_case_matches,
    confidence = confidence,
    source = kind ~= "Other" and "rule" or "fallback",
    matched = funcs,
  }
end

-- Waves 产品族谱：按产品名确定性判断，不依赖官网（官网对脚本请求返回 Loading）。
local WAVES_RULES = {
  { kind = "Spatial", patterns = {
    "nx", "cla nx", "abs nx", "b360", "um225", "um226", "dts neural",
    "immersive wrapper", "s1 ms matrix", "s1 shuffler", "ps22", "center",
    "abbey road studio 3", "inphase", "l isa" } },
  { kind = "Pitch", patterns = {
    "waves tune", "tune lt", "tune real time", "ovox", "morphoder",
    "vocal bender", "torque", "doppler" } },
  { kind = "Restoration", patterns = {
    "x click", "x crackle", "x fdbk", "x hum", "x noise", "z noise", "wns", "ns1",
    "clarity vx", "debreath", "feedback hunter" } },
  { kind = "Instrument", patterns = { "emo generator" } },
  { kind = "Amp/Cab", patterns = {
    "prs archon", "prs dallas", "prs v9", "gtr tool rack",
    "voltage amps bass", "voltage amps guitar" } },
  { kind = "Channel Strip", patterns = {
    "abbey road redd 37 51", "abbey road redd 17", "abbey road emi tg12345 ch",
    "abbey road tg mastering", "cla mixhub", "cla mixhub lite", "cla bass",
    "cla drums", "cla guitars", "cla vocals", "cla unplugged", "cla epic",
    "cla effects", "butch vig vocals", "jjp bass", "jjp cymb perc", "jjp drums",
    "jjp guitars", "jjp strings keys", "jjp vocals", "e kramer ba", "e kramer dr",
    "e kramer fx", "e kramer gt", "e kramer vc", "maserati acg", "maserati drm",
    "maserati gti", "maserati vx1", "rchannel", "sslchannel", "sslgchannel",
    "ssl ev2 channel", "scheps omni channel", "nls channel", "nls buss",
    "rogue rack" } },
  { kind = "EQ", patterns = {
    "api 550a", "api 550b", "api 560", "f6", "f6 rta", "geq classic", "geq modern",
    "kramer hls", "q1", "q2", "q3", "q4", "q6", "q8", "q10", "req 2", "req 4",
    "req 6", "veq3", "veq4", "ssleq", "scheps 73", "puigtec eqp1a", "puigtec meq5",
    "curves aq", "curves equator", "curves resolve", "emo q4", "w43",
    "abbey road rs56", "mannym tone shaper" } },
  { kind = "Compressor", patterns = {
    "api 2500", "c4", "c6", "c6 sidechain", "cla 2a", "cla 3a", "cla 76",
    "dpr 402", "kramer pie", "mv2", "renaissance axx", "puigchild 660",
    "puigchild 670", "rvox", "purple audio mc 77", "mc 77", "mc77",
    "abbey road rs124", "rs124" } },
  { kind = "Dynamics", patterns = {
    "l1", "l2", "l3 ll multi", "l3 ll ultra", "l316", "l4 ultramaximizer", "emo d5",
    "linmb", "idx intelligent dynamics", "idx live intelligent dynamics",
    "smack attack", "transx multi", "transx wide", "sibilance", "sibilance live",
    "deesser", "rdeesser", "bass rider", "bass rider live", "vocal rider",
    "vocal rider live", "one knob louder", "one knob pressure", "one knob pumper",
    "pse", "impusher", "rogue brutewall", "silk vocal", "silky", "vitamin" } },
  { kind = "Saturator", patterns = {
    "aphex vintage exciter", "aphex", "magma bb tubes", "magma lil tube",
    "magma stressbox", "abbey road vinyl", "retro fi", "maxxbass", "rbass",
    "submarine", "loair", "rogue samptone", "one knob phatter", "one knob brighter",
    "maserati hmx", "abbey road j37 tape", "reel adt" } },
  { kind = "Distortion", patterns = {
    "one knob driver", "mdmx screamer", "gtr stomp" } },
  { kind = "Reverb", patterns = {
    "ir l", "ir1", "irlive", "ir360", "lofi space", "saphira", "space rider",
    "magma springs", "maserati b72", "maserati grp", "one knob wetter",
    "abbey road chambers", "abbey road plates" } },
  { kind = "Delay", patterns = { "supertap", "rogue bbd" } },
  { kind = "Modulation", patterns = {
    "doubler2", "doubler4", "mondomod", "enigma", "multimod", "kaleidoscopes",
    "brauer motion" } },
  { kind = "Filter", patterns = { "emo f2" } },
  { kind = "Analyzer", patterns = {
    "paz frequency", "paz position", "dorrough", "wlm plus", "wlm meter",
    "abbey road tg meter bridge", "vu meter", "tract measure", "key detector" } },
  { kind = "Utility", patterns = {
    "audio track", "cosmos sample finder", "gw mixcentric", "gw tonecentric",
    "gw voicecentric", "gw pianocentric", "studio verse audio effects",
    "stream send", "stream receive", "playlist rider", "sub align",
    "in trigger", "q capture", "q clone", "sync vx", "tract",
    "abbey road the king s microphones", "cla mixdown", "scheps parallel particles",
    "mannym tripled", "rogue pre focus" } },
}

local WAVES_USE_CASE_HINTS = {
  { case = "Guitar & Bass", patterns = { "bass", "rbass", "maxxbass", "submarine",
    "loair", "guitars", "gtr", "prs", "ampeg" } },
  { case = "Vocals", patterns = { "vocals", "vocal", "ovox", "sibilance", "deesser",
    "clarity vx", "butch vig" } },
  { case = "Drums", patterns = { "drums", "drm", "cymbal", "kick", "snare" } },
  { case = "Piano", patterns = { "piano", "pianocentric" } },
  { case = "Keys / Synth", patterns = { "keys", "synth", "organ" } },
}

local function match_pattern_list(tokens, patterns)
  for _, p in ipairs(patterns or {}) do
    if phrase_in(tokens, p) then return p end
  end
  return nil
end

local function classify_waves(name)
  local tokens = tokenize(name)
  for _, rule in ipairs(WAVES_RULES) do
    local hit = match_pattern_list(tokens, rule.patterns)
    if hit then
      local use_cases, seen = {}, {}
      for _, u in ipairs(collect_use_cases(name)) do append_unique(use_cases, seen, u) end
      local use_case_matches = collect_use_cases_full(name)
      for _, hint in ipairs(WAVES_USE_CASE_HINTS) do
        if #use_cases < 3 and match_pattern_list(tokens, hint.patterns) then
          local before = #use_cases
          append_unique(use_cases, seen, hint.case)
          if #use_cases > before then
            use_case_matches[#use_case_matches + 1] = {
              value = hint.case, score = 3, terms = { "wavehint" },
            }
          end
        end
      end
      return {
        kind = rule.kind,
        kinds = { rule.kind },
        use_cases = use_cases,
        use_case_matches = use_case_matches,
        confidence = 0.88,
        source = "rule",
        matched = { { value = rule.kind, pattern = hit } },
      }
    end
  end
  return nil
end

-- 明确型号/品牌的补充规则（与厂商无关；比通用关键词更可信）。
local SPECIAL_NAME_RULES = {
  { kind = "Compressor", patterns = {
    "purple audio mc 77", "mc 77", "mc77", "abbey road rs124", "rs124",
    "distressor", "empirical labs distressor", "purple audio mc 77 fet" } },
  { kind = "Saturator", patterns = {
    "fatso", "empirical labs fatso", "abbey road vinyl", "vinyl" } },
  { kind = "EQ", patterns = { "massive passive", "manley massive passive", "pultec" } },
  { kind = "Filter", patterns = { "little labs vog" } },
  { kind = "Analyzer", patterns = { "metricab", "metric ab" } },
  { kind = "Reverb", patterns = { "valhalla supermassive", "supermassive" } },
  { kind = "Pitch", patterns = { "topline vocal tune" } },
  { kind = "Amp/Cab", patterns = { "paradise guitar studio", "ampeg", "svt", "ampeg svt" } },
  { kind = "Instrument", patterns = {
    "bx oberhausen", "ds thorn", "thorn", "knifonium", "battalion", "unfiltered audio lion",
    "reaktor", "synth", "drum machine", "fabfilter one", "twin 3" } },
  { kind = "Compressor", patterns = {
    "purple audio mc 77", "mc 77", "mc77", "abbey road rs124", "rs124",
    "distressor", "empirical labs distressor", "fabfilter pro c", "pro c" } },
  { kind = "EQ", patterns = { "massive passive", "manley massive passive", "pultec",
    "fabfilter pro q", "pro q" } },
  { kind = "Reverb", patterns = { "valhalla supermassive", "supermassive",
    "fabfilter pro r", "pro r" } },
  { kind = "Dynamics", patterns = { "fabfilter pro l", "pro l", "fabfilter pro g", "pro g",
    "fabfilter pro ds", "pro ds", "fabfilter pro mb", "pro mb" } },
  { kind = "Distortion", patterns = { "fabfilter saturn", "saturn 2" } },
  { kind = "Filter", patterns = { "fabfilter volcano", "volcano" } },
  { kind = "Delay", patterns = { "fabfilter timeless", "timeless 3" } },
  { kind = "Channel Strip", patterns = {
    "lindell 50 buss", "lindell 69 buss", "lindell 80 bus", "manley tube preamp",
    "lindell channelx", "channelx", "channel x" } },
  { kind = "Amp/Cab", patterns = { "enigmatic 82 amp", "enigmatic", "uadx lion 68", "lion 68",
    "uadx ruby 63", "ruby 63", "uadx showtime 64", "showtime 64" } },
  { kind = "Analyzer", patterns = { "streamliner" } },
  { kind = "Utility", patterns = {
    "au audio file player", "au net receive", "au net send", "au scheduled sound player",
    "au speech synthesis", "au round trip aac", "au roger beep", "rea cast", "rea control midi",
    "rea insert", "rea ninjam", "rea stream", "cosmos sample finder" } },
  { kind = "Restoration", patterns = { "au sound isolation", "sound isolation" } },
  { kind = "Filter", patterns = { "hipass", "highpass", "lowpass", "bandpass", "au filter" } },
  { kind = "Compressor", patterns = { "au dynamics processor", "dynamics processor" } },
  { kind = "Pitch", patterns = { "rea tune", "rea voice", "rea vocode", "vocoder", "au pitch" } },
  { kind = "Reverb", patterns = { "rea verbate", "verbate", "au reverb", "au matrix reverb" } },
  { kind = "Instrument", patterns = { "sampl o matic", "samplomatic", "rea synth", "reasynth",
    "dls music device" } },
  { kind = "Spatial", patterns = { "l isa", "s360", "au surround", "xs surround" } },
  { kind = "Saturator", patterns = { "magnetar", "vibe analog machines", "vibe analog" } },
  { kind = "Channel Strip", patterns = { "d n a ultimate", "d n a vocals" } },
  { kind = "Restoration", patterns = { "everclean" } },
}

local function classify_special(name)
  local tokens = tokenize(name)
  for _, rule in ipairs(SPECIAL_NAME_RULES) do
    local hit = match_pattern_list(tokens, rule.patterns)
    if hit then
      local use_case_matches = collect_use_cases_full(name)
      local use_cases = {}
      for _, item in ipairs(use_case_matches) do use_cases[#use_cases + 1] = item.value end
      if rule.kind == "Amp/Cab" and #use_cases == 0 then use_cases[1] = "Guitar & Bass" end
      if rule.kind == "Instrument" and #use_cases == 0 then use_cases[1] = "Virtual Instruments" end
      if rule.kind == "Amp/Cab" and #use_case_matches == 0 then
        use_case_matches[1] = { value = "Guitar & Bass", score = 4, terms = { "fallback" } }
      elseif rule.kind == "Instrument" and #use_case_matches == 0 then
        use_case_matches[1] = { value = "Virtual Instruments", score = 3, terms = { "fallback" } }
      end
      return {
        kind = rule.kind,
        kinds = { rule.kind },
        use_cases = use_cases,
        use_case_matches = use_case_matches,
        confidence = 0.86,
        source = "rule",
        matched = { { value = rule.kind, pattern = hit } },
      }
    end
  end
  return nil
end

function M.classify_name(name, vendor, ident)
  local normalized = M.normalize_name(name, vendor)
  local lowv = tostring(vendor or ""):lower()
  local rawname = tostring(name or ""):lower()
  local is_waves = lowv == "waves" or lowv == "waves audio"
    or rawname:match("^%s*waves%s*[:%-]") ~= nil
    or tostring(ident or ""):lower():match("^%s*waves%s*[:%-]") ~= nil
  local r = nil
  if is_waves then r = classify_waves(normalized) end
  if not r then r = classify_special(normalized) end
  if r then return r end
  local generic = M.classify_text_full(normalized, { title = true })
  return generic
end

function M.classify_text(text)
  local r = M.classify_text_full(text)
  return VALID_KINDS[r.kind] and r.kind or "Other"
end

return M
