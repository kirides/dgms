-- The scenes on the farm with an invented script: luajit tests/test_farmstage.lua
package.path = "./?.lua;" .. package.path
love = {
  graphics = {},
  math = { random = function(a, b) return b or a and 1 or 0.5 end },
  window = { getFullscreen = function() return false end },
  filesystem = { write = function() end, getInfo = function() end },
  keyboard = {},
  timer = {},
}
package.loaded["src.ui.layers"] = { prepare = function(m) return m end }
package.loaded["src.scenes.field"] = { direction = function(dx) return dx < 0 and 5 or 2 end }
package.loaded["src.sound"] = { effect = function() end, music = function() end }
require("tests.utf8stub")
local Bytes = require("src.rom.bytes")
local App, Script, Map = require("src.app"), require("src.rom.farmscript"), require("src.rom.mapscript")
local ops = require("data.games.dwds.scriptops")
local function w(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    v = v % 65536
    o[#o + 1] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(o)
end

-- 0: comes from the lower right to the goods. 1: says something, a picture falls in beside it, and what follows depends
-- on the outcome
local walk = w(
  0x24,
  0x8005,
  0,
  0,
  4,
  0,
  0,
  4,
  0x7A,
  4,
  0x44,
  4,
  1,
  0x8001,
  0x8002,
  -1,
  0x80,
  4,
  1,
  30,
  0,
  -1,
  0x4A,
  0x8003,
  0x78,
  4,
  0x80,
  4,
  1,
  -20,
  0,
  1,
  0x46,
  4,
  0x18
)
local kid = w(0xB7, 7, 0x8001, 50, 2, 0, 0, 0xBD, 3, 0xBC, 0, -10, 0, 0, 0x305, 0x05, -1, 0xB7, 99, 0, 0, 0, 0, 0, 0x18)
local use = w(
  0xF3,
  0x8005,
  4,
  0xEF,
  12,
  0x8005,
  0xAA,
  0xC6,
  4,
  1,
  0x8003,
  0,
  -8,
  1,
  0x46,
  4,
  0xDE,
  4,
  0x421,
  0x93,
  200,
  0,
  0,
  0x94,
  0,
  0x16,
  6,
  5,
  1,
  0x72,
  4,
  3,
  0x05,
  2,
  0x84,
  4,
  0x18
)
-- the letters: a script of their own for each, which ends with the one that started it
local letters = w(0x93, 300, 0, 0, 0xF5, 0, 0, 44, 0xF7, 0, 0, 20, 0x05, 9, 0x18)
local code = Bytes.new(
  walk .. ("\0"):rep(100 - #walk) .. use .. ("\0"):rep(100 - #use) .. letters .. ("\0"):rep(100 - #letters) .. kid
)
local starts = { [0] = 0, [1] = 100 }
local maps = {
  play = function(n, state, host, more)
    local env = {
      code = code,
      ops = ops,
      start = starts[n],
      flags = {},
      vars = {},
      items = {},
      host = host,
      text = function(file, id) return "file " .. file .. " text " .. id .. "\n" end,
    }
    for k, v in pairs(more) do
      env[k] = v
    end
    return Map.new(env)
  end,
}
local level = { sprites = { 40, 41 } }
local farm = {
  types = { [0] = { picture = { 7 } } },
  goods = { [3] = { name = "Weights", levels = { level } }, [87] = { name = "Find", levels = { { sprites = {} } } } },
  maps = { [7] = { digimon = { { 1, 1 } }, goods = { { 9, 9 }, { 200, 120 } }, other = { 60, 70 } } },
  scenes = { speech = 26, use = { [3] = { 1, 2 }, [87] = { 1, 1 } }, walk = { [0] = { { 0, 5 }, { 6, 0 } } } },
}
farm.scene = Script.scenes(maps, farm)
local pictures = {}
App.content = {
  farm = farm,
  species = {},
  game = { maps = {} },
  menuSprite = function(id)
    pictures[#pictures + 1] = id
    return { anims = {} }
  end,
}
local m = { id = 1, name = "Agumon", personality = 2, farm = 1 }
App.state =
  { farms = { { type = 0, picture = 1 } }, farm = { m }, goods = { { kind = 3, level = 1, farm = 1, place = 2 } } }
local Stage = require("src.ui.farmstage")

local a, b = Script.numbers(farm.scenes, { good = 3 }, 0, 2)
assert(a == 0 and b == 1, "the side it is walked to")
assert(Script.numbers(farm.scenes, { good = 5 }, 0, 2) == nil)
local function play(kind, done)
  local s = Stage.new(
    { m = m, good = kind, level = 1, done = done, changes = {} },
    1,
    { w = 256, h = 192, layers = {} },
    farm.maps[7]
  )
  local seen, k = { at = {} }, 0
  while s:step() do
    k = k + 1
    assert(k < 1000, "it ends")
    local o = s.field.slots[4]
    seen.first = seen.first or o and o.x
    if o then
      seen.x, seen.y, seen.image, seen.dir = o.x, o.y, o.image, o.dir
    end
    if s.text then
      seen.text, seen.x0 = s.text, o.x
    end
    seen.glow = seen.glow or o and o.glow
    if #s.effects > 0 then
      seen.most, seen.px, seen.anim = math.max(seen.most or 0, #s.effects), s.effects[1].x, s.effects[1].anim
    end
  end
  return s, seen, k
end
local s, seen, k = play(3, true)
assert(seen.first <= 230 and seen.x0 == 210 and seen.dir == 5, "from the path to the goods")
assert(seen.text.text == "file 28 text 12" and seen.text.name == "Agumon", "in the words of its personality")
assert(seen.x == 200 and seen.y == 112 and seen.glow.by[1] == 1 and seen.glow.by[3] == 1)
assert(seen.image == 3 and not s.field.slots[4], "it went well, then it is gone")
assert(seen.most == 1 and seen.px == 64 and seen.anim == 3, "a letter lands, one only: a wait of -1 has no end")
assert(#s.effects == 0, "no letter is left")
local _, bad = play(3, false)
assert(bad.image == nil and bad.x == 200)
s, seen = play(87, true)
assert(seen.x == 60 and seen.y == 62 and s:look() == 60, "what needs no goods has its own place")
farm.scene = nil
assert(Stage.new({ m = m, good = 3 }, 1, {}, farm.maps[7]) == nil)
print("farm stage tests passed")
