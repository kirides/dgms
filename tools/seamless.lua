-- Joins places of a game to one world for the mod "Seamless World": writes data/mods/seamless/<game>.lua out of a ROM.
--   luajit tools/seamless.lua ROM > data/mods/seamless/dwds.lua
-- Which places: data/mods/seamless/plan.lua. What it writes are only numbers: where each place lies, and from which spot
-- of which picture of the player's ROM every part of the world is taken.
--
-- How it works, all of it in cells of 8 x 8 px, the tiles of the pictures:
--   1. Neighbours were drawn as one landscape: past an exit, a picture goes on with the edge of the next one. The shift at
--      which most px around the exit are the same is where the neighbour lies (M.register).
--   2. The ground one can walk on always shows its own place, only near a join it may be mixed. Exits have a strip of light
--      in a colour that is nowhere else, which goes.
--   3. The pictures are made of few tiles. Two that stand side by side somewhere in the originals fit, any others show a
--      seam (W:learn). So a tree or a cliff that is cut through is seen as a fault.
--   4. The rest is put together so that no faults are left: pieces of the pictures are laid over holes and faults, and a
--      minimum cut decides which of their cells are taken (W:try, W:mend). What does not get right is thrown away and
--      made anew. This takes some minutes; TURNS=100 gives a quick look, SEED=... another landscape, FAULTS=1 lists
--      what is left.
package.path = "./?.lua;" .. package.path
local ffi = require("ffi")
local bit = require("bit")
local band, rshift, abs, floor, min, max = bit.band, bit.rshift, math.abs, math.floor, math.min, math.max

local CELL = 8
local SEARCH = 128 -- px around the place where exit and entrance lie on each other
local AROUND = { 120, 80 } -- px around the exit that are compared
local ALIKE = 0.2 -- share of them that has to be the same
local PLAIN = 0.25 -- what a px in a plain surface counts for: ground and water are the same everywhere
local SAME = 24 -- so much may the three channels of a px differ together
local HALF = CELL * CELL / 2 -- a cell with so many px to walk on is ground
local HALFWAY = CELL / 2
local GLOW = { near = { 72, 56 }, share = 0.9, least = 40 } -- px around an exit; share of a colour that lies there
local SIGHT = { 328, 192 } -- px that can be seen from where the player stands
-- Cells of the windows that are put right at once, how often that is done, and how many pieces are tried each time
local WINDOWS = { { 10, 8 }, { 16, 12 }, { 24, 18 }, { 40, 28 }, { 64, 48 } }
local ROUNDS, TRIES = 1200, 30
local TURNS = 1000 -- how often a part is made anew
-- What a pair of tiles costs that is nowhere in the originals, from one hardly seen to a hard edge (so many of the three
-- channels together), and a cell that is not as in the original
local SOFT, BAD, HARD, MOVED = 15, 100, 150, 0.2
local RULER = 40 -- two plain tiles with colours further apart make a straight edge
local STRIP = 2 -- px at the side of a tile that say what fits beside it
local FIXED = 255 -- in W.lock: put there by plan.runs
local MIX = 5 -- cells around the light of an exit where the ground may be another one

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
  local function detail(p, u, v) -- something is drawn there
    local c = p.px[v * p.w + u]
    return u + 2 < p.w and p.px[v * p.w + u + 2] ~= c or v + 2 < p.h and p.px[(v + 2) * p.w + u] ~= c
  end
  for y = oy - SEARCH, oy + SEARCH, CELL do
    for x = ox - SEARCH, ox + SEARCH, CELL do
      local x1, x2 = max(0, x, e.x - AROUND[1]), min(a.w, x + b.w, e.x + AROUND[1])
      local y1, y2 = max(0, y, e.y - AROUND[2]), min(a.h, y + b.h, e.y + AROUND[2])
      local n, all = 0, 0
      for py = floor(y1), y2 - 1, 2 do
        for px = floor(x1), x2 - 1, 2 do
          local counts = (detail(a, px, py) or detail(b, px - x, py - y)) and 1 or PLAIN
          all = all + counts
          local ca, cb = a.px[py * a.w + px], b.px[(py - y) * b.w + px - x]
          if ca > 0 and cb > 0 and differ(ca, cb) < SAME then n = n + counts end
        end
      end
      -- little in common says little
      local share = all > 0 and n / max(all, AROUND[1] * AROUND[2] / 16) or 0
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

local AHEAD = 6 -- a way opens that much before and behind the light, too, in the units of slant
local BEHIND = 2 -- in p.glow: behind the light, not light itself

-- The light of a joined exit: e.light = { x, y = its middle, b1, b2 = from where to where it goes }, and p.glow: cells
-- that are not to be seen in the world. Behind the light there is a little ground, too, which looks as if it lay outside.
local function light(e)
  local p, n, mx, my = e.from, 0, 0, 0
  near(p, e.x, e.y, function(u, v, i, c)
    if p.shine[i] == 1 then
      n, mx, my, p.glow[c] = n + 1, mx + u, my + v, 1
    end
  end)
  if n == 0 or not slant(e, 0, 0) then return end
  mx, my = mx / n, my / n
  local l = { x = mx, y = my, b1 = 0, b2 = 0 }
  near(p, e.x, e.y, function(u, v, i, c)
    local a, b = slant(e, u - mx, v - my)
    if p.shine[i] == 1 then
      l.b1, l.b2 = min(l.b1, b), max(l.b2, b)
    end
    if p.walk[c] >= HALF and a > 0 and p.glow[c] == 0 then p.glow[c] = BEHIND end
  end)
  e.light = l
end

-- How wide the ground is at an exit, straight across the way: e.gap, like e.light
local WIDE = 13 -- at most that far to each side, in the units of slant
local function gap(e)
  local p, n = e.from, 0
  local a0, _, dx, dy = slant(e, 0, 0)
  if not a0 then return end
  local function free(a, b)
    local u, v = floor(e.x + dx * (a + b)), floor(e.y + dy * (a - b))
    return u >= 0 and v >= 0 and u < p.w and v < p.h and p.free[v * p.w + u] == 1
  end
  while not free(-n, 0) do
    n = n + 1
    if n > GLOW.near[2] then return end
  end
  local b1, b2 = 0, 0
  while b1 > -WIDE and free(-n, b1 - 1) do
    b1 = b1 - 1
  end
  while b2 < WIDE and free(-n, b2 + 1) do
    b2 = b2 + 1
  end
  local b = (b1 + b2) / 2
  e.gap = { x = e.x + dx * (b - n), y = e.y - dy * (b + n), b1 = b1 - b, b2 = b2 - b }
end

-- The colours that are only at exits, and those that plan.light names (stripes): they may be elsewhere, too, so only lines
-- of STRIPE px at an exit count. p.shine: the px of the light, p.lit: the cells with some of it, at all exits of a place
local STRIPE = 6
local function glow(places, links, stripes)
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
  for c, n in pairs(stripes == false and {} or there) do
    if c > 0 and n >= GLOW.least and n / all[c] >= GLOW.share then
      is[c] = true
      note("light of the exits: %06x, %d px", c - 0x1000000, n)
    end
  end
  for _, p in ipairs(places) do
    p.glow, p.lit = ffi.new("uint8_t[?]", p.cw * p.ch), ffi.new("uint8_t[?]", p.cw * p.ch)
    p.shine = ffi.new("uint8_t[?]", p.w * p.h)
    for i = 0, p.w * p.h - 1 do
      if is[p.px[i]] then p.shine[i] = 1 end
    end
    for k in pairs(p.info.exits) do
      local t = p.info.triggers[k]
      if stripes and t and not t.button then
        local x, y = middle(t)
        near(p, x, y, function(u, _, i, cell)
          for _, c in ipairs(p.walk[cell] > 0 and stripes or {}) do
            local n = 0
            while u + n < p.w and p.px[i + n] == c + 0x1000000 do
              n = n + 1
            end
            if n >= STRIPE then ffi.fill(p.shine + i, n, 1) end
          end
        end)
      end
    end
    for y = 0, p.ch * CELL - 1 do
      for x = 0, p.cw * CELL - 1 do
        if p.shine[y * p.w + x] == 1 then p.lit[floor(y / CELL) * p.cw + floor(x / CELL)] = 1 end
      end
    end
  end
  for _, e in ipairs(links) do
    gap(e)
    if stripes == false then
      e.light = e.gap
    else
      light(e)
    end
  end
end

-- The world ------------------------------------------------------------------------------------------------------------
-- Each of its cells: from[c] = place (0: nothing yet), sx[c], sy[c] = cell of its picture, id[c] = the tile;
-- lock[c] = the place that has to be seen there, lane[c] = 1: ground that W:way opened, dear[c] = 1: something
-- stands there, so better as in the original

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
    lane = ffi.new("uint8_t[?]", w * h),
    dear = ffi.new("uint8_t[?]", w * h),
    id = ffi.new("int32_t[?]", w * h),
    over = {},
  }, W)
end

-- Which tiles may stand beside each other: those that do so somewhere in the pictures. The pictures are made of few tiles
-- that come again and again, so a tree that is cut through always has two tiles side by side that never are.
--   p.id[cell] = number of its tile, from 1 on
--   w.right[a * N + b], w.down[a * N + b] = what it costs to have b right of a, below a; 0: it fits
--   w.where[tile] = { place, sx, sy, ... }
function W:learn()
  local ids, n, where = {}, 0, {}
  local tile = ffi.new("uint32_t[?]", CELL * CELL)
  for nr, p in ipairs(self.places) do
    p.nr, p.id = nr, ffi.new("int32_t[?]", p.cw * p.ch)
    for sy = 0, p.ch - 1 do
      for sx = 0, p.cw - 1 do
        for y = 0, CELL - 1 do
          ffi.copy(tile + y * CELL, p.px + (sy * CELL + y) * p.w + sx * CELL, CELL * 4)
        end
        local key = ffi.string(tile, CELL * CELL * 4)
        if not ids[key] then
          n = n + 1
          ids[key], where[n] = n, {}
        end
        local id = ids[key]
        p.id[sy * p.cw + sx] = id
        local list = where[id]
        list[#list + 1], list[#list + 2], list[#list + 3] = p, sx, sy
      end
    end
  end
  local N = n + 1
  self.N, self.where = N, where
  self.right, self.down = ffi.new("uint8_t[?]", N * N), ffi.new("uint8_t[?]", N * N)
  for _, p in ipairs(self.places) do
    for sy = 0, p.ch - 1 do
      for sx = 0, p.cw - 1 do
        local a = p.id[sy * p.cw + sx]
        if sx < p.cw - 1 then self.right[a * N + p.id[sy * p.cw + sx + 1]] = 1 end
        if sy < p.ch - 1 then self.down[a * N + p.id[(sy + 1) * p.cw + sx]] = 1 end
      end
    end
  end
  self:alike(self.right, { CELL - STRIP, CELL - 1, 0, CELL - 1 }, { 0, STRIP - 1, 0, CELL - 1 })
  self:alike(self.down, { 0, CELL - 1, CELL - STRIP, CELL - 1 }, { 0, CELL - 1, 0, STRIP - 1 })
  for i = 0, n do -- nothing there: no matter
    self.right[i], self.right[i * N], self.down[i], self.down[i * N] = 0, 0, 0, 0
  end
  note("%d different tiles", n)
end

-- self.over[tile] = true: it is behind the light of an exit, but also where one walks elsewhere, so it can stay
function W:beyond()
  for _, p in ipairs(self.places) do
    for c = 0, p.cw * p.ch - 1 do
      if p.walk[c] >= HALF and p.glow[c] == 0 then self.over[p.id[c]] = true end
    end
  end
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

-- The exit of the place behind e that leads back to where e starts: there may be several ways between two places
local function home(links, e, what)
  local back, off
  for _, o in ipairs(e[what] and links or {}) do
    if o.from == e.to and o.to == e.from and o[what] then
      local d = abs(o.x - e.ax) + abs(o.y - e.ay)
      if not off or d < off then
        back, off = o, d
      end
    end
  end
  return back
end

-- f(x, y, c) for the cells between two exits that belong together, from `ahead` before the first to `ahead` behind the
-- second, `wider` than what lies there: the light or the ground
local function between(w, links, what, ahead, wider, f)
  for _, e in ipairs(links) do
    local back = home(links, e, what)
    if back and e.from.nr < e.to.nr then
      local here, there = e[what], back[what]
      local x, y = e.from.x + here.x, e.from.y + here.y
      local all, side = slant(e, back.from.x + there.x - x, back.from.y + there.y - y)
      local b1, b2, s0, s1 = here.b1, here.b2, 0, side
      if what == "gap" then -- as wide as the narrower one of them, the other one may lie in a clearing
        local more = here.b2 - there.b2
        if more > 0 then
          b1, b2, s0 = there.b1, there.b2, max(-more, min(more, side))
        else
          s1 = side - max(more, min(-more, side))
        end
      end
      for cy = 0, w.h - 1 do
        for cx = 0, w.w - 1 do
          local a, b = slant(e, cx * CELL + HALFWAY - x, cy * CELL + HALFWAY - y)
          if a > min(0, all) - ahead and a < max(0, all) + ahead then
            local far = all == 0 and 0 or max(0, min(1, a / all))
            local b0 = b - s0 - (s1 - s0) * far
            if b0 >= b1 - wider and b0 <= b2 + wider then f(cx, cy, cy * w.w + cx, e, all) end
          end
        end
      end
    end
  end
end

-- Where the light of an exit and that of the entrance behind it do not lie on each other, there has to be ground between
-- them. over: where one of the two pictures goes on, it is ground without this.
-- self.open = { x, y, w, h, ... } in cells: from the ground of one exit to that of the other, where one can walk now
function W:way(links, over)
  between(self, links, "light", 2, 0, function(x, y, c, e, all)
    for _, p in ipairs(over and { e.from, e.to } or {}) do
      if x >= p.cx and y >= p.cy and x < p.cx + p.cw and y < p.cy + p.ch then return end
    end
    if all > 2 then
      self.walk[c], self.lane[c] = CELL * CELL, 1
    end
  end)
  local open = ffi.new("uint8_t[?]", self.w * self.h + 1)
  between(self, links, "gap", AHEAD, 1.5, function(_, _, c) open[c] = 1 end)
  self.open = {}
  for y = 0, self.h - 1 do
    local from
    for x = 0, self.w do
      local is = x < self.w and open[y * self.w + x] == 1
      if is then
        from = from or x
      elseif from then
        for _, v in ipairs({ from, y, x - from, 1 }) do
          self.open[#self.open + 1] = v
        end
        from = nil
      end
    end
  end
end

-- Only the px at the side that two tiles share count: what fits beside a tile also fits beside those that look the same
-- there. one, other: x1, x2, y1, y2 of these px in the first and in the second tile.
function W:alike(fits, one, other)
  local N = self.N
  local function classes(strip)
    local of, n, seen = {}, 0, {}
    for id = 1, N - 1 do
      local p, sx, sy = unpack(self.where[id], 1, 3)
      local key = {}
      for y = strip[3], strip[4] do
        for x = strip[1], strip[2] do
          key[#key + 1] = p.px[(sy * CELL + y) * p.w + sx * CELL + x]
        end
      end
      key = table.concat(key, " ")
      if not seen[key] then
        n = n + 1
        seen[key] = n
      end
      of[id] = seen[key]
    end
    return of
  end
  local a, b, known = classes(one), classes(other), {}
  for i = 1, N - 1 do
    for j = 1, N - 1 do
      if fits[i * N + j] == 1 then known[a[i] * N + b[j]] = true end
    end
  end
  local function px(id, strip, x, y)
    local p, sx, sy = unpack(self.where[id], 1, 3)
    return p.px[(sy * CELL + strip[3] + y) * p.w + sx * CELL + strip[1] + x]
  end
  local lying = one[2] - one[1] == CELL - 1
  local function plain(id, strip, at) -- the colour of its px beside the other tile, when they all have the same
    local first = lying and px(id, strip, 0, at) or px(id, strip, at, 0)
    for k = 1, CELL - 1 do
      if (lying and px(id, strip, k, at) or px(id, strip, at, k)) ~= first then return nil end
    end
    return first
  end
  local pa, pb = {}, {}
  for i = 1, N - 1 do
    pa[i], pb[i] = plain(i, one, STRIP - 1), plain(i, other, 0)
  end
  for i = 1, N - 1 do
    for j = 1, N - 1 do
      if known[a[i] * N + b[j]] then
        -- a few clearings end as if cut with a ruler in the original, too: no more of these than need be
        fits[i * N + j] = pa[i] and pb[j] and differ(pa[i], pb[j]) > RULER and SOFT * 2 or 0
      else -- the more, the harder the edge
        local sum = 0
        for k = 0, CELL - 1 do
          local off = lying and differ(px(i, one, k, STRIP - 1), px(j, other, k, 0))
            or differ(px(i, one, STRIP - 1, k), px(j, other, 0, k))
          sum = sum + min(HARD, off)
        end
        fits[i * N + j] = SOFT + floor((BAD - SOFT) * sum / CELL / HARD)
      end
    end
  end
end

-- Waterfalls, plan.falls: what they are made of is only seen where it is in its own picture or straight below or above
-- (p.fall), so that none comes up elsewhere and none is cut to a strip. plan.without: cells that are not used at all.
function W:water(falls, without)
  local byNumber, is = {}, {}
  for _, p in ipairs(self.places) do
    byNumber[p.index], p.fall = p, ffi.new("uint8_t[?]", p.cw * p.ch)
  end
  local function each(r, f)
    local p = assert(byNumber[r.place], "plan.lua: no such place in this area")
    for y = r.y, r.y + r.h - 1 do
      for x = r.x, r.x + r.w - 1 do
        f(p, y * p.cw + x)
      end
    end
  end
  for _, r in ipairs(falls) do
    each(r, function(p, at) is[p.id[at]] = true end)
  end
  for _, p in ipairs(self.places) do
    for at = 0, p.cw * p.ch - 1 do
      if is[p.id[at]] then p.fall[at] = 1 end
    end
  end
  self.behind, self.ends = {}, {}
  self.sky = {} -- true: a tile without a picture, false: some px of it are free
  for id, where in ipairs(self.where) do
    local p, sx, sy = unpack(where, 1, 3)
    local none, some = true, false
    for y = sy * CELL, sy * CELL + CELL - 1 do
      for x = sx * CELL, sx * CELL + CELL - 1 do
        local free = p.px[y * p.w + x] == 0
        none, some = none and free, some or free
      end
    end
    if some then self.sky[id] = none end
  end
  for _, r in ipairs(without) do
    each(r, function(p, at) p.glow[at] = 1 end)
  end
end

-- A waterfall goes on where the picture of its place ends, over and over the same, down to what lies in its way. Where the
-- edge of that leaves some px of a cell free, the water is seen behind them:
-- self.behind[nr of its place] = { x, y, 1, 1, sx, sy, ... }
function W:fall(p, r)
  local again -- after so many rows it looks the same, but for some px at its sides
  for n = r.h - 1, 1, -1 do
    local same, all = 0, (r.h - n) * r.w
    for y = r.y, r.y + r.h - 1 - n do
      for x = r.x, r.x + r.w - 1 do
        if p.id[y * p.cw + x] == p.id[(y + n) * p.cw + x] then same = same + 1 end
      end
    end
    if same > all / 2 then again = n end
  end
  if not again then return end
  local function empty(x, y) -- nothing but sky and the waterfall itself, in the picture of any place
    local c = y * self.w + x
    if self.lock[c] > 0 or self.walk[c] > 0 then return false end
    for _, q in ipairs(self.places) do
      local sx, sy = x - q.cx, y - q.cy
      if sx >= 0 and sy >= 0 and sx < q.cw and sy < q.ch then
        local at = sy * q.cw + sx
        if q.glow[at] == 0 and q.fall[at] == 0 and not self.sky[q.id[at]] then return false end
      end
    end
    return true
  end
  for x = p.cx + r.x, p.cx + r.x + r.w - 1 do
    local from = p.cy + r.y + r.h
    local to = from
    while to < self.h and empty(x, to) do
      to = to + 1
    end
    local sx = x - p.cx
    local function row(y) return r.y + r.h - again + (y - from) % again end
    for y = from, to - 1 do
      local c, sy = y * self.w + x, row(y)
      self.from[c], self.sx[c], self.sy[c], self.id[c] = p.nr, sx, sy, p.id[sy * p.cw + sx]
      self.lock[c] = FIXED
    end
    while to > from and to < self.h do
      local c, q, id = to * self.w + x, nil, nil
      for nr, o in ipairs(self.places) do
        local u, v = x - o.cx, to - o.cy
        if u >= 0 and v >= 0 and u < o.cw and v < o.ch and (self.lock[c] == 0 or self.lock[c] == nr) then
          local at = v * o.cw + u
          if not q and o.glow[at] == 0 and o.fall[at] == 0 and self.sky[o.id[at]] ~= true then
            q, id = nr, o.id[at]
          end
        end
      end
      if not q or self.sky[id] == nil then break end -- nothing can be seen through it
      self.lock[c] = q
      self:hide(p, x, to, sx, row(to))
      to = to + 1
    end
    if to > from then self.ends[#self.ends + 1] = { p = p, x = x, y = to, sx = sx, row = row } end
  end
end

function W:hide(p, x, y, sx, sy)
  local list = self.behind[p.nr] or {}
  self.behind[p.nr] = list
  for _, v in ipairs({ x, y, 1, 1, sx, sy }) do
    list[#list + 1] = v
  end
end

-- When all cells have their picture: the waterfalls go on through what is still free, such as the sky beside a bridge
function W:fallOn()
  for _, e in ipairs(self.ends) do
    local y = e.y
    while y < self.h and self.sky[self.id[y * self.w + e.x]] ~= nil do
      self:hide(e.p, e.x, y, e.sx, e.row(y))
      y = y + 1
    end
  end
end

-- May the picture of p show its cell `at` in cell c of the world? own: it is at the place's own spot
function W:may(c, p, at, own)
  if self.lock[c] > 0 then return own and self.lock[c] == p.nr end
  if p.fall[at] == 1 and c % self.w ~= p.cx + at % p.cw then return false end
  if p.glow[at] > 0 or p.lit[at] == 1 and not own then
    if p.glow[at] ~= BEHIND or not self.over[p.id[at]] or p.lit[at] == 1 then return false end
  end
  -- ground looks like ground, and what one can't walk on does not
  local walk = self.walk[c]
  if walk >= HALF then return p.walk[at] >= HALF end
  return walk > 0 or p.walk[at] == 0
end

-- All places, each on its own ground, which stays as it is. Elsewhere the first one that has a picture
function W:build(keep, runs, whole, falls)
  for _, r in ipairs(whole) do
    for nr, p in ipairs(self.places) do
      for y = p.index == r.place and r.y or r.y + r.h, r.y + r.h - 1 do
        for x = r.x, r.x + r.w - 1 do
          local c = (p.cy + y) * self.w + p.cx + x
          self.from[c], self.sx[c], self.sy[c], self.id[c] = nr, x, y, p.id[y * p.cw + x]
          self.lock[c] = nr
        end
      end
    end
  end
  local near = ffi.new("uint8_t[?]", self.w * self.h) -- at a join the ground of both may be mixed
  local function mark(x, y)
    for v = max(0, y - MIX), min(self.h - 1, y + MIX) do
      local a = max(0, x - MIX)
      ffi.fill(near + v * self.w + a, min(self.w - 1, x + MIX) - a + 1, 1)
    end
  end
  for y = 0, self.h - 1 do
    for x = 0, self.w - 1 do
      if self.lane[y * self.w + x] == 1 then mark(x, y) end
    end
  end
  for _, p in ipairs(self.places) do
    for sy = 0, p.ch - 1 do
      for sx = 0, p.cw - 1 do
        if p.glow[sy * p.cw + sx] > 0 then mark(p.cx + sx, p.cy + sy) end
      end
    end
  end
  for nr, p in ipairs(self.places) do
    for sy = 0, p.ch - 1 do
      for sx = 0, p.cw - 1 do
        local c, at = (p.cy + sy) * self.w + p.cx + sx, sy * p.cw + sx
        local ground = p.walk[at] >= HALF or p.walk[at] > 0 and self.lane[c] == 0
        if ground and near[c] == 0 and self.lock[c] == 0 and p.glow[at] == 0 then
          self.lock[c] = nr
        end
      end
    end
  end
  for _, r in ipairs(falls) do -- as wide as they are, unless ground lies before them
    for nr, p in ipairs(self.places) do
      for y = p.index == r.place and r.y or r.y + r.h, r.y + r.h - 1 do
        for x = r.x, r.x + r.w - 1 do
          local c = (p.cy + y) * self.w + p.cx + x
          if self.lock[c] == 0 and self.walk[c] == 0 then self.lock[c] = nr end
        end
      end
      if p.index == r.place then self:fall(p, r) end
    end
  end
  for _, o in ipairs(keep) do -- what stands there needs its ground
    for cy = max(0, floor(o.y / CELL) - 2), min(self.h - 1, floor(o.y / CELL)) do
      for cx = max(0, floor(o.x / CELL) - 1), min(self.w - 1, floor(o.x / CELL) + 1) do
        local c, p = cy * self.w + cx, o.p
        local sx, sy = cx - p.cx, cy - p.cy
        if self.lock[c] == 0 and self.walk[c] == 0 and sx >= 0 and sy >= 0 and sx < p.cw and sy < p.ch then
          self.dear[c] = 1
        end
      end
    end
  end
  for _, run in ipairs(runs) do
    local p
    for _, o in ipairs(self.places) do
      p = o.index == run.place and o or p
    end
    for turn = 1, run.times do
      for i = 0, run.w - 1 do
        for k = 0, run.h - 1 do
          local sx, sy = run.x + i, run.y + floor(i / 2) + k
          local x, y = p.cx + sx + turn * run.w * run.to, p.cy + sy + turn * run.w / 2 * run.to
          local c = y * self.w + x
          if x >= 0 and y >= 0 and x < self.w and y < self.h and self.lock[c] == 0 and self.walk[c] == 0 then
            self.from[c], self.sx[c], self.sy[c], self.id[c] = p.nr, sx, sy, p.id[sy * p.cw + sx]
            self.lock[c] = FIXED
          end
        end
      end
    end
  end
  for nr, p in ipairs(self.places) do
    for sy = 0, p.ch - 1 do
      for sx = 0, p.cw - 1 do
        local c = (p.cy + sy) * self.w + p.cx + sx
        if self.from[c] == 0 and self:may(c, p, sy * p.cw + sx, true) then
          self.from[c], self.sx[c], self.sy[c], self.id[c] = nr, sx, sy, p.id[sy * p.cw + sx]
        end
      end
    end
  end
end

-- Cells that do not fit to the next one, and holes: { cell, ... }, and how many there are of both
function W:faults(x1, y1, x2, y2)
  local list, bad, holes, w, N = {}, 0, 0, self.w, self.N
  for y = y1 or 0, (y2 or self.h) - 1 do
    for x = x1 or 0, (x2 or w) - 1 do
      local c = y * w + x
      local id = self.id[c]
      if id == 0 then
        if self.seen[c] == 1 then
          holes = holes + 1
          list[#list + 1] = c
        end
      else
        local r = x < w - 1 and self.right[id * N + self.id[c + 1]] or 0
        local d = y < self.h - 1 and self.down[id * N + self.id[c + w]] or 0
        if r + d > 0 then
          bad = bad + r + d
          list[#list + 1] = c
        end
      end
    end
  end
  return list, bad, holes
end

-- What a hole costs: little at first, so that only fills it what goes on well
local HOLES = { 1, 3, 10, 40, 200 }
local HOLE = 1
local MOST = 64 * 48 -- cells of a window
local to, nxt, cap = ffi.new("int32_t[?]", 14 * MOST), ffi.new("int32_t[?]", 14 * MOST), ffi.new("double[?]", 14 * MOST)
local first, side = ffi.new("int32_t[?]", MOST + 2), ffi.new("int8_t[?]", MOST)
local pay0, pay1, fresh = ffi.new("double[?]", MOST), ffi.new("double[?]", MOST), ffi.new("int32_t[?]", MOST)

-- Tries the picture of p in the window x, y, w, h, its cell (sx, sy) at the upper left. Each cell takes it or stays as it
-- is, whatever leaves the fewest wrong pairs (an expansion move, Boykov et al. 2001). Returns what that saves and the
-- cells that change.
function W:try(p, sx, sy, x, y, w, h)
  local N, W_, right, down, id = self.N, self.w, self.right, self.down, self.id
  local n, count = w * h, 0
  local ownx, owny = sx - x == -p.cx, sy - y == -p.cy
  local own = ownx and owny
  local any = false
  for k = 0, h - 1 do
    for i = 0, w - 1 do
      local c, a, b, j = (y + k) * W_ + x + i, sx + i, sy + k, k * w + i
      first[j], fresh[j], pay0[j], pay1[j] = -1, 0, 0, 0
      side[j] = -1
      if a >= 0 and b >= 0 and a < p.cw and b < p.ch and self:may(c, p, b * p.cw + a, own) then
        side[j], fresh[j] = 0, p.id[b * p.cw + a]
        any = true
        pay1[j] = own and 0 or self.dear[c] == 1 and BAD or MOVED
        if id[c] == 0 then
          pay0[j] = self.seen[c] == 1 and HOLE or 0
        else
          local q = self.places[self.from[c]]
          pay0[j] = (self.sx[c] + q.cx == x + i and self.sy[c] + q.cy == y + k) and 0 or MOVED
        end
      end
    end
  end
  if not any then return 0 end
  first[n], first[n + 1] = -1, -1
  local function join(a, b, ab)
    to[count], cap[count], nxt[count], first[a] = b, ab, first[a], count
    to[count + 1], cap[count + 1], nxt[count + 1], first[b] = a, 0, first[b], count + 1
    count = count + 2
  end
  local function pair(i, j, ci, cj, fits)
    local oi, oj = id[ci], id[cj]
    local A = fits[oi * N + oj]
    if j < 0 then -- beyond the window
      pay0[i] = pay0[i] + A
      pay1[i] = pay1[i] + fits[fresh[i] * N + oj]
      return
    elseif i < 0 then
      pay0[j] = pay0[j] + A
      pay1[j] = pay1[j] + fits[oi * N + fresh[j]]
      return
    end
    local ni, nj = side[i] == 0, side[j] == 0
    if not ni and not nj then return end
    local B = nj and fits[oi * N + fresh[j]] or 0
    local C = ni and fits[fresh[i] * N + oj] or 0
    if not ni then
      pay0[j], pay1[j] = pay0[j] + A, pay1[j] + B
    elseif not nj then
      pay0[i], pay1[i] = pay0[i] + A, pay1[i] + C
    else
      A = min(A, B + C)
      if C > A then
        pay1[i] = pay1[i] + C - A
      else
        pay0[i] = pay0[i] + A - C
      end
      pay0[j] = pay0[j] + C
      if B + C - A > 0 then join(j, i, B + C - A) end
    end
  end
  for k = 0, h - 1 do
    for i = 0, w - 1 do
      local c, j = (y + k) * W_ + x + i, k * w + i
      if i < w - 1 then
        pair(j, j + 1, c, c + 1, right)
      elseif x + w < W_ and side[j] == 0 then
        pair(j, -1, c, c + 1, right)
      end
      if i == 0 and x > 0 and side[j] == 0 then pair(-1, j, c - 1, c, right) end
      if k < h - 1 then
        pair(j, j + w, c, c + W_, down)
      elseif y + h < self.h and side[j] == 0 then
        pair(j, -1, c, c + W_, down)
      end
      if k == 0 and y > 0 and side[j] == 0 then pair(-1, j, c - W_, c, down) end
    end
  end
  for j = 0, n - 1 do
    if side[j] == 0 then
      local d = pay0[j] - pay1[j]
      if d > 0 then
        join(n, j, d)
      elseif d < 0 then
        join(j, n + 1, -d)
      end
    end
  end
  local new = cut(n, side, first, to, cap, nxt)
  if not next(new) then return 0 end
  -- what it really saves
  local before, after = 0, 0
  local function now(j, c) return j and new[j] and fresh[j] or id[c] end
  for k = -1, h - 1 do
    for i = -1, w - 1 do
      local cx, cy = x + i, y + k
      if cx >= 0 and cy >= 0 then
        local c, j = cy * W_ + cx, k * w + i
        local here, inside = i >= 0 and k >= 0, false
        if here and new[j] then
          inside = true
          if id[c] == 0 then
            before = before + (self.seen[c] == 1 and HOLE or 0)
          else
            local q = self.places[self.from[c]]
            before = before + ((self.sx[c] + q.cx == cx and self.sy[c] + q.cy == cy) and 0 or MOVED)
          end
          after = after + (own and 0 or self.dear[c] == 1 and BAD or MOVED)
        end
        if k >= 0 and cx < W_ - 1 then
          local o = i < w - 1 and j + 1 or nil
          if inside or o and new[o] then
            before = before + right[id[c] * N + id[c + 1]]
            after = after + right[now(here and j, c) * N + now(o, c + 1)]
          end
        end
        if i >= 0 and cy < self.h - 1 then
          local o = k < h - 1 and j + w or nil
          if inside or o and new[o] then
            before = before + down[id[c] * N + id[c + W_]]
            after = after + down[now(here and j, c) * N + now(o, c + W_)]
          end
        end
      end
    end
  end
  return before - after, new
end

local seed = 7
local function random(n) -- 0 to n - 1, the same on every computer
  seed = (seed * 16807) % 2147483647
  return seed % n
end

-- One window around cell `spot`: the piece of the pictures that saves most there, of those that go on with a tile that
-- is there. Returns whether there was one.
function W:patch(spot, most)
  local size = WINDOWS[random(most or #WINDOWS) + 1]
  local w, h = min(size[1], self.w), min(size[2], self.h)
  local cx, cy = spot % self.w, floor(spot / self.w)
  local x = max(0, min(self.w - w, cx - floor(w / 4) - random(floor(w / 2))))
  local y = max(0, min(self.h - h, cy - floor(h / 4) - random(floor(h / 2))))
  local saved, best, new, tried = 0.001, nil, nil, {}
  local function try(p, dx, dy) -- the cell of p that comes to cell (0, 0) of the world
    local key = p.nr * 1e6 + (dx + 500) * 1000 + dy + 500
    if tried[key] then return end
    tried[key] = true
    local saves, cells = self:try(p, x + dx, y + dy, x, y, w, h)
    if saves > saved then
      saved, best, new = saves, { p, x + dx, y + dy }, cells
    end
  end
  for _, p in ipairs(self.places) do
    try(p, -p.cx, -p.cy)
  end
  for _ = 1, TRIES do
    local u, v = cx + random(9) - 4, cy + random(9) - 4
    local id = u >= 0 and v >= 0 and u < self.w and v < self.h and self.id[v * self.w + u] or 0
    if id > 0 then
      local where = self.where[id]
      local o = random(#where / 3) * 3
      try(where[o + 1], where[o + 2] - u, where[o + 3] - v)
    end
  end
  if not best then return false end
  for j in pairs(new) do
    local i, k = j % w, floor(j / w)
    local c = (y + k) * self.w + x + i
    local p, sx, sy = best[1], best[2] + i, best[3] + k
    self.from[c], self.sx[c], self.sy[c], self.id[c] = p.nr, sx, sy, p.id[sy * p.cw + sx]
  end
  return true
end

function W:rounds(rounds, most)
  local list, bad, holes = self:faults()
  for round = 1, rounds do
    if #list == 0 then break end
    HOLE = HOLES[min(#HOLES, 1 + floor(round / rounds * 1.5 * #HOLES))]
    if self:patch(list[random(#list) + 1], most) then
      list, bad, holes = self:faults()
    end
  end
  return list, bad, holes
end

-- Puts right what W:faults finds: first everywhere, then again and again what lies around a fault is thrown away and made
-- anew, and stays when it is better
function W:mend(rounds, again)
  local list, bad, holes = self:rounds(rounds)
  note("edges %d, %d holes", bad, holes)
  local n = self.w * self.h
  local kept = {}
  for _, name in ipairs({ "from", "sx", "sy", "id" }) do
    kept[name] = ffi.new(ffi.typeof(self[name]), n)
  end
  local all = self.faults
  for turn = 1, again do
    if #list == 0 then break end
    for name, copy in pairs(kept) do
      ffi.copy(copy, self[name], ffi.sizeof(copy))
    end
    local spot = list[random(#list) + 1]
    local w, h = 4 + random(30), 4 + random(24)
    local x, y = spot % self.w - random(w), floor(spot / self.w) - random(h)
    for v = max(0, y), min(self.h, y + h) - 1 do
      for u = max(0, x), min(self.w, x + w) - 1 do
        local c = v * self.w + u
        if self.lock[c] == 0 then self.from[c], self.id[c] = 0, 0 end
      end
    end
    -- only what is wrong around there
    local x1, y1, x2, y2 = max(0, x - 12), max(0, y - 12), min(self.w, x + w + 12), min(self.h, y + h + 12)
    self.faults = function(me) return all(me, x1, y1, x2, y2) end
    self:rounds(12 + random(30), 4)
    self.faults = nil
    local now, b, o = self:faults()
    if b + 200 * o <= bad + 200 * holes then
      list, bad, holes = now, b, o
    else
      for name, copy in pairs(kept) do
        ffi.copy(self[name], copy, ffi.sizeof(copy))
      end
    end
    if turn % 250 == 0 then note("turn %d: edges %d, %d holes", turn, bad, holes) end
  end
  note("edges %d, %d holes are left", bad, holes)
  if os.getenv("FAULTS") then
    for _, c in ipairs(list) do
      note("fault %d %d", c % self.w * CELL, floor(c / self.w) * CELL)
    end
  end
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
  for i = #links, 1, -1 do -- a way round may come back somewhere else: that exit stays as it is
    local e = links[i]
    local x, y = e.from.x + e.x - e.to.x - e.ax, e.from.y + e.y - e.to.y - e.ay
    local along, beside = slant(e, -x, -y)
    local longer = along and along > 0 and along < 2 * SEARCH and abs(beside) < 2 * CELL -- plan.at may stretch a way
    if max(abs(x), abs(y)) > SEARCH and not longer then
      note("exit %d of %d to %d is not joined: %d, %d px apart", e.k, e.from.index, e.to.index, x, y)
      table.remove(links, i)
    end
  end
  glow(places, links, plan.light)
  local w = world(places)
  seed = tonumber(os.getenv("SEED")) or plan.seed or seed
  w:learn()
  if plan.over then w:beyond() end
  w:sight()
  w:way(links, plan.over)
  local keep = {}
  for _, p in ipairs(places) do
    for _, o in ipairs(maps.objects and maps.objects(p.index) or {}) do
      keep[#keep + 1] = { p = p, x = p.x + o.x, y = p.y + o.y }
    end
  end
  w:water(plan.falls or {}, plan.without or {})
  w:build(keep, plan.runs or {}, plan.whole or {}, plan.falls or {})
  w:mend(ROUNDS, tonumber(os.getenv("TURNS")) or plan.turns or TURNS)
  w:fallOn()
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
    if w.behind[nr] then
      put("        behind = {")
      put("%s", lines(w.behind[nr], "          "))
      put("        },")
    end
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
  if not os.getenv("ONLY") or os.getenv("ONLY") == plan.id then
    note("%s", plan.id)
    out[#out + 1] = region(content.maps, plan)
  end
end
print(([[
-- Written by tools/seamless.lua out of the ROM of %s, see there; what is joined says plan.lua. Numbers only.
--   w, h      size of the world in px    arrows   sprites that are left out at the joins
--   open      x, y, w, h, ... in cells: ground between two places that both of them have as a wall
--   places    x, y: where the picture of the place lies in the world, px;   joins: { [its exit] = the place it leads to }
--   parts     x, y, w, h, sx, sy, ... in cells of 8 px: this rectangle of the world shows the picture of the place from
--             (sx, sy) on. Those that are not at the place's own spot are the bridges.
--   behind    the same, but drawn before all others: waterfalls behind an edge
return {]]):format(content.game.id))
print(table.concat(out, "\n"))
print("}")
