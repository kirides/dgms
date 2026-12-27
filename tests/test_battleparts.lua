-- Fonts, panels and the layouts of the classic battle screens, on invented bytes: luajit tests/test_battleparts.lua
package.path = "./?.lua;" .. package.path
local function w(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    v = v % 65536
    o[#o + 1] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(o)
end

-- a font of two characters, 8 x 16: the first has a dot in the upper left corner and one at the lower right, the second
-- is all 2
local Font = require("src.rom.font")
local first = "\1" .. ("\0"):rep(62) .. "\112" -- low half of a byte: the left one of two pixels
local s = w(140, 0, 8, 16) .. w(5) .. first .. w(7) .. ("\34"):rep(64)
local f = Font.load(s, { [0] = "a", [1] = "b", [9] = "c" })
assert(f.count == 2 and f.w == 8 and f.h == 16 and f.advance[0] == 5 and f.advance[1] == 7)
assert(f.code.a == 0 and f.code.b == 1 and f.code.c == nil, "a character the font does not have")
local p = f.rgba({ [1] = { 1, 0, 0 }, [2] = { 0, 1, 0 }, [7] = { 0, 0, 1 } })
assert(#p == f.width * f.height * 4 and f.width == 256 and f.height == 16)
local function at(x, y)
  local i = (y * f.width + x) * 4
  return p:byte(i + 1), p:byte(i + 2), p:byte(i + 3), p:byte(i + 4)
end
assert(at(0, 0) == 255 and select(4, at(1, 0)) == 0, "only the left pixel")
assert(select(3, at(7, 15)) == 255 and select(4, at(6, 15)) == 0, "the last pixel is in the lower tile, high half")
assert(select(2, at(8, 0)) == 255 and select(4, at(16, 0)) == 0, "the second character beside it, then nothing")
local colours = Font.palette(w(32, 0) .. w(0, 0x001F, 0x03E0) .. ("\0"):rep(26))
assert(colours[1][1] == 1 and colours[1][2] == 0 and colours[2][2] == 1)

-- a font of Nintendo's format: 3 bits for each pixel, so that one lies in two bytes; one letter, "A", 1 px in from the
-- left, and "8" only in its wide form
do
  local function d(...)
    local o = {}
    for _, v in ipairs({ ... }) do
      o[#o + 1] = w(v % 65536, math.floor(v / 65536))
    end
    return table.concat(o)
  end
  local cells = "\4\1" .. w(2) .. "\0\0\3\0" -- 4 x 1 px in 2 bytes, 3 bits
  local bits = "\41\192" .. "\0\0" -- 001 010 011 100 0000
  local cglp = "PLGC" .. d(16 + 4) .. cells .. bits
  local cwdh = "HDWC" .. d(24) .. w(0, 1) .. d(0) .. "\1\4\6" .. "\0\4\5\0\0"
  local cmap = "PAMC" .. d(32) .. w(0x41, 0x8257, 2, 0) .. d(0) .. w(2, 0x41, 0, 0x8257, 1, 0)
  local head = ("\0"):rep(16) .. "FNIF" .. d(28) .. ("\0"):rep(8)
  local at = #head + 12
  local file = head .. d(at + 8, at + #cglp + 8, at + #cglp + #cwdh + 8) .. cglp .. cwdh .. cmap
  local own = Font.nftr(file, require("src.rom.shiftjis").decode, 1)
  assert(own.code.A == 0 and own.code["8"] == 1 and own.advance[0] == 6 and own.advance[1] == 5)
  local px = own.rgba({ { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }, { 1, 1, 0 } })
  local function dot(x) return px:sub(x * 4 + 1, x * 4 + 4) end
  assert(dot(0) == "\0\0\0\0" and dot(1) == "\255\0\0\255" and dot(2) == "\0\255\0\255")
  assert(dot(3) == "\0\0\255\255" and dot(4) == "\255\255\0\255", "a pixel in two bytes")
  local cut = Font.nftr((file:gsub("\1\4\6", "\1\3\6")), require("src.rom.shiftjis").decode, 1)
  px = cut.rgba({ { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }, { 1, 1, 0 } })
  assert(dot(3) == "\0\0\255\255" and dot(4) == "\0\0\0\0", "no more columns than the font says")
end

-- panels and fonts are read once; what is missing is nil, not an error
local reads = 0
local parts = require("src.rom.battleparts").new(function(n)
  reads = reads + 1
  if n == "font/x.ntt" then return s end
end, { [0] = "a" })
assert(parts.font("x").code.a == 0 and parts.font("x") and parts.font("y") == nil and parts.font("y") == nil)
assert(reads == 3, "x with its colours, y once")
assert(parts.panel("none") == nil and parts.panel("none") == nil and reads == 6)

-- the tables of the games: Dusk has the twins of Dawn's parts and does not change them
local dawn = require("data.games.dawn.classic")(require("data.games.dawn.sprites"))
local dusk = require("data.games.dusk.classic")
assert(
  dawn.menu[1].sprite == 8
    and dusk.menu[1].sprite == 9
    and dusk.menu[1].id == "skill"
    and dusk.menu.step == dawn.menu.step
)
assert(
  dawn.placeCard.enemy[5] == 58
    and dusk.placeCard.enemy[5] == 59
    and dusk.orderCard.party == 45
    and dusk.digits.heal == 35
)
assert(dusk.race == dawn.race and dusk.noCard == dawn.noCard)

-- whole scales: the stacked screens at 1080p and 720p, a view smaller than asked for is scaled down
love = { graphics = {} }
local View = require("src.core.view")
local function whole(...) return table.concat({ View.whole(...) }, " ") end
assert(
  whole(1920, 1080, 256, 384) == "2 960 540"
    and View.whole(1280, 720, 256, 384) == 1.875
    and View.whole(300, 400, 256, 384) == 1
)
assert(whole(1280, 720, 480, 360) == "2 640 360" and whole(1920, 1080, 480, 360) == "3 640 360")
assert(View.whole(240, 180, 480, 360) == 0.5)

-- where the parts go
package.loaded["src.gfx"], package.loaded["src.ui.itemtext"] = {}, {}
local Classic = require("src.ui.battle.classic")
local a = Classic.layout(960, 540, false)
assert(a.low.w == 256 and a.low.h == 192 and a.low.y == a.screen.y + 192 and a.low.x == 352 and a.screen.y == 78)
for _, size in ipairs({ { 480, 360 }, { 640, 360 }, { 800, 360 } }) do
  local b = Classic.layout(size[1], size[2], true)
  assert(
    b.low.x >= 112 and b.low.x + b.low.w <= size[1] and b.low.w <= 472,
    "beside the order of turns, inside the view"
  )
  assert(b.info.y == b.low.h and b.order.y + 64 == size[2])
end

-- a square window has room for the whole upper panel under the battlefield
local sq = Classic.layout(480, 480, true)
assert(
  sq.mini
    and sq.info.columns == 1
    and sq.info.y >= sq.low.h
    and sq.info.y + 192 <= 480
    and sq.info.x >= 112
    and sq.info.x + 136 <= 480
)
assert(not Classic.layout(640, 360, true).mini)

-- for a finger: everything of the lower screen fits, and the team has a strip that leaves room for the button A
local function uneven(W, H, w, h) return ("%.2f %d %d"):format(View.whole(W, H, w, h, true)) end
assert(uneven(857, 362, 384, 232) == "1.56 549 232" and uneven(640, 360, 384, 232) == "1.55 412 232")
for _, size in ipairs({ { 384, 232 }, { 412, 232 }, { 549, 232 }, { 384, 288 } }) do
  local t = Classic.layout(size[1], size[2], true, true)
  assert(t.low.w >= 256 and t.low.h >= 192 and t.low.x >= 112 and t.low.x + t.low.w == size[1])
  assert(
    t.info.y == t.low.h
      and t.info.y + 40 <= size[2]
      and t.info.w >= 3 * 57
      and t.info.x == t.low.x
      and t.info.x + t.info.w <= size[1] - 98
  )
  assert(t.order.y + 64 <= math.min(t.low.h, size[2] - 80), "the cross of directions is below")
end
assert(not Classic.layout(480, 480, true, true).info.strip, "an upright phone has room for the whole panel")
-- an arrow of the list goes to the row behind the last one seen, past a title
local listed = { phase = "bag", bag = { sel = 3, rows = { {}, {}, {}, { title = "x" }, {} } } }
Classic.scroll(listed, 4)
assert(listed.bag.sel == 5)
Classic.scroll(listed, 4)
assert(listed.bag.sel == 3)

-- small views of the battlefields: the last panel that begins at or before the picture; two that begin together: the
-- later one
assert(
  Classic.head(dawn.heads, 0) == 1
    and Classic.head(dawn.heads, 11) == 4
    and Classic.head(dawn.heads, 12) == 6
    and Classic.head(dawn.heads, 75) == 32
)
assert(Classic.head(require("data.games.dwds.classic").heads, 68) == 27 and Classic.head(dawn.heads, nil) == 1)
print("battle parts ok")
