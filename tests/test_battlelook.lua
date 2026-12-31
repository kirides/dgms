-- Where everybody stands in the modern battle screen and how large: luajit tests/test_battlelook.lua
package.path = "./?.lua;" .. package.path
love = love
  or {
    graphics = { getDPIScale = function() return 1 end },
    keyboard = {},
    system = { getOS = function() return "Windows" end },
    timer = {},
  }
local M, L, View = require("src.ui.battle.modern"), require("data.ui.battle"), require("src.core.view")
local App, G, Cast = require("src.app"), require("src.gfx"), require("src.ui.cast")

-- size: small ones twice, others pixel by pixel, smaller only for want of room
assert(M.box(40, 48, 96, 140, 130) == 96 and M.box(60, 70, 96, 140, 130) == 70, "whole pixels")
assert(M.box(120, 128, 96, 140, 130) == 128, "larger than the usual box, but there is room")
assert(M.box(280, 200, 96, 140, 200) == 140 and M.box(100, 260, 96, 140, 130) == 130, "made smaller")

-- the visible height of a walking sprite: a 2 x 4 picture with its feet at 4, empty above row 2
local Sprites = require("src.rom.fieldsprites")
local clear, dot = "\1\1\1\0", "\1\1\1\255"
local sp = { w = 2, h = 4, rgba = dot:rep(8) .. clear:rep(5) .. dot .. dot:rep(2) }
assert(Sprites.height(sp, { frame = 1, ay = 4 }) == 2 and Sprites.height(sp, { frame = 0, ay = 4 }) == 4)
assert(Sprites.height({ w = 1, h = 2, rgba = clear:rep(2) }, { frame = 0, ay = 2 }) == 2, "nothing to see")
-- where a bubble stands: as the file of the figure tells it, else at the upper right corner of what is seen
do
  local x, y = Sprites.corner({ corner = { 15, -28 } }, { bw = 12, bh = 10 })
  assert(x == 15 and y == -28, "not the box that blocks the way")
  x, y = Sprites.corner(sp, { frame = 0, ay = 4, bw = 12, bh = 1 })
  assert(x == 6 and y == -4)
  x, y = Sprites.corner(nil, nil)
  assert(x == 9 and y == -24)
end

-- a picture for several targets follows the line they stand on; on level ground nothing changes
assert(
  Cast.slope({ { 100, 50 }, { 200, 70 }, { 300, 90 } }, 50) == 10
    and Cast.slope({ { 100, 50 }, { 300, 90 } }, -400) == -20
)
assert(Cast.slope({ { 100, 50 }, { 300, 50 } }, 80) == 0 and Cast.slope({ { 100, 50 } }, 80) == 0)

-- everybody stays on the screen, the team left of and below the enemies, a large one in the middle of its places
local size = { [1] = { 60, 80 }, [2] = { 286, 214 } }
G.image = function(_, id)
  return {
    getWidth = function() return size[id][1] end,
    getHeight = function() return size[id][2] end,
    getDimensions = function() return size[id][1], size[id][2] end,
  }
end
App.content = { species = { [1] = {}, [2] = {} } }
for _, w in ipairs({ 480, 640, 840 }) do
  View.w, View.h = w, 360
  local b = { party = {}, enemies = {} }
  for i = 1, 5 do
    b.party[i], b.enemies[i] = { id = 1, place = i }, { id = 1, place = i, enemy = true }
  end
  M.layoutUnits(b)
  for i = 1, 5 do
    local p, e = b.party[i].pos, b.enemies[i].pos
    assert(p[1] < e[1] and p[2] > e[2] and e[1] < w - 44 and e[2] - 80 > 0 and p[2] < 316, "place " .. i .. " at " .. w)
  end
  assert(b.ahead[1] > 0 and b.ahead[2] < 0, "forward is up to the right")
  local boss = { id = 2, place = 2, enemy = true, parts = { [3] = {}, [4] = {} } }
  M.layoutUnits({ party = {}, enemies = { boss } })
  local scale = boss.box / 286
  assert(
    boss.pos[2] - 214 * scale >= 43.9 and boss.pos[2] <= 360 * L.lowest and scale > 0.7,
    "a boss below its bar at " .. w
  )
  assert(boss.pos[1] + 143 * scale <= w - 43, "and beside the turn order")
end

-- several large ones, in every number and at every width: beside each other, clear of the turn order and of the message
size[3], size[4], App.content.species[3], App.content.species[4] = { 144, 181 }, { 183, 133 }, {}, {}
for _, w in ipairs({ 480, 640, 840 }) do
  View.w = w
  for _, places in ipairs({ { 2, 4 }, { 1, 3, 5 }, { 1, 2, 3, 4 }, { 1, 2, 3, 4, 5 } }) do
    for _, ids in ipairs({ { 3, 3 }, { 4, 4 }, { 3, 4 }, { 1, 3 }, { 1, 1 } }) do
      local b, before = { party = {}, enemies = {} }, nil
      for i, place in ipairs(places) do
        b.enemies[i] = { id = ids[i % 2 + 1], place = place, enemy = true }
      end
      M.layoutUnits(b)
      for _, e in ipairs(b.enemies) do
        local sw, sh = size[e.id][1], size[e.id][2]
        local s, what = e.box / math.max(sw, sh), ("%d of %d at %d"):format(e.place, #places, w)
        local left, right, top = e.pos[1] - sw * s / 2, e.pos[1] + sw * s / 2, e.pos[2] - sh * s
        assert(left >= L.crowd.edge - 0.01 and right <= w - 43.9, "inside, " .. what)
        assert(top >= (left < 304 and L.crowd.message or L.crowd.top) - 0.01, "below the message, " .. what)
        assert(s >= L.crowd.least - 0.01 and M.stand(b, e) == e.pos[1], what)
        if before and before.id == e.id then assert(before.box == e.box, "alike, " .. what) end
        before = e
      end
    end
  end
end
-- those that fit stand where they always did, at their usual size
View.w = 640
do
  local b = { party = {}, enemies = { { id = 1, place = 2, enemy = true }, { id = 1, place = 4, enemy = true } } }
  M.layoutUnits(b)
  assert(
    b.enemies[1].box == M.box(60, 80, L.spriteSize, 999, 999)
      and math.abs(b.enemyLine.from[1] - L.enemyLine.from[1]) < 1e-9
  )
end
View.w = 840

-- enemies with a walking sprite show it if the player likes, and never one made of parts
local Settings = require("src.settings")
App.content.species[1].walker = 7
App.content.fieldSprite = function(id)
  return id == 7 and { w = 2, h = 4, rgba = dot:rep(8), anims = { [6] = { { frame = 0, ay = 4, ticks = 1 } } } } or nil
end
for _, on in ipairs({ true, false }) do
  Settings.smallEnemies = on
  local a, giant, plain =
    { id = 1, place = 1, enemy = true },
    { id = 1, place = 2, enemy = true, parts = { [3] = {} } },
    { id = 2, place = 5, enemy = true }
  M.layoutUnits({ party = {}, enemies = { a, giant, plain } })
  assert((a.box == nil) == on and giant.box and plain.box, "battle sprites")
  if on then assert(M.height(a) == 4 * L.walkerZoom, "the visible height") end
end

-- the only enemy of a story battle keeps its battle sprite then, if the player likes; without the others small, always
for _, c in ipairs({ { true, true, true }, { true, false, false }, { false, false, true } }) do
  Settings.smallEnemies, Settings.bossArt = c[1], c[2]
  local boss = { id = 1, place = 3, enemy = true, boss = true }
  M.layoutUnits({ party = {}, enemies = { boss } })
  assert((boss.box ~= nil) == c[3], "a single boss")
  assert(not boss.box or boss.box == M.box(60, 80, L.spriteSize, 999, 999) and boss.zoom == L.boss.zoom, "larger")
end
-- as large as there is room, in whole px of the screen where that still makes a difference, and never smaller
View.scale = 2
assert(M.bossZoom(100, 100, 1, 300, 300) == 1.5 and M.bossZoom(100, 154, 1, 300, 248) == 1.5)
assert(M.bossZoom(100, 180, 1, 300, 248) == 248 / 180, "whole px would be no larger than before")
assert(M.bossZoom(100, 100, 1, 90, 300) == 1)
View.scale = 1
Settings.smallEnemies, Settings.bossArt = true, true

-- what a skill will reach is shown with the empty places, and only while a target is chosen
do
  local a, b = { id = 1, place = 1, hp = 5, enemy = true }, { id = 1, place = 3, hp = 5, enemy = true }
  local s = {
    phase = "target",
    targets = { a, b },
    cursor = 1,
    enemies = { a, b },
    party = {},
    skill = { targets = 14, effects = {} },
  }
  local function list(t)
    local o = {}
    for i = 1, 5 do
      o[i] = t[i] and i or "-"
    end
    return table.concat(o)
  end
  local places, who = M.aimed(s)
  assert(list(places) == "12---" and who[a] and not who[b], list(places))
  s.cursor = 2
  places, who = M.aimed(s)
  assert(list(places) == "-234-" and who[b] and not who[a])
  s.skill = { targets = 31, all = true, effects = {} }
  places, who = M.aimed(s)
  assert(list(places) == "12345" and who[a] and who[b])
  s.protecting = true
  places, who = M.aimed(s)
  assert(list(places) == "--3--" and not who[a])
  s.protecting = nil
  b.parts = { [2] = { main = b, place = 2, enemy = true, hp = -1 } }
  s.skill, s.cursor = { targets = 8, effects = {} }, 2
  places, who = M.aimed(s)
  assert(list(places) == "-2---" and who[b], "a boss glows when only a part of it is hit")
  -- aimed at a part: only its place, all of the boss glows, the mark stands over that place, and a touch means the
  -- nearest part
  local part = b.parts[2]
  s.targets, s.cursor = { a, part, b }, 2
  s.skill = { targets = 4, effects = {} }
  places, who = M.aimed(s)
  assert(list(places) == "-2---" and who[b] and not who[part])
  M.layoutUnits(s)
  local px, py = M.stand(s, part)
  local bx = M.stand(s, b)
  assert(px < b.pos[1] and bx > b.pos[1] and M.stand(s, a) == a.pos[1])
  local pressed
  s.pressed = function() pressed = s.cursor end
  s.cursor = 1
  M.pointer(s, px, py - 20)
  assert(pressed == 2)
  M.pointer(s, bx, py - 20)
  assert(pressed == 3)
  s.phase = "command"
  assert(M.aimed(s) == nil)
end

-- a single giant grows, stays on the screen, and its parts are aimed at where they are seen
for _, w in ipairs({ 480, 640, 840 }) do
  View.w = w
  local giant = { id = 2, place = 3, enemy = true, boss = true, parts = { [2] = { enemy = true, place = 2 } } }
  giant.parts[2].main = giant
  local b = { party = {}, enemies = { giant } }
  M.layoutUnits(b)
  local scale = giant.box / 286 * giant.zoom
  assert(giant.zoom >= 1 and giant.pos[1] + 143 * scale <= w - 43 and giant.pos[2] <= 360 * L.boss.lowest)
  local px, py = M.stand(b, giant.parts[2])
  assert(math.abs(px - giant.pos[1]) < 143 * scale and py <= giant.pos[2])
  -- only the parts that are hit glow, up to the middle between two of them
  giant.parts[4] = { enemy = true, place = 4, main = giant }
  M.layoutUnits(b)
  local far = (M.stand(b, giant.parts[4]) - giant.pos[1]) / giant.zoom / 2
  local function parts(...)
    local places = {}
    for _, p in ipairs({ ... }) do
      places[p] = true
    end
    return M.hitParts(b, giant, places)
  end
  local function near(x, y) return x == y or math.abs(x - y) < 1e-6 end
  local mid, left, both = parts(3), parts(1, 2), parts(2, 4)
  assert(#mid == 1 and near(mid[1][1], -far) and near(mid[1][2], far), "the middle one")
  assert(#left == 1 and left[1][1] == -math.huge and near(left[1][2], -far), "the left one")
  assert(#both == 2 and near(both[1][2], -far) and near(both[2][1], far) and both[2][2] == math.huge, "both sides")
  assert(parts(2, 3, 4) == nil and M.hitParts(b, { enemy = true, place = 3 }, { [3] = true }) == nil, "all of it")
end

-- the team stands in front of a boss, however far down that one reaches
local boss, tamer, one = { enemy = true, pos = { 0, 288 } }, { tamer = true, pos = { 0, 290 } }, { pos = { 0, 200 } }
local order = { tamer, one, boss }
table.sort(order, M.behind)
assert(order[1] == boss and order[2] == one and order[3] == tamer, "the boss is behind")
-- the boxes of a skill stand like the places it reaches from its target on, the first one at the left
do
  local Combat, Skin, C = require("src.combat"), require("src.ui.skin"), require("data.ui.skin")
  local real, colour = love.graphics, nil
  local kept = { real.setColor, real.rectangle }
  real.setColor = function(c) colour = c end
  for _, targets in ipairs({ 4, 6, 12, 10, 14, 21, 31 }) do
    for _, all in ipairs({ false, true }) do
      local what, places = { targets = targets, all = all, effects = {} }, {}
      real.rectangle = function(_, x)
        if (x - 1) % 8 == 0 then
          places[(x - 1) / 8 + 1] = colour ~= C.range.off or nil
          assert(colour == C.range.off or colour == (all and C.range.all or C.range.on), "colour")
        end
      end
      Skin.range(what, 0, 0)
      local covers = Combat.covers(what, { place = 3 })
      for i = 1, 5 do
        assert((places[i] or false) == (covers[i] and true or false), "place " .. i .. " of " .. targets)
      end
    end
  end
  real.setColor, real.rectangle = kept[1], kept[2]
end

-- the sign of an element: nothing in the demo, which has no pictures, and for elements without one
do
  local Badges, kept, frame, drawn = require("src.ui.badges"), App.content, G.frame, 0
  G.frame = function() drawn = drawn + 1 end
  App.content = { game = { classic = { elements = { 166 } } } }
  Badges.element(1, 0, 0)
  App.content.menuSprite = function(n) return n == 166 and { h = 17 } or error("no picture " .. n) end
  Badges.element(0, 0, 0)
  assert(drawn == 0, "no sign")
  Badges.element(1, 0, 0)
  assert(drawn == 1, "a sign")
  App.content, G.frame = kept, frame
end

-- the number behind "Effect": only what does damage has one
do
  local power = require("src.combat").power
  assert(power({ kind = 0, effects = { { type = 1, value = 15 } } }) == 15)
  assert(
    power({ kind = 2, effects = { { type = 16, value = 700 } } }) == nil and power({ kind = 0, effects = {} }) == nil
  )
end

print("battle look tests passed")
