-- The mod "roaming" with a made-up place, and what a surprise does to the turns: luajit tests/test_roaming.lua
package.path = "./?.lua;" .. package.path
local Mods, Walk, Sprites = require("src.mods"), require("src.walk"), require("src.rom.fieldsprites")
local mod = require("data.mods.roaming.mod")
local U = require("data.ui.field")
local DIRS = Sprites.DIRS
Mods.all = { mod }
math.randomseed(3)

-- who fights is drawn by the battle; here it is always these four
package.loaded["src.scenes.battle"] = {
  enemies = function()
    return {
      { id = 1, level = 5, stats = { hp = 50 } },
      { id = 2, level = 9, stats = { hp = 40 } },
      { id = 3, level = 3, stats = { hp = 90 } },
      { id = 4, level = 20, stats = { hp = 90 } }, -- has no figure for the map
    }
  end,
}
local content = { game = { id = "dwds" }, species = { { walker = 11 }, { walker = 12 }, { walker = 13 }, {} } }
local group = { step = { 1, 2 }, slots = { { rate = 1, members = { 1, 2, 3, 4 } } } }
local function apply(on, shown)
  Mods.values = { roaming = on, ["roaming.shown"] = shown }
  Mods.undo(content)
  Mods.apply(content)
  assert(not content.modError, content.modError)
end

-- 800 x 640 px, a wall around it, and one from top to bottom at x = 560 to 575: nobody gets behind that
local function place(more)
  local f = { index = 1, triggers = {}, objects = {}, slots = {}, dir = DIRS.down, p = { x = 100, y = 100 } }
  f.events = { emotes = {}, moves = {}, dark = 0, busy = false }
  f.map = { w = 800, h = 640 }
  f.map.blocked = function(x, y)
    return x < 8 or y < 8 or x >= 792 or y >= 632 or x >= 560 and x < 576 or more and more(x, y) or false
  end
  function f.group() return group end
  function f.frame() return 288, 216, 1 end
  function f.camera(self) return self.p.x - 144, self.p.y - 108 end
  function f.walls() return f.map.blocked end
  function f.direction(dx, dy)
    local ax, ay = math.abs(dx), math.abs(dy)
    local x, y = ax > 0.4 * ay and dx or 0, ay > 0.4 * ax and dy or 0
    local name = (y < 0 and "up" or y > 0 and "down" or "") .. (x < 0 and "left" or x > 0 and "right" or "")
    return DIRS[name]
  end
  function f.put(self, _, o)
    o.w, o.h = 8, 12
    self.objects[#self.objects + 1] = o
  end
  function f.meet(self, met)
    self.met = met
    return true
  end
  return f
end
local state = { party = { {} } }
local function tick(f) return Mods.tell(content, "tick", state, content, f) end

apply(false)
assert(not Mods.tell(content, "seen", state, content, place()), "off: they come by chance")

-- they appear where the player can go, away from him and from each other, and not in exits
apply(true)
assert(Mods.tell(content, "seen", state, content, place()))
local f = place()
f.triggers[1] = { x1 = 0, y1 = 40, x2 = 99, y2 = 79, dirs = {} }
f.p.x = 40
for _ = 1, 60 do
  tick(f)
end
local s = f.roaming
assert(#s.list == mod.most and #f.objects == mod.most, #s.list)
for i, r in ipairs(s.list) do
  assert(r.o.x < 560 and r.o.y <= 320 and r.o.sprite == 12, "the strongest that can be seen")
  assert(Walk.corners(f.map.blocked, r.o.x, r.o.y, U.body) == 0)
  for k = 1, i - 1 do
    assert(math.abs(r.o.x - s.list[k].o.x) + math.abs(r.o.y - s.list[k].o.y) > 40)
  end
end
-- they stroll about, never through a wall
local from, moved = {}, 0
for i, r in ipairs(s.list) do
  from[i] = r.o.x
end
f.p.x, f.p.y = 300, 200
s.calm = 1e9
for _ = 1, 900 do
  tick(f)
  for _, r in ipairs(s.list) do
    assert(Walk.corners(f.map.blocked, math.floor(r.o.x), math.floor(r.o.y), U.body) == 0)
  end
end
for i, r in ipairs(s.list) do
  moved = moved + (r.o.x ~= from[i] and 1 or 0)
end
assert(moved >= 4)
-- a scene has led the player to the other side of the wall: it is a place for them now
f.p.x = 700
for _ = 1, 60 do
  tick(f)
end
assert(s.cells[10 * 100 + 80])
for _, want in ipairs({ { "weakest", { [13] = true } }, { "random", { [11] = true, [12] = true, [13] = true } } }) do
  apply(true, want[1])
  local g = place()
  for _ = 1, 60 do
    tick(g)
  end
  assert(#g.objects > 0)
  for _, o in ipairs(g.objects) do
    assert(want[2][o.sprite], want[1])
  end
end
apply(true)

-- another one comes for one that is gone, also where the picture shows the whole place
for _, shown in ipairs({ false, true }) do
  local g = place()
  if shown then
    function g.frame() return 9999, 9999, 1 end
    function g.camera() return -100, -100 end
  end
  for _ = 1, 60 do
    tick(g)
  end
  local r = table.remove(g.roaming.list)
  for i, o in ipairs(g.objects) do
    if o == r.o then table.remove(g.objects, i) end
  end
  g.roaming.calm = 1e9
  local function wait(n)
    for i = 1, n do
      tick(g)
      if #g.roaming.list == mod.most then return i end
    end
  end
  assert(not wait(mod.back[1] - 60), "not at once")
  assert(wait(mod.back[2] + 60 * (2 * mod.patient + 2)), shown)
end

-- One of them at x, y that looks into a direction, and the player
local function pair(dir, x, y, px, py, more)
  local g = place(more)
  g.p.x, g.p.y = px, py
  tick(g)
  local t = g.roaming
  t.tries, t.wait, t.calm = 1e9, 1e9, 0
  local o = { x = x, y = y, dir = dir, w = 8, h = 12 }
  local looks = {
    [DIRS.right] = { 1, 0 },
    [DIRS.left] = { -1, 0 },
    [DIRS.up] = { 0, -1 },
    [DIRS.down] = { 0, 1 },
  }
  local r = { o = o, look = looks[dir], group = group, enemies = {}, state = "rest", t = 1e9 }
  g.objects[1], t.list = o, { r }
  return g, r
end

-- what they notice: ahead of them in a cone, up to that far, and not through a wall
local function notices(...)
  local g, r = pair(...)
  tick(g)
  return r.state == "startled" and g.events.emotes[r.o] ~= nil and g.events.emotes[r.o].n == 0
end
assert(notices(DIRS.right, 200, 200, 290, 200))
assert(notices(DIRS.right, 200, 200, 250, 240) and notices(DIRS.right, 200, 200, 250, 160))
assert(not notices(DIRS.right, 200, 200, 300, 200), "too far")
assert(not notices(DIRS.right, 200, 200, 150, 200) and not notices(DIRS.right, 200, 200, 210, 240), "beside, behind")
assert(not notices(DIRS.right, 200, 200, 290, 200, function(x) return x >= 240 and x < 250 end), "a wall")

-- after the "!" it follows for five seconds; whoever walks away in any direction is not caught
for _, d in ipairs({ { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 2, 1 }, { 2, -1 }, { -2, 1 }, { -2, -1 } }) do
  local look = d[1] > 0 and DIRS.right or d[1] < 0 and DIRS.left or d[2] > 0 and DIRS.down or DIRS.up
  local g, r = pair(look, 400, 300, 400 + d[1] * 15, 300 + d[2] * 15)
  g.map.blocked = function() return false end
  tick(g)
  assert(r.state == "startled")
  local steps, last = 0, nil
  while r.state ~= "rest" do
    if r.state == "chase" then
      steps = steps + 1
      g.p.x, g.p.y = g.p.x + d[1], g.p.y + d[2]
    end
    assert(not tick(g), "caught")
    local far = math.max(math.abs(g.p.x - r.o.x), math.abs(g.p.y - r.o.y))
    if steps > 1 and r.state == "chase" then assert(far > last and far < last + 0.5, "just a bit slower") end
    last = far
  end
  assert(steps >= mod.chase - 1 and steps <= mod.chase + 1 and r.calm > 0, steps)
end
-- one who stays is caught, and it is no surprise from the front
local g, r = pair(DIRS.right, 200, 200, 280, 200)
g.dir = DIRS.left
local n = 0
while not tick(g) do
  n = n + 1
  assert(n < 200)
end
assert(g.met.group == group and g.met.enemies == r.enemies and g.met.first == nil)
assert(#g.objects == 0 and #g.roaming.list == 0 and g.roaming.calm > 0, "it is gone, and the others wait")

-- from behind: them, and the player
local function meets(dir, x, own)
  local at = pair(dir, x, 200, 200, 200)
  at.dir = own
  assert(tick(at) == true)
  return at.met.first
end
-- the first notices nobody yet, but walks: one that strolls into his back counts, too
assert(meets(DIRS.right, 190, DIRS.right) == "enemies" and meets(DIRS.left, 210, DIRS.left) == "enemies")
assert(meets(DIRS.right, 210, DIRS.right) == "team" and meets(DIRS.left, 190, DIRS.left) == "team")
assert(meets(DIRS.right, 190, DIRS.left) == nil and meets(DIRS.right, 190, DIRS.up) == nil, "from the front, the side")
assert(meets(DIRS.left, 190, DIRS.right) == nil, "back to back")

-- with a Repel they keep away and touch nobody
g, r = pair(DIRS.right, 200, 200, 230, 200)
g.calm = true
for _ = 1, 60 do
  assert(not tick(g))
end
assert(r.o.x < 170 and next(g.events.emotes) == nil)
g, r = pair(DIRS.right, 195, 200, 200, 200)
g.calm = true
assert(not tick(g))

-- while somebody talks they stand still; in a scene that moves the player they are out of the way until it is over
g, r = pair(DIRS.right, 200, 200, 400, 200)
g.events.busy = true
tick(g)
assert(not r.o.hidden)
g.events.moves[0] = {}
tick(g)
g.events.moves[0] = nil
tick(g)
assert(r.o.hidden)
g.events.busy = false
tick(g)
assert(not r.o.hidden)

-- a world of several places: they go on where they are when the player crosses over
g, r = pair(DIRS.right, 300, 200, 400, 210)
g.world = { blocked = g.map.blocked, shift = function() return -100, 50 end }
g.roaming.world, g.objects, g.index, g.map = g.world, {}, 2, { w = 800, h = 640 }
g.p.x, g.p.y = 300, 260
tick(g)
assert(g.roaming.list[1] == r and g.objects[1] == r.o and r.o.x == 200 and r.o.y == 250)

-- The turns -------------------------------------------------------------------------------------------------------------

local function fighter(name, spd, enemy, hp)
  return { id = 0, name = name, hp = hp or 10, level = 5, enemy = enemy, stats = { spd = spd, hp = 10 }, mods = {} }
end
local function order(law, units, count)
  local out, seen = {}, {}
  for i, m in ipairs(law.preview(units, count)) do
    seen[i] = m.name
  end
  for i = 1, count do
    out[i] = law.next(units).name
  end
  assert(table.concat(out, " ") == table.concat(seen, " "), "what is shown is what happens")
  return table.concat(out, " ")
end
local some = { game = {}, species = { [0] = {} }, traits = {} }
for _, name in ipairs({ "src.combat", "src.lecombat" }) do
  local Law = require(name)
  local function units(team, enemies, first)
    local list = {
      fighter("a", team),
      fighter("b", team - 10),
      fighter("down", 200, nil, 0),
      fighter("x", enemies, true),
      fighter("y", enemies - 10, true),
    }
    Law.begin(some, list)
    if first ~= nil then Law.surprise(list, first) end
    return list
  end
  assert(order(Law, units(100, 40), 2) == "a b", name)
  assert(order(Law, units(100, 40, true), 4) == "x y a b", name)
  assert(order(Law, units(100, 40, false), 2) == "a b", name)
  assert(order(Law, units(40, 100, false), 4) == "a b x y", name)
  assert(order(Law, units(40, 100), 2) == "x y", name)
end
-- from the second round on the speed counts again
local Law = require("src.lecombat")
local list = { fighter("a", 100), fighter("x", 40, true) }
Law.begin(some, list)
Law.surprise(list, true)
assert(order(Law, list, 4) == "x a a x")
print("roaming ok")
