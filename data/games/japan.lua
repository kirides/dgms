-- Character codes of the Japanese World DS, Sunburst and Moonlight, read off their font.
local LETTERS = " 0123456789/%:'\"·,.!?()+-=ー~…『』±ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
  .. "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"
  .. "がぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽぁぃぅぇぉっゃゅょゎ"
  .. "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲン"
  .. "ヴガギグゲゴザジズゼゾダヂヅデドバビブベボパピプペポァィゥェォッャュョヮ゛゜、。♥♪★&#※‥$→←↑↓"
  .. "進化幼年成長熟完全究極期体育技一二人匹場去超率火雷風水聖闇日αβγεδ∞退習得誕生"
local out, n = {}, 0
for letter in LETTERS:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
  out[n], n = letter, n + 1
end
assert(n == 304)
out[304], out[305] = "bit", "kg"
for letter in ("以上下追加島光地鋼×"):gmatch("[\194-\244][\128-\191]*") do
  out[#out + 1] = letter
end
-- Words that stand where there is nothing (src/rom/text.lua): "not set", "help on the skill not set", "spare", "DigiDex
-- unused". Not among the letters, which some go through one by one.
local unset = {
  ["みせってい"] = true,
  ["わざヘルプ みせってい"] = true,
  ["よびらん"] = true,
  ["ずかん みしよう"] = true,
}
-- centred: the font has its narrow letters in the middle of their cell (src/rom/font.lua).
return setmetatable(out, { __index = { unset = unset, centred = true } })
