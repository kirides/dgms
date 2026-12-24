-- The credits, without a ROM: luajit tests/test_credits.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = love or { graphics = {}, math = { random = math.random }, filesystem = {}, timer = {} }
local App, Scenes, Sound = require("src.app"), require("src.core.scenes"), require("src.sound")
local Credits = require("src.scenes.credits")
local heard, music, popped = {}, nil, 0
Sound.music = function(n) music = n end
Sound.effect = function(n) heard[#heard + 1] = n end
Sound.playing = function() return music end
Scenes.pop = function() popped = popped + 1 end
local function steps(s, n)
  for _ = 1, n do
    s:tick()
  end
end
local before = { App.content, App.state }

-- World DS: each page comes, stays and goes; the last one stays until a button is pressed
App.content = { game = { credits = { pages = { 7, 8, 9 }, tune = 29, fade = 100, stay = 90, pause = 60, dark = 16 } } }
music = 5
local ended = 0
local s = Credits.new(function() ended = ended + 1 end)
s:enter()
assert(music == 29)
steps(s, 15 + 100)
assert(s.page == 1 and s:strength() >= 0.99, "all there after 100 steps")
steps(s, 90 + 50)
assert(math.abs(s:strength() - 0.5) < 0.02, "half gone")
steps(s, 50 + 61)
assert(s.page == 2 and s.ticks <= 1, "350 steps a page")
s:pressed("primary")
assert(s.page == 2 and not s.gone, "nothing to confirm yet")
s:pressed("secondary")
assert(s.page == 3 and not s.over)
steps(s, 1000)
assert(s.page == 3 and s.over and s:strength() == 1 and ended == 0, "the last one stays")
s:pressed("primary")
steps(s, 40)
assert(ended == 1 and popped == 1 and music == 5, "once, and the tune of the place is back")

-- Dawn: the player in front, the own Digimon behind him again and again
App.content = {
  species = { { walker = 11 }, { walker = 12 } },
  game = {
    maps = { hero = { girlFlag = 1, boy = 2, girl = 3 } },
    credits = {
      pages = { 0, 2 },
      tune = 30,
      dark = 16,
      parade = {
        count = 9,
        apart = 32,
        most = 40,
        boy = 6,
        girl = 7,
        lead = { walk = 13, cheer = 16 },
        walk = 15,
        cheer = 16,
        cheering = 60,
        fin = 27,
      },
    },
  },
}
App.state = {
  flags = { [1] = true },
  party = { { id = 1, name = "A" } },
  reserve = { { id = 2, name = "B", egg = {} } },
  farm = { { id = 1, name = "C" } },
}
s = Credits.new()
assert(s.row[1].sprite == 7 and s.row[1].walk == 13 and #s.row == 9)
assert(
  s.row[2].name == "A" and s.row[3].name == "B" and s.row[3].walk == 0 and s.row[4].name == "C" and s.row[5].name == "A"
)
steps(s, 15 + 545)
assert(s.page == 2 and s.row[2].name == "C", "the last of nine is out after 544 steps")
assert(#heard == 0)
steps(s, 600)
assert(s.over and #heard == 1 and heard[1] == 27)
App.content, App.state = before[1], before[2]
print("credits tests passed")
