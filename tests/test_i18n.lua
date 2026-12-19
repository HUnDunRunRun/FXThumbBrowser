local H = dofile("tests/helpers.lua")
H.setup_path()
local tmp = H.resource_root("i18n")
reaper = {
  GetResourcePath = function() return tmp end,
  GetExtState = function() return "" end,
  SetExtState = function() end,
  RecursiveCreateDirectory = function(p) os.execute("mkdir -p '" .. p .. "'") end,
}
local I18n = require("fxthumb_i18n")
assert(I18n.t("关闭") == "关闭", "zh default")
I18n.set("en")
assert(I18n.t("关闭") == "Close", "exact translation")
assert(I18n.t("批量抓取缺失缩略图##cap_batch") == "Batch capture missing thumbnails##cap_batch", "strip ## id")
assert(I18n.t("已隔离：Foo") == "Quarantined: Foo", "prefix translation")
assert(I18n.t("重新抓取完成：成功 3，失败 1") == "Recapture complete: success 3, failed 1", "dynamic message")
assert(I18n.t("（共 3 组）") == " (total 3 groups)", "dynamic count")
assert(I18n.t("3 列") == "3 columns", "column label")
local seen = nil
reaper.ImGui_Text = function(ctx, s) seen = s end
I18n.install()
reaper.ImGui_Text({}, "关闭")
assert(seen == "Close", "installed wrapper translates display text")
I18n.set("zh")
reaper.ImGui_Text({}, "关闭")
assert(seen == "关闭", "wrapper respects zh")
print("I18N SMOKE OK")
