-- Who walks behind the player when the team has changed in a battle or in the Digivice: luajit tests/test_followers.lua
package.path = "./?.lua;" .. package.path
package.loaded["src.core.view"] = package.loaded["src.core.view"] or { w = 640, h = 360 }
package.loaded["src.gfx"] = package.loaded["src.gfx"] or {}
require("tests.utf8stub")
love = love or {}
love.math = love.math or { random = math.random }
local App, Field = require("src.app"), require("src.scenes.field")
local sheets, species = {}, {}
for i = 1, 5 do
  sheets[i * 10] = { anims = { [0] = { { ax = 8, ay = 16, bw = 16, bh = 16, frame = 0, ticks = 1 } } } }
  species[i] = { walker = i * 10 }
end
App.content = { species = species, fieldSprite = function(id) return sheets[id] end }
local function team(...)
  App.state = { party = {} }
  for i, id in ipairs({ ... }) do
    App.state.party[i] = { id = id }
  end
end
local f = setmetatable({ p = { x = 50, y = 60 }, dir = 3, slots = {}, objects = {} }, { __index = Field })
local function line()
  local out = {}
  for i = 1, 3 do
    local o = f.slots[i]
    out[i] = o and o.sprite == sheets[o.walker] and o.walker / 10 or o and "?" or "-"
  end
  return table.concat(out)
end

team(1, 2, 3)
f:relieve()
assert(line() == "---", "nobody comes where nobody followed")
f:followers()
assert(line() == "123" and #f.objects == 3)
for i = 1, 3 do
  f.slots[i].x, f.slots[i].y, f.slots[i].dir = 50 - i * 10, 60, 1
end
local first, trail = f.slots[1], f.trail
team(1, 2, 4)
f:relieve()
local o = f.slots[3]
assert(line() == "124" and #f.objects == 3 and f.slots[1] == first and f.trail == trail)
assert(o.x == 20 and o.y == 60 and o.dir == 1 and o.behind and not o.block, "in the place of the one before")
team(5, 1)
f:relieve()
assert(line() == "51-" and #f.objects == 2)
team(5, 1, 2)
f.slots[2].away, f.slots[2].hidden = true, true
f:relieve()
o = f.slots[3]
assert(line() == "512" and o.behind and o.away and o.hidden, "at the end of the line")
f:put(2, { sprite = 30, x = 1, y = 1 }) -- somebody of a scene
team(1, 3, 4)
f:relieve()
assert(f.slots[2].sprite == sheets[30] and not f.slots[2].behind and f.slots[3].walker == 20)
print("follower tests passed")
