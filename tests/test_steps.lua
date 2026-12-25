-- How often wild ones come: the counter of the field, with the numbers of each game. No ROM needed.
package.loaded["src.core.view"] = package.loaded["src.core.view"] or { w = 640, h = 360 }
package.loaded["src.gfx"] = package.loaded["src.gfx"] or {}
require("tests.utf8stub")
love = love or {}
love.math = love.math or { random = math.random }
local App = require("src.app")
local Field = require("src.scenes.field")
-- Speaking: 8 px beside the box of a person and 5 px above or below it, not with the back to them; the first one in
-- order
do
  local f = setmetatable(
    { p = { x = 100, y = 100 }, face = "right", slots = { [2] = { x = 101, y = 100, w = 6, h = 10 } } },
    { __index = Field }
  )
  local function there(x, y, face, slot)
    f.slots[slot or 9], f.face = { x = x, y = y, w = 6, h = 10 }, face
    return f:facing()
  end
  assert(
    there(120, 110, "right") == 9
      and not there(121, 110, "right")
      and not there(120, 110, "left")
      and not there(120, 100, "up")
  )
  assert(there(100, 85, "up") == 9 and not there(100, 84, "up") and there(110, 85, "right") == 9)
  assert(there(105, 95, "up", 5) == 5)
  f.slots[5].hidden = true
  there(105, 95, "up")
  assert(f:facing() == 9)
  -- a door put there open and then shut has the box of the shut one: the player stands beside its frame (World DS,
  -- Training Peak)
  local function box(w, h) return { { ax = 8, ay = 56, bw = w, bh = h, frame = 0, ticks = 1 } } end
  f.face, f.slots =
    "right", { [5] = { x = 120, y = 116, w = 0, h = 1, sprite = { anims = { [0] = box(32, 16), [7] = box(1, 1) } } } }
  local turn = require("src.rom.fieldsprites").turn
  assert(not f:facing())
  turn(f.slots[5], 0)
  assert(f:facing() == 5)
  turn(f.slots[5], 7)
  assert(not f:facing())
end

local function walk(game) -- field steps until a battle, with 100 or 101 added each time
  App.content = { game = game }
  local rolled, random = 0, love.math.random
  love.math.random = function(a)
    rolled = rolled + 1
    return a
  end
  local f = setmetatable(
    { counter = 0, ticks = 0, group = function() return { step = { 100, 102 } } end, battle = function() end },
    { __index = Field }
  )
  local n = 1
  while not f:encounter() do
    n = n + 1
    assert(n < 2000)
  end
  love.math.random = random
  return n, rolled
end

local n, rolled = walk({})
assert(n == 501 and rolled == 17, n .. " " .. rolled) -- the first game: once a step, rolled every 30
n, rolled = walk(require("data.games.dawn.game"))
assert(n == 251 and rolled == 6, n .. " " .. rolled) -- Dawn and Dusk: twice a step, rolled every 100
assert(require("data.games.dusk.game").encounterSteps == 2)
do -- Lost Evolution: once a step, rolled every 100, and the battle is a script
  App.content = { game = require("data.games.lostevo.game") }
  local fired
  local f = setmetatable({
    counter = 0,
    ticks = 0,
    group = function() return { step = { 100, 101 }, script = 7 } end,
    events = {
      fire = function(_, k)
        fired = k
        return true
      end,
    },
  }, { __index = Field })
  local count = 1
  while not f:encounter() do
    count = count + 1
    assert(count < 2000)
  end
  assert(count == 501 and fired == 7 and f.counter == 0)
end
-- The team after loading: where the save says, then 20 pixels behind each other; without a place in the save where
-- there is room.
do
  App.state = { party = { { id = 1 }, { id = 1 }, { id = 1 } } }
  App.content = { species = { { walker = 7 } } }
  local function field(wall)
    return setmetatable({
      p = { x = 100, y = 100 },
      dir = 7,
      map = { blocked = wall, info = {} },
      slots = {},
      put = function(self, i, o) self.slots[i] = o end,
    }, { __index = Field })
  end
  local function at(f, i, x, y)
    local o = f.slots[i]
    assert(o.x == x and o.y == y, i .. ": " .. o.x .. "," .. o.y)
  end
  local free = function() return false end
  local f = field(free)
  f:regroup({ { 100, 80 }, { 100, 68 }, { 100, 68 } })
  at(f, 1, 100, 80)
  at(f, 2, 100, 68)
  at(f, 3, 100, 68)
  f:follow()
  at(f, 1, 100, 80)
  for _ = 1, 30 do
    f.p.x = f.p.x + 2
    f:follow()
  end
  at(f, 1, 140, 100)
  at(f, 2, 120, 100)
  at(f, 3, 100, 100)
  f = field(free)
  f:regroup({})
  assert(not f.slots[1], "nobody followed")
  f.map.info.team = true
  f:regroup({})
  at(f, 1, 100, 80) -- a save from when scenes lost the team
  f = field(free)
  f:regroup({ { 100, 100 } })
  at(f, 1, 100, 99) -- on one spot the player is in front
  f = field(function(_, y) return y < 90 end)
  f:regroup(nil)
  at(f, 1, 80, 100)
  at(f, 3, 40, 100)
  f = field(function() return true end)
  f:regroup(nil)
  at(f, 1, 100, 99)

  -- A scene brings the team to the player and leaves him elsewhere: it stays where it was sent as long as the scene
  -- plays, and follows again afterwards (World DS, Ogremon in the Data Forest)
  f = field(free)
  f:followers()
  local events = setmetatable({ field = f, moves = {}, routes = {} }, { __index = require("src.events") })
  f.events = events
  for i = 1, 3 do
    events:follow(i, 0)
  end
  f.p.x, f.p.y = 200, 50
  f:follow()
  at(f, 1, 100, 100)
  f:remember()
  assert(#App.state.behind == 3, "a save made now has the team")
  events.moves[3] = {}
  f:gather()
  assert(f.slots[3].away and not f.slots[1].away, "one is still on the way")
  events.moves[3] = nil
  f:gather()
  f:follow()
  for i = 1, 3 do
    at(f, i, 200, 49)
  end
  for _ = 1, 30 do
    f.p.x = f.p.x + 2
    f:follow()
  end
  at(f, 1, 240, 50)
  at(f, 3, 200, 50)
end

print("steps tests passed")
