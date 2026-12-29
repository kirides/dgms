-- Joins places of a game to one world for the mod "Seamless World": writes data/mods/seamless/<game>.lua out of a ROM.
--   luajit tools/seamless.lua ROM > data/mods/seamless/dwds.lua
-- Which places: data/mods/seamless/plan.lua. What it writes are only numbers: where each place lies, and from which spot
-- of which picture of the player's ROM every part of the world is taken.
--
-- How it works, all of it in cells of 8 x 8 px, the tiles of the pictures:
--   1. Neighbours were drawn as one landscape: past an exit, a picture goes on with the edge of the next one. The shift at
--      which most px around the exit are the same is where the neighbour lies (M.register).
--   2. The ground one can walk on always shows its own place. Between two of them the cut goes where both pictures differ
--      least: a minimum cut, as in "Graphcut Textures" (Kwatra et al. 2003).
--   3. Exits have a strip of light in a colour that is nowhere else. It is cut out.
--   4. Such holes, and the corners where no picture reaches, become bridges: pieces of the same pictures that fit best to
--      what is around them, cut in as in 2.
package.path = "./?.lua;" .. package.path
local ffi = require("ffi")
local bit = require("bit")
local band, rshift, abs, floor, min, max = bit.band, bit.rshift, math.abs, math.floor, math.min, math.max

local CELL = 8
local SEARCH = 128 -- px around the place where exit and entrance lie on each other
local AROUND = { 120, 80 } -- px around the exit that are compared
local ALIKE = 0.2 -- share of them that has to be the same
local SAME = 24 -- so much may the three channels of a px differ together
local HALF = CELL * CELL / 2 -- a cell with so many px to walk on is ground
local HALFWAY = CELL / 2
local GLOW = { near = { 72, 56 }, share = 0.9, least = 40 } -- px around an exit; share of a colour that lies there
local SIGHT = { 328, 192 } -- px that can be seen from where the player stands
-- Cells of a bridge piece: the first size of which one fits. Large ones have fewer edges.
local PIECES = { { 40, 26 }, { 30, 20 }, { 22, 14 }, { 14, 10 }, { 10, 7 }, { 7, 5 }, { 5, 4 }, { 3, 3 }, { 1, 1 } }
local RING = 3 -- cells around a hole that it is compared with
local TRIES = 150 -- so many of the best pieces are cut in for a trial
local INTO = 6 -- cells: so far a bridge may reach into the pictures beside it

local function note(...) io.stderr:write(string.format(...), "\n") end

-- The places -----------------------------------------------------------------------------------------------------------

-- One place: size in cells, its picture as it is seen, and where one can walk
local function read(maps, index)
  local map = maps.load(index)
  local w, h = map.w, map.h
  local px = ffi.new("uint32_t[?]", w * h)
  for _, l in ipairs(map.layers) do
    if not l.blend then
      for y = 0, min(h, l.h) - 1 do
        for x = 0, min(w, l.w) - 1 do
          local n = l.index:byte(y * l.w + x + 1)
          if n > 0 then
            local r, g, b = l.palette[n]:byte(1, 3)
            px[y * w + x] = r * 65536 + g * 256 + b + 0x1000000
          end
        end
      end
    end
  end
  local cw, ch = floor(w / CELL), floor(h / CELL)
  local free = ffi.new("uint8_t[?]", w * h)
  local walk = ffi.new("uint8_t[?]", cw * ch) -- how many px of a cell are free, 0 to 64
  for y = 0, ch * CELL - 1 do
    for x = 0, cw * CELL - 1 do
      if not map.blocked(x, y) then
        free[y * w + x] = 1
        local c = floor(y / CELL) * cw + floor(x / CELL)
        walk[c] = walk[c] + 1
      end
    end
  end
  return { index = index, info = map.info, w = w, h = h, px = px, cw = cw, ch = ch, free = free, walk = walk }
end

local function middle(t) return (t.x1 + t.x2 + 1) * CELL / 2, (t.y1 + t.y2 + 1) * CELL / 2 end

-- The exits from one place of the list to another: { from, k, to, trigger, x, y (middle of the exit), ax, ay (arrival) }
local function exits(maps, places, byNumber)
  local out = {}
  for _, p in ipairs(places) do
    local list = {}
    for k in pairs(p.info.exits) do
      list[#list + 1] = k
    end
    table.sort(list)
    for _, k in ipairs(list) do
      local e, t = p.info.exits[k], p.info.triggers[k]
      local to = byNumber[e.map]
      if to and to ~= p and t and not t.button then
        local x, y = middle(t)
        local ax, ay = maps.arrival(e.map, e.trigger)
        if ax then out[#out + 1] = { from = p, k = k, to = to, trigger = e.trigger, x = x, y = y, ax = ax, ay = ay } end
      end
    end
  end
  return out
end

local function differ(a, b)
  return abs(band(rshift(a, 16), 255) - band(rshift(b, 16), 255))
    + abs(band(rshift(a, 8), 255) - band(rshift(b, 8), 255))
    + abs(band(a, 255) - band(b, 255))
end

-- Where e.to lies for e.from: x, y in px, and the share of px around the exit that are the same there
local function register(e)
  local a, b = e.from, e.to
  local ox, oy = floor((e.x - e.ax) / CELL + 0.5) * CELL, floor((e.y - e.ay) / CELL + 0.5) * CELL
  local best = { 0, ox, oy }
  for y = oy - SEARCH, oy + SEARCH, CELL do
    for x = ox - SEARCH, ox + SEARCH, CELL do
      local x1, x2 = max(0, x, e.x - AROUND[1]), min(a.w, x + b.w, e.x + AROUND[1])
      local y1, y2 = max(0, y, e.y - AROUND[2]), min(a.h, y + b.h, e.y + AROUND[2])
      local n, all = 0, 0
      for py = floor(y1), y2 - 1, 2 do
        for px = floor(x1), x2 - 1, 2 do
          all = all + 1
          local ca, cb = a.px[py * a.w + px], b.px[(py - y) * b.w + px - x]
          if ca > 0 and cb > 0 and differ(ca, cb) < SAME then n = n + 1 end
        end
      end
      -- little in common says little
      local share = all > 0 and n / max(all, AROUND[1] * AROUND[2] / 8) or 0
      if share > best[1] then best = { share, x, y } end
    end
  end
  return best[2], best[3], best[1]
end

-- Puts all places beside the first one: p.x, p.y in px. The best joins count first.
local function arrange(places, byNumber, links, at)
  local pairs_, list = {}, {}
  for _, e in ipairs(links) do
    local key = min(e.from.index, e.to.index) .. "-" .. max(e.from.index, e.to.index)
    if not pairs_[key] or e.k > pairs_[key].e.k then
      if not pairs_[key] then
        pairs_[key] = {}
        list[#list + 1] = pairs_[key]
      end
      pairs_[key].e = e
    end
  end
  for _, j in ipairs(list) do
    j.x, j.y, j.share = register(j.e)
    note("%d -> %d lies at %d, %d: %.0f %% alike", j.e.from.index, j.e.to.index, j.x, j.y, j.share * 100)
  end
  table.sort(list, function(a, b) return a.share > b.share end)
  places[1].x, places[1].y = 0, 0
  for index, xy in pairs(at or {}) do
    byNumber[index].x, byNumber[index].y = xy[1], xy[2]
  end
  local more = true
  while more do
    more = false
    for _, j in ipairs(list) do
      local a, b = j.e.from, j.e.to
      if j.share >= ALIKE and (a.x == nil) ~= (b.x == nil) then
        if a.x then
          b.x, b.y = a.x + j.x, a.y + j.y
        else
          a.x, a.y = b.x - j.x, b.y - j.y
        end
        more = true
        break
      end
    end
  end
  for _, p in ipairs(places) do
    if not p.x then error(("place %d does not fit to the others: give its spot in plan.lua (at)"):format(p.index)) end
  end
end

local function near(p, x, y, f)
  for v = max(0, floor(y - GLOW.near[2])), min(p.h, y + GLOW.near[2]) - 1 do
    for u = max(0, floor(x - GLOW.near[1])), min(p.w, x + GLOW.near[1]) - 1 do
      f(u, v, v * p.w + u, floor(v / CELL) * p.cw + floor(u / CELL))
    end
  end
end

-- The view is slanting: a way out goes 2 px across for 1 px up or down, and the light lies across it. a, b: how far
-- (u, v) is along the way and along the light. nil for an exit that leads straight up or to the side.
local function slant(e, u, v)
  local d = e.from.info.triggers[e.k].dirs
  local dx, dy = (d.right and 2 or 0) - (d.left and 2 or 0), (d.down and 1 or 0) - (d.up and 1 or 0)
  if dx == 0 or dy == 0 then return nil end
  return (u / dx + v / dy) / 2, (u / dx - v / dy) / 2, dx, dy
end

-- The light of a joined exit: e.light = { x, y = its middle, b1, b2 = from where to where it goes }, and p.glow: cells
-- that are not to be seen in the world. Behind the light there is a little ground, too, which looks as if it lay outside.
local function light(e, is)
  local p, n, mx, my = e.from, 0, 0, 0
  near(p, e.x, e.y, function(u, v, i, c)
    if is[p.px[i]] then
      n, mx, my, p.glow[c] = n + 1, mx + u, my + v, 1
    end
  end)
  if n == 0 or not slant(e, 0, 0) then return end
  mx, my = mx / n, my / n
  local l = { x = mx, y = my, b1 = 0, b2 = 0 }
  near(p, e.x, e.y, function(u, v, i, c)
    local a, b = slant(e, u - mx, v - my)
    if is[p.px[i]] then
      l.b1, l.b2 = min(l.b1, b), max(l.b2, b)
    end
    if p.walk[c] >= HALF and a > 0 then p.glow[c] = 1 end
  end)
  e.light = l
end

-- The colours that are only at exits; p.lit: the cells with one of them, at all exits of a place
local function glow(places, links)
  local all, there, is = {}, {}, {}
  for _, p in ipairs(places) do
    local spot = ffi.new("uint8_t[?]", p.w * p.h)
    for k in pairs(p.info.exits) do
      local t = p.info.triggers[k]
      if t and not t.button then
        local x, y = middle(t)
        near(p, x, y, function(_, _, i) spot[i] = 1 end)
      end
    end
    for i = 0, p.w * p.h - 1 do
      local c = p.px[i]
      all[c] = (all[c] or 0) + 1
      if spot[i] == 1 then there[c] = (there[c] or 0) + 1 end
    end
  end
  for c, n in pairs(there) do
    if c > 0 and n >= GLOW.least and n / all[c] >= GLOW.share then
      is[c] = true
      note("light of the exits: %06x, %d px", c - 0x1000000, n)
    end
  end
  for _, p in ipairs(places) do
    p.glow, p.lit = ffi.new("uint8_t[?]", p.cw * p.ch), ffi.new("uint8_t[?]", p.cw * p.ch)
    for y = 0, p.ch * CELL - 1 do
      for x = 0, p.cw * CELL - 1 do
        if is[p.px[y * p.w + x]] then p.lit[floor(y / CELL) * p.cw + floor(x / CELL)] = 1 end
      end
    end
  end
  for _, e in ipairs(links) do
    light(e, is)
  end
end

-- The world ------------------------------------------------------------------------------------------------------------
-- Each of its cells: from[c] = place (0: nothing yet), sx[c], sy[c] = cell of its picture, lock[c] = 1: stays as it is

local W = {}
W.__index = W

local function world(places)
  local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
  for _, p in ipairs(places) do
    x1, y1, x2, y2 = min(x1, p.x), min(y1, p.y), max(x2, p.x + p.w), max(y2, p.y + p.h)
  end
  for _, p in ipairs(places) do
    p.x, p.y = p.x - x1, p.y - y1
    p.cx, p.cy = p.x / CELL, p.y / CELL
  end
  local w, h = floor((x2 - x1) / CELL), floor((y2 - y1) / CELL)
  return setmetatable({
    places = places,
    w = w,
    h = h,
    from = ffi.new("uint8_t[?]", w * h),
    sx = ffi.new("int16_t[?]", w * h),
    sy = ffi.new("int16_t[?]", w * h),
    lock = ffi.new("uint8_t[?]", w * h),
  }, W)
end

-- px (x, y) of cell sx, sy of a place
local function dot(p, sx, sy, x, y) return p.px[(sy * CELL + y) * p.w + sx * CELL + x] end

-- What is seen where: how different two pictures are on the px of a cell along one of its sides (2 px deep)
local SIDES = {
  right = { CELL - 2, CELL - 1, 0, CELL - 1 },
  left = { 0, 1, 0, CELL - 1 },
  down = { 0, CELL - 1, CELL - 2, CELL - 1 },
  up = { 0, CELL - 1, 0, 1 },
}
local function edge(p, sx, sy, q, tx, ty, side)
  local s, sum = SIDES[side], 0
  for y = s[3], s[4] do
    for x = s[1], s[2] do
      sum = sum + differ(dot(p, sx, sy, x, y), dot(q, tx, ty, x, y))
    end
  end
  return sum
end

-- Minimum cut between nodes that have to stay with the old picture (-1) and those that take the new one (1).
-- nodes: { { side, links = { { node, cost } } } }; returns { [node] = true } for the new ones.
local function cut(n, side, first, to, cap, nxt)
  local INF = 1e15
  local S, T = n, n + 1
  local head, level, at, queue = first, ffi.new("int32_t[?]", n + 2), ffi.new("int32_t[?]", n + 2), {}
  local function reach()
    for i = 0, n + 1 do
      level[i] = -1
    end
    level[S], queue[1] = 0, S
    local a, b = 1, 1
    while a <= b do
      local u = queue[a]
      a = a + 1
      local e = head[u]
      while e >= 0 do
        if cap[e] > 0 and level[to[e]] < 0 then
          level[to[e]] = level[u] + 1
          b = b + 1
          queue[b] = to[e]
        end
        e = nxt[e]
      end
    end
    return level[T] >= 0
  end
  local path = {}
  while reach() do
    for i = 0, n + 1 do
      at[i] = head[i]
    end
    local u, depth = S, 0
    while true do
      if u == T then
        local least, where = INF, 1
        for i = 1, depth do
          if cap[path[i]] < least then
            least, where = cap[path[i]], i
          end
        end
        for i = 1, depth do
          local e = path[i]
          cap[e], cap[bit.bxor(e, 1)] = cap[e] - least, cap[bit.bxor(e, 1)] + least
        end
        depth = where - 1
        u = to[bit.bxor(path[where], 1)]
      end
      local e = at[u]
      while e >= 0 and not (cap[e] > 0 and level[to[e]] == level[u] + 1) do
        e = nxt[e]
      end
      at[u] = e
      if e >= 0 then
        depth = depth + 1
        path[depth] = e
        u = to[e]
      else
        if u == S then break end
        level[u] = -1
        u = to[bit.bxor(path[depth], 1)]
        depth = depth - 1
      end
    end
  end
  local new = {}
  for i = 0, n - 1 do
    if side[i] == 1 or side[i] == 0 and level[i] >= 0 then new[i] = true end
  end
  return new
end

-- Lays cells of the picture of p over the world: its cell (sx, sy) comes to (x, y), w x h of them. must(c, sx, sy): 1 when
-- the new one has to be seen there, -1 when it must not, 0 when the cut decides. Returns a function that does it, and how
-- much the cut shows.
function W:lay(p, sx, sy, x, y, w, h, must)
  local n = w * h
  local side = ffi.new("int8_t[?]", n)
  local first, count = ffi.new("int32_t[?]", n + 2, -1), 0
  for i = 0, n + 1 do
    first[i] = -1
  end
  local to, nxt, cap = ffi.new("int32_t[?]", 6 * n + 8), ffi.new("int32_t[?]", 6 * n + 8), ffi.new("double[?]", 6 * n + 8)
  local function join(a, b, ab, ba)
    to[count], cap[count], nxt[count], first[a] = b, ab, first[a], count
    to[count + 1], cap[count + 1], nxt[count + 1], first[b] = a, ba, first[b], count + 1
    count = count + 2
  end
  local function whole(i, k)
    local cx, cy = x + i, y + k
    if cx < 0 or cy < 0 or cx >= self.w or cy >= self.h then return -1 end
    local a, b = sx + i, sy + k
    if a < 0 or b < 0 or a >= p.cw or b >= p.ch then return -1 end
    return must(cy * self.w + cx, a, b)
  end
  for k = 0, h - 1 do
    for i = 0, w - 1 do
      side[k * w + i] = whole(i, k)
    end
  end
  local function known(cx, cy)
    if cx < 0 or cy < 0 or cx >= self.w or cy >= self.h then return nil end
    local c = cy * self.w + cx
    return self.from[c] > 0 and c or nil
  end
  -- how much a cut between cell c (old picture) and its neighbour shows
  local function cost(i, k, di, dk, one, other)
    local sum, sides = 0, 0
    for step = 0, 1 do
      local ci, ck = i + step * di, k + step * dk
      local c = known(x + ci, y + ck)
      local a, b = sx + ci, sy + ck
      if c and a >= 0 and b >= 0 and a < p.cw and b < p.ch then
        sum = sum + edge(self.places[self.from[c]], self.sx[c], self.sy[c], p, a, b, step == 0 and one or other)
        sides = sides + 1
      end
    end
    return sides == 1 and 2 * sum + 1 or sum + 1 -- at the edge of what is there only one side can be compared
  end
  local edges = {}
  for k = 0, h - 1 do
    for i = 0, w - 1 do
      local a = k * w + i
      if side[a] == 1 then join(n, a, 1e15, 0) end
      if side[a] == -1 then join(a, n + 1, 1e15, 0) end
      if i < w - 1 then
        local v = cost(i, k, 1, 0, "right", "left")
        edges[#edges + 1] = { a, a + 1, v }
        join(a, a + 1, v, v)
      end
      if k < h - 1 then
        local v = cost(i, k, 0, 1, "down", "up")
        edges[#edges + 1] = { a, a + w, v }
        join(a, a + w, v, v)
      end
    end
  end
  local new = cut(n, side, first, to, cap, nxt)
  local shows = 0
  for _, e in ipairs(edges) do
    if (new[e[1]] or false) ~= (new[e[2]] or false) then shows = shows + e[3] end
  end
  return function()
    for i in pairs(new) do
      local a, b = i % w, floor(i / w)
      local c = (y + b) * self.w + x + a
      self.from[c], self.sx[c], self.sy[c] = p.nr, sx + a, sy + b
    end
  end,
    shows
end

-- All places, each on its own ground
function W:build()
  for nr, p in ipairs(self.places) do
    p.nr = nr
  end
  local own = ffi.new("uint8_t[?]", self.w * self.h)
  for nr, p in ipairs(self.places) do
    for cy = 0, p.ch - 1 do
      for cx = 0, p.cw - 1 do
        if p.walk[cy * p.cw + cx] > 0 and p.glow[cy * p.cw + cx] == 0 then
          local c = (p.cy + cy) * self.w + p.cx + cx
          if own[c] == 0 then own[c] = nr end
        end
      end
    end
  end
  for nr, p in ipairs(self.places) do
    self:lay(p, 0, 0, p.cx, p.cy, p.cw, p.ch, function(c)
      if own[c] == nr or self.from[c] == 0 then return 1 end
      return self.lock[c] == 1 and -1 or 0
    end)()
    for c = 0, self.w * self.h - 1 do
      if own[c] == nr then self.lock[c] = 1 end
    end
  end
end

-- self.walk: on how many px of a cell one may stand, self.seen: which cells can be seen from there
function W:sight()
  local w, h = self.w, self.h
  local walk, seen = ffi.new("uint8_t[?]", w * h), ffi.new("uint8_t[?]", w * h)
  for _, p in ipairs(self.places) do
    for cy = 0, p.ch - 1 do
      for cx = 0, p.cw - 1 do
        local c = (p.cy + cy) * w + p.cx + cx
        walk[c] = max(walk[c], p.walk[cy * p.cw + cx])
      end
    end
  end
  local a, b = math.ceil(SIGHT[1] / CELL), math.ceil(SIGHT[2] / CELL)
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      if walk[y * w + x] > 0 then
        for v = max(0, y - b), min(h - 1, y + b) do
          ffi.fill(seen + v * w + max(0, x - a), min(w - 1, x + a) - max(0, x - a) + 1, 1)
        end
      end
    end
  end
  self.walk, self.seen = walk, seen
end

-- Where the light of an exit and that of the entrance behind it do not lie on each other, the way between them opens:
-- self.open = { x, y, w, h, ... } in cells
function W:way(links)
  self.open = {}
  for _, e in ipairs(links) do
    local back
    for _, o in ipairs(links) do
      if o.from == e.to and o.to == e.from and o.light then back = back or o end
    end
    if e.light and back and e.from.nr < e.to.nr then
      local x, y = e.from.x + e.light.x, e.from.y + e.light.y
      local all, side = slant(e, back.from.x + back.light.x - x, back.from.y + back.light.y - y)
      for cy = 0, all > 2 and self.h - 1 or -1 do
        local from
        for cx = 0, self.w do
          local a, b = slant(e, cx * CELL + HALFWAY - x, cy * CELL + HALFWAY - y)
          local b0 = b - side * a / all
          local c = cy * self.w + cx
          if cx < self.w and a > -2 and a < all + 2 and b0 >= e.light.b1 and b0 <= e.light.b2 then
            from = from or cx
            self.walk[c], self.lock[c] = CELL * CELL, 1
          elseif from then
            for _, v in ipairs({ from, cy, cx - from, 1 }) do
              self.open[#self.open + 1] = v
            end
            from = nil
          end
        end
      end
    end
  end
end

-- The light of the exits goes, and ground one can walk on that looks as if it lay outside: holes
function W:darken()
  for c = 0, self.w * self.h - 1 do
    local p = self.places[self.from[c]]
    local at = p and self.sy[c] * p.cw + self.sx[c]
    if p and (p.glow[at] == 1 or p.walk[at] < HALF and self.walk[c] == CELL * CELL) then
      self.from[c], self.lock[c] = 0, 0
    end
  end
end

-- The best pieces for a window of w x h cells at x, y: { p = place, sx, sy = cell of its picture, off }
function W:find(x, y, w, h)
  local n, old = 0, ffi.new("uint32_t[?]", w * h * 16)
  local need = {} -- cells without a picture
  local ox, oy = ffi.new("int16_t[?]", w * h * 16), ffi.new("int16_t[?]", w * h * 16)
  for k = 0, h - 1 do
    for i = 0, w - 1 do
      local cx, cy = x + i, y + k
      if cx >= 0 and cy >= 0 and cx < self.w and cy < self.h then
        local c = cy * self.w + cx
        if self.from[c] == 0 then
          need[#need + 1] = { i, k, self.walk[c] >= HALF and 1 or self.walk[c] == 0 and 0 or 2 }
        else
          local near = false
          for v = max(0, cy - RING), min(self.h - 1, cy + RING) do
            for u = max(0, cx - RING), min(self.w - 1, cx + RING) do
              near = near or self.from[v * self.w + u] == 0
            end
          end
          if near then
            local p = self.places[self.from[c]]
            for b = 1, CELL - 1, 2 do
              for a = b % 4 == 1 and 0 or 1, CELL - 1, 2 do
                old[n], ox[n], oy[n] = dot(p, self.sx[c], self.sy[c], a, b), i * CELL + a, k * CELL + b
                n = n + 1
              end
            end
          end
        end
      end
    end
  end
  local list, limit = {}, math.huge
  for _, p in ipairs(self.places) do
    for sy = 0, p.ch - h do
      for sx = 0, p.cw - w do
        local ok = true
        for _, c in ipairs(need) do
          local at = (sy + c[2]) * p.cw + sx + c[1]
          -- ground looks like ground, and what one can't walk on does not
          if p.lit[at] == 1 or c[3] == 1 and p.walk[at] < HALF or c[3] == 0 and p.walk[at] > 0 then
            ok = false
            break
          end
        end
        if ok then
          local sum, base = 0, sy * CELL * p.w + sx * CELL
          for i = 0, n - 1 do
            sum = sum + min(150, differ(old[i], p.px[base + oy[i] * p.w + ox[i]]))
            if sum >= limit then break end
          end
          if sum < limit then
            list[#list + 1] = { p = p, sx = sx, sy = sy, off = sum }
            table.sort(list, function(a, b) return a.off < b.off end)
            list[TRIES + 1] = nil
            if list[TRIES] then limit = list[TRIES].off end
          end
        end
      end
    end
  end
  return list
end

-- near[c]: is there a gap between the pictures within INTO cells? Beside ground nothing gives way.
function W:shore()
  local near = ffi.new("uint8_t[?]", self.w * self.h)
  for y = 0, self.h - 1 do
    for x = 0, self.w - 1 do
      if self.from[y * self.w + x] == 0 and self.walk[y * self.w + x] == 0 then
        for v = max(0, y - INTO), min(self.h - 1, y + INTO) do
          local a = max(0, x - INTO)
          ffi.fill(near + v * self.w + a, min(self.w - 1, x + INTO) - a + 1, 1)
        end
      end
    end
  end
  return near
end

-- Fills the holes, those beside the most of what is there first
function W:bridge()
  local pieces, sum, near = 0, 0, self:shore()
  while true do
    local best, bx, by = 0, nil, nil
    for y = 0, self.h - 1 do
      for x = 0, self.w - 1 do
        local c = y * self.w + x
        if self.from[c] == 0 and self.seen[c] == 1 then
          local n = 0
          for v = max(0, y - 2), min(self.h - 1, y + 2) do
            for u = max(0, x - 2), min(self.w - 1, x + 2) do
              if self.from[v * self.w + u] > 0 then n = n + 1 end
            end
          end
          if self.walk[c] > 0 then n = n + 100 end
          if n > best then
            best, bx, by = n, x, y
          end
        end
      end
    end
    if not bx then break end
    local done = false
    for _, size in ipairs(PIECES) do
      local w, h = size[1], size[2]
      local x, y = max(0, min(self.w - w, bx - floor(w / 2))), max(0, min(self.h - h, by - floor(h / 2)))
      local least = math.huge
      for _, o in ipairs(self:find(x, y, w, h)) do
        local p = o.p
        local go, shows = self:lay(p, o.sx, o.sy, x, y, w, h, function(c, a, b)
          if self.from[c] == 0 then return 1 end
          local at = b * p.cw + a
          if near[c] == 0 or self.lock[c] == 1 or self.walk[c] > 0 or p.walk[at] > 0 or p.lit[at] == 1 then return -1 end
          return 0
        end)
        if shows < least then
          least, done = shows, go
        end
      end
      if done then
        done()
        pieces, sum = pieces + 1, sum + least
        break
      end
    end
    if not done then error(("nothing fits at %d, %d"):format(bx, by)) end
  end
  note("%d bridge pieces, their edges show %.0f", pieces, sum)
end

-- { [place] = { x, y, w, h, sx, sy, ... } } in cells: the world in rectangles
function W:parts()
  local out, done = {}, ffi.new("uint8_t[?]", self.w * self.h)
  local function same(c, nr, dx, dy, x, y)
    return done[c] == 0 and self.from[c] == nr and x - self.sx[c] == dx and y - self.sy[c] == dy
  end
  for y = 0, self.h - 1 do
    for x = 0, self.w - 1 do
      local c = y * self.w + x
      local nr = self.from[c]
      if nr > 0 and done[c] == 0 then
        local dx, dy, w, h = x - self.sx[c], y - self.sy[c], 1, 1
        while x + w < self.w and same(c + w, nr, dx, dy, x + w, y) do
          w = w + 1
        end
        local more = true
        while more and y + h < self.h do
          for i = 0, w - 1 do
            more = more and same(c + h * self.w + i, nr, dx, dy, x + i, y + h)
          end
          if more then h = h + 1 end
        end
        for v = 0, h - 1 do
          ffi.fill(done + c + v * self.w, w, 1)
        end
        local list = out[nr] or {}
        out[nr] = list
        for _, v in ipairs({ x, y, w, h, x - dx, y - dy }) do
          list[#list + 1] = v
        end
      end
    end
  end
  return out
end

-- Writing ----------------------------------------------------------------------------------------------------------------

local function lines(list, indent)
  local out, line = {}, indent
  for _, v in ipairs(list) do
    if #line + #tostring(v) + 2 > 118 then
      out[#out + 1], line = line, indent
    end
    line = line .. (line == indent and "" or " ") .. v .. ","
  end
  out[#out + 1] = line
  return table.concat(out, "\n")
end

local function region(maps, plan)
  local places, byNumber = {}, {}
  for i, index in ipairs(plan.places) do
    places[i] = read(maps, index)
    byNumber[index] = places[i]
  end
  local links = exits(maps, places, byNumber)
  arrange(places, byNumber, links, plan.at)
  glow(places, links)
  local w = world(places)
  w:build()
  w:sight()
  w:way(links)
  w:darken()
  w:bridge()
  local out = {}
  local function put(...) out[#out + 1] = string.format(...) end
  put("  {")
  put('    id = "%s",', plan.id)
  put("    w = %d,", w.w * CELL)
  put("    h = %d,", w.h * CELL)
  put("    arrows = { %s },", table.concat(plan.arrows or {}, ", "))
  put("    open = {")
  if #w.open > 0 then put("%s", lines(w.open, "      ")) end
  put("    },")
  put("    places = {")
  local parts = w:parts()
  for nr, p in ipairs(places) do
    put("      {")
    put("        place = %d,", p.index)
    put("        x = %d,", p.x)
    put("        y = %d,", p.y)
    put("        joins = {")
    for _, e in ipairs(links) do
      if e.from == p then put("          [%d] = %d,", e.k, e.to.index) end
    end
    put("        },")
    put("        parts = {")
    put("%s", lines(parts[nr] or {}, "          "))
    put("        },")
    put("      },")
  end
  put("    },")
  put("  },")
  return table.concat(out, "\n")
end

local f = assert(io.open(assert(arg[1], "tools/seamless.lua ROM"), "rb"))
local content = require("src.games").load(f:read("*a"))
f:close()
local out = {}
for _, plan in ipairs(assert(require("data.mods.seamless.plan")[content.game.id], "nothing planned for this game")) do
  note("%s", plan.id)
  out[#out + 1] = region(content.maps, plan)
end
print(([[
-- Written by tools/seamless.lua out of the ROM of %s, see there; what is joined says plan.lua. Numbers only.
--   w, h      size of the world in px    arrows   sprites that are left out at the joins
--   open      x, y, w, h, ... in cells: ground between two places that both of them have as a wall
--   places    x, y: where the picture of the place lies in the world, px;   joins: { [its exit] = the place it leads to }
--   parts     x, y, w, h, sx, sy, ... in cells of 8 px: this rectangle of the world shows the picture of the place from
--             (sx, sy) on. Those that are not at the place's own spot are the bridges.
return {]]):format(content.game.id))
print(table.concat(out, "\n"))
print("}")
