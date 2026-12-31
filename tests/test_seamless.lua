-- The mod "seamless" without a ROM: the data files, and a world of two made-up places: luajit tests/test_seamless.lua
package.path = "./?.lua;" .. package.path

-- The files -----------------------------------------------------------------------------------------------------------
local mod = require("data.mods.seamless.mod")
local plan = require("data.mods.seamless.plan")
for _, id in ipairs(mod.game) do
  local regions = require("data.mods.seamless." .. id)
  assert(#regions == #plan[id], id)
  for i, r in ipairs(regions) do
    local cw, ch, at, seen = r.w / 8, r.h / 8, {}, {}
    assert(r.id == plan[id][i].id and cw % 1 == 0 and ch % 1 == 0 and #r.open % 4 == 0, r.id)
    for _, p in ipairs(r.places) do
      at[p.place] = p
    end
    for _, place in ipairs(plan[id][i].places) do
      assert(at[place], "a place is missing: " .. place)
    end
    for _, p in ipairs(r.places) do
      assert(#p.parts % 6 == 0 and #p.parts > 0, p.place)
      for _, to in pairs(p.joins) do
        local back = false
        for _, there in pairs(at[to].joins) do
          back = back or there == p.place
        end
        assert(back, p.place .. " has a way to " .. to .. ", but there is none back")
      end
      for n = 1, #p.parts, 6 do
        local x, y, w, h, sx, sy = unpack(p.parts, n, n + 5)
        assert(x >= 0 and y >= 0 and w > 0 and h > 0 and sx >= 0 and sy >= 0 and x + w <= cw and y + h <= ch, p.place)
        for cy = y, y + h - 1 do
          for cx = x, x + w - 1 do
            local cell = cy * cw + cx
            assert(not seen[cell], "drawn twice")
            seen[cell] = true
          end
        end
      end
    end
  end
end

-- A world ---------------------------------------------------------------------------------------------------------------
-- 1 and 2 are 80 x 40 px and overlap by 20 px. One can walk between y 10 and 30, but not at the outer edges.
local freed, batches = 0, 0
local function place(index, exits, triggers)
  return {
    w = 80,
    h = 40,
    layers = { { w = 80, h = 40, image = "picture " .. index } },
    info = { index = index, exits = exits, triggers = triggers },
    blocked = function(x, y) return x < 4 or x >= 76 or y < 10 or y >= 30 end,
  }
end
local maps = {
  place(1, { [2] = { map = 2, trigger = 0 } }, { [2] = { x1 = 9, x2 = 9, y1 = 1, y2 = 3 } }),
  place(2, { [0] = { map = 1, trigger = 2 } }, { [0] = { x1 = 0, x2 = 0, y1 = 1, y2 = 3 } }),
}
package.loaded["src.places"] = {
  make = function(_, i) return maps[i] end,
  free = function() freed = freed + 1 end,
}
package.loaded["src.ui.layers"] = { below = function() return true end, turn = function() end }
love = love or {}
love.graphics = {
  newSpriteBatch = function(_, n)
    batches = batches + 1
    return { add = function() n = n - 1 end, release = function() batches = batches - 1 end }
  end,
  newQuad = function() return { setViewport = function() end } end,
}
local S = require("src.seamless")
local region = {
  id = "test",
  w = 144,
  h = 40,
  arrows = { 7 },
  open = { 0, 2, 1, 1 },
  places = {
    { place = 1, x = 0, y = 0, joins = { [2] = 2 }, parts = { 0, 0, 9, 5, 0, 0 } },
    { place = 2, x = 60, y = 0, joins = { [0] = 1 }, parts = { 9, 0, 9, 5, 1, 0 } },
  },
}
local content = { seamless = { region } }
assert(S.region(content, 2) == region and not S.region(content, 3) and not S.region({}, 1))

local w = S.enter(content, region, 1)
assert(w.map == maps[1] and batches == 2 and #w:layers() == 2)
assert(not w.blocked(50, 20) and maps[1].blocked(78, 20) and not w.blocked(78, 20), "the wall at the edge is gone")
assert(w.blocked(78, 5) and w.blocked(140, 20), "other walls stay")
assert(not w.blocked(1, 20) and w.blocked(1, 27), "ground that was opened")

-- opened ground that runs across, 2 cells to the side for each one down: its edges are lines, not steps
local open = { open = {}, region = { w = 40 } }
for y = 0, 9 do
  for x = 2 * y + 4, 2 * y + 8 do
    open.open[y * 40 + x] = true
  end
end
for y = 16, 55 do
  local from, to = nil, nil
  for x = 0, 319 do
    if w.opened(open, x, y) then
      from, to = from or x, x
    end
  end
  assert(math.abs(from - 2 * y - 16) <= 2 and math.abs(to - 2 * y - 72) <= 2, y .. ": " .. from .. " to " .. to)
end
assert(not w.opened(open, 0, 20) and not w.opened(open, 300, 20))
assert(w:join(2) == 2 and not w:join(5))
assert(not w:free(2, 61, 20) and w:free(2, 66, 20))
local to, k = w:other(78, 20)
assert(to == 2 and k == 2 and not w:other(50, 20) and not w:other(78, 5))
assert(w:arrow(1, { sprite = 7, x = 70, y = 20 }) and not w:arrow(1, { sprite = 8, x = 70, y = 20 }))

-- walking on: the same spot in px of the other place
local dx, dy = w:shift(1, 2)
assert(dx == -60 and dy == 0)
local v = S.enter(content, region, 2)
assert(v == w and batches == 2, "nothing is made again")
local x, y, bw, bh = v:bounds()
assert(x == -60 and y == 0 and bw == 144 and bh == 40)
assert(not v.blocked(78 + dx, 20) and not v.blocked(1 + dx, 20) and v:layers()[1][2] == -60)

-- a way the story still keeps closed has its walls again
v.shut[1] = true
assert(v.blocked(2, 20) and not v:other(2, 20))

S.leave()
assert(batches == 0 and freed == 2)

-- Places that lie apart: a way from the exit of the one to where one arrives in the other, and nothing beside it
region = { id = "apart", w = 260, h = 60, arrows = {}, open = {}, places = {} }
region.places[1] = { place = 1, x = 0, y = 0, joins = { [2] = 2 }, parts = {} }
region.places[2] = { place = 2, x = 120, y = 0, joins = { [0] = 1 }, parts = {} }
w = S.enter(content, region, 1)
assert(w.blocked(100, 20))
w:path(w.at[1], 70, 20, w.at[2], 126, 20)
for px = 20, 180 do
  assert(not w.blocked(px, 20), px)
end
assert(w.blocked(100, 50), "nothing beside it")
w.shut[2] = true
assert(w.blocked(100, 20), "closed with its place")
S.leave()

-- In 3D the places lie where the landscape has them. 3 lies on the edge of 2 and no exit joins them, but one leads there from 1
region = { id = "land", land = {}, w = 260, h = 60, arrows = {}, open = {}, places = {} }
region.places[1] = { place = 1, x = 0, y = 0, joins = { [2] = 2 }, parts = {} }
region.places[2] = { place = 2, x = 60, y = 0, joins = {}, parts = {} }
region.places[3] = { place = 3, x = 120, y = 0, joins = {}, parts = {} }
maps[3] = place(3, {}, {})
package.loaded["src.places"].load = function(_, i) return maps[i] end
content.maps = { load = function(i) return maps[i] end, arrival = function() end }
w = S.enter(content, region, 2)
assert(not w.blocked(2, 20), "the exit of the other side counts, too")
assert(not w.blocked(70, 20) and w.blocked(78, 20), "no way over to a place that no exit joins")
w = S.enter(content, region, 1)
assert(not w.blocked(78, 20) and w.blocked(178, 20))
S.leave()
print("ok")
