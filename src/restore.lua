-- Repairing a Bug Plate, the small game of Digimon Story: Lost Evolution: only its rules, 60 steps a second, without
-- pictures (src/scenes/restore.lua) and without LÖVE. Read from the code of the original, overlay 0; addresses beside
-- the functions.
--
-- The plate lies on a field of W x H cells with six neighbours each; those with odd x stand half a cell higher. Cell x,
-- y begins at 8 x + 3 and 8 y + 4 (odd x: 8 y) of a picture, in cells from 2, 2 on. Layers from above: up to three of
-- crystals, putty, dust, holes, the plate. First the crystals go (tools 0 to 2), then holes are filled and dust is
-- wiped off (tools 3 to 5).
--   R.new(plate, pictures, tools, options) -> the game g; plate and pictures: src/rom/lerestore.lua; tools: the kinds
--     one has, { [0 to 5] = its record of game.restoration.tools }; options: times = how many times the seconds,
--     random(n) -> 1 to n
--   g:step(x, y, held)   one 60th of a second with the stylus at x, y of the field, in px, or lifted
--   g.result             nil, "phase" (the crystals are gone: g:clean() goes on), "done", "late" or "broken"
--   g.heard              what happened in this step, { name = true }, for sounds
local R = { W = 27, H = 20 }
R.__index = R
local W, H = R.W, R.H
local FIRST, BEHIND_X, BEHIND_Y = 2, 25, 18 -- the cells of a picture: from FIRST to before these
local FULL = 100 -- putty in a cell
local LEVELS = 4 -- of dust: only below the first one a cell is clean
local STUN = 20 -- steps in which the plate feels no further blow

-- Neighbours of a cell with even and with odd x, and the twelve around those (0x02262544 to 0x02262673). The seventh
-- is the cell itself.
local NEAR = {
  [0] = { { -1, 0 }, { 0, -1 }, { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { 0, 0 } },
  { { -1, -1 }, { 0, -1 }, { 1, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, 0 } },
}
-- stylua: ignore
local FAR = {
  [0] = { { 0, -2 }, { -1, -1 }, { 1, -1 }, { -2, -1 }, { 2, -1 }, { -2, 0 }, { 2, 0 }, { -2, 1 }, { 2, 1 }, { -1, 2 }, { 1, 2 }, { 0, 2 } },
  { { 0, -2 }, { -1, -2 }, { 1, -2 }, { -2, -1 }, { 2, -1 }, { -2, 0 }, { 2, 0 }, { -2, 1 }, { 2, 1 }, { -1, 1 }, { 1, 1 }, { 0, 2 } },
}
R.near = NEAR

local function at(x, y) return y * W + x end
local function clamp(v, least, most) return math.max(least, math.min(most, v)) end
local function whole(v) return v < 0 and math.ceil(v) or math.floor(v) end

-- What the cell at x, y of the field lies on: is there any px of the picture at its four corners? (0x0225705C)
local function covered(pic, x, y)
  local px, py = 8 * (x - FIRST) + 3, 8 * (y - FIRST) + (x % 2 == 0 and 4 or 0)
  if x % 2 == 0 and y == BEHIND_Y - 1 then return false end
  for _, dy in ipairs({ 2, 5 }) do
    for _, dx in ipairs({ 2, 8 }) do
      if pic.index:byte((py + dy) * pic.w + px + dx + 1) ~= 0 then return true end
    end
  end
  return false
end

-- there: the cells it has; value: how much is left in each; clear: those that are gone, or filled, or clean; left: how
-- many still have to go. For what is on its way: amount, power, struck, front, touched, over. dirty: to be drawn anew.
-- rim: those that are gone and lie beside one that is not, as of the last time they were drawn
local function layer(kind, strength, spread, through)
  return {
    kind = kind,
    strength = strength,
    spread = spread or 100,
    through = through or 100,
    there = {},
    value = {},
    clear = {},
    left = 0,
    first = 0,
    gone = 0,
    more = 0,
    dirty = {},
    rim = {},
  }
end

local function forget(l)
  l.amount, l.power, l.struck, l.front, l.fresh, l.touched, l.over = {}, {}, {}, {}, {}, {}, {}
end

local function each(l, f)
  for y = FIRST, BEHIND_Y - 1 do
    for x = FIRST, BEHIND_X - 1 do
      if l.there[at(x, y)] then f(at(x, y), x, y) end
    end
  end
end

-- The field -----------------------------------------------------------------------------------------------------------

function R.new(plate, pictures, tools, options)
  options = options or {}
  local g = setmetatable({
    plate = plate,
    tools = tools,
    random = options.random or math.random,
    heard = {},
    hp = plate.plate.strength,
    most = plate.plate.strength,
    ticks = 60 * plate.seconds * (options.times or 1),
    crystals = {},
    wet = 0, -- cells with putty that is not smooth yet
    stun = 0,
    time = 0, -- steps so far, for the tools
  }, R)
  g.all = g.ticks
  local ground = layer("plate", g.most)
  g.ground = ground
  local pic = pictures.picture(plate.plate.picture)
  for y = FIRST, BEHIND_Y - 1 do
    for x = FIRST, BEHIND_X - 1 do
      if covered(pic, x, y) then ground.there[at(x, y)] = true end
    end
  end

  local holes, dust = layer("holes", plate.depth), layer("dust", plate.dust and plate.dust.strength or 0)
  g.holes, g.dust = holes, dust
  if plate.holes then
    each(ground, function(i)
      holes.there[i], holes.value[i] = true, plate.depth
    end)
    for _, c in ipairs(pictures.broken(plate)) do
      local i = at(c[1] + FIRST, c[2] + FIRST)
      holes.clear[i], holes.value[i], holes.left = true, 0, holes.left + 1
    end
  end
  if plate.dust then
    each(ground, function(i)
      dust.there[i], dust.value[i], dust.clear[i] = true, 0, true
    end)
    for _, c in ipairs(pictures.dusty(plate)) do
      local i = at(c[1] + FIRST, c[2] + FIRST)
      if dust.there[i] then
        dust.value[i], dust.clear[i], dust.left = dust.strength, nil, dust.left + 1
      end
    end
  end

  for k, c in ipairs(plate.crystals) do
    local l = layer("crystals", c.strength, c.spread, c.through)
    l.picture = pictures.picture(c.picture)
    for y = FIRST, BEHIND_Y - 1 do
      for x = FIRST, BEHIND_X - 1 do
        local i = at(x, y)
        if covered(l.picture, x, y) then
          l.there[i], l.value[i] = true, c.strength
        end
      end
    end
    g.crystals[k] = l
  end
  -- only the lowest crystals count, where the plate is under them (0x0225640C)
  local last = g.crystals[#g.crystals]
  if last then
    last.goal = {}
    each(last, function(i)
      if ground.there[i] then
        last.goal[i], last.left = true, last.left + 1
      end
    end)
  end
  for _, l in ipairs({ dust, holes, last }) do
    l.first = l.left
  end
  for _, l in ipairs(g.crystals) do
    forget(l)
  end
  forget(holes)
  forget(dust)
  if last then
    g:choose(0)
  else
    g:clean()
  end
  return g
end

-- The second half: the crystals are gone, putty comes (0x02256A34)
function R:clean()
  local putty = layer("putty", FULL)
  each(self.ground, function(i)
    putty.there[i], putty.value[i], putty.clear[i] = true, 0, true
  end)
  forget(putty)
  self.putty, self.phase, self.result = putty, 2, nil
  self:choose(3)
end

function R:kinds() return self.phase == 2 and { 3, 4, 5 } or { 0, 1, 2 } end

-- Takes the tool of this kind, when one has it; returns whether it did
function R:choose(kind)
  if not self.tools[kind] then
    if self.kind then return false end
    for _, k in ipairs(self:kinds()) do -- the first there is
      if self.tools[k] then return self:choose(k) end
    end
    return false
  end
  self.kind, self.tool, self.use = kind, self.tools[kind], {}
  return true
end

function R:hear(what) self.heard[what] = true end
-- What flies off the cell at x, y of the field, for the picture
function R:flies(what, x, y)
  self.debris = self.debris or {}
  self.debris[#self.debris + 1] = { what, x, y }
end

-- The cell under a place of the field in px, nil beside it (0x02256FAC)
function R.cell(px, py)
  if px < 4 or px > 220 then return nil end
  local x = math.floor((px - 4) / 8)
  if x % 2 == 1 then
    if py < 0 or py >= 160 then return nil end
    return x, math.floor(py / 8)
  end
  if py < 4 or py > 156 then return nil end
  return x, math.floor((py - 4) / 8)
end

-- Where a cell begins, in px of the field
function R.place(x, y) return 8 * x + 3, 8 * y + (x % 2 == 0 and 4 or 0) end

local function inside(x, y) return x >= FIRST and x < W and y >= FIRST and y < H end

-- Blows ---------------------------------------------------------------------------------------------------------------

function R:hurt()
  self.hp = clamp(self.hp - self.plate.damage, 0, self.most)
  self.stun = STUN
  self:hear("hurt")
end

local function put(l, i, power)
  l.power[i], l.amount[i], l.struck[i], l.front[i], l.touched[i] = power, power, true, true, true
end

-- A blow on one cell: it meets the topmost layer that is still there. Returns what that was: "crystals", "plate" (it
-- gets thinner), "hurt", false while it still shakes from the last time, or nil (0x022582B0)
function R:strike(power, x, y)
  local i = at(x, y)
  for _, l in ipairs(self.phase ~= 2 and self.crystals or {}) do
    if l.there[i] and not l.clear[i] then
      put(l, i, power)
      return "crystals"
    end
  end
  if self.stun > 0 then return false end
  if self.holes.there[i] and not self.holes.clear[i] then
    put(self.holes, i, power)
    return "plate"
  end
  if self.ground.there[i] then
    self:hurt()
    return "hurt"
  end
  return nil
end

-- All cells from which something goes on: x, y and those around them (0x022562E8)
function R:area(x, y, w)
  local function edge(v, most) return clamp(v, FIRST, most) end
  local half = math.floor(w / 2)
  local a = self.around or {}
  a[1], a[2] = edge(x - half, BEHIND_X), edge(y - half, BEHIND_Y)
  a[3], a[4] = edge(x - half + w, BEHIND_X), edge(y - half + w, BEHIND_Y)
  self.around = a
  for _, l in ipairs(self.crystals) do
    forget(l)
  end
  forget(self.holes)
  forget(self.dust)
  if self.putty then forget(self.putty) end
end

function R:within(l, f)
  local a = self.around
  for y = a[2], a[4] - 1 do
    for x = a[1], a[3] - 1 do
      local i = at(x, y)
      if l.there[i] and l.touched[i] then f(i, x, y) end
    end
  end
end

-- The layers a blow goes through, from above
function R:layers()
  local out = {}
  for k, l in ipairs(self.crystals) do
    out[k] = l
  end
  out[#out + 1] = self.holes
  return out
end

-- Next to where something happens the original draws the rim of a hole anew, and nothing that is drawn in this blow is
-- reached by it any more: the blow goes around old holes (0x02257C10, 0x022579A8)
local function redraw(l, x, y)
  for _, d in ipairs(NEAR[x % 2]) do
    local j = at(x + d[1], y + d[2])
    if l.rim[j] then l.touched[j] = true end
  end
end

local function changed(l, i, x, y)
  l.dirty[i] = true
  for _, d in ipairs(NEAR[x % 2]) do
    l.dirty[at(x + d[1], y + d[2])] = true
  end
end

-- What a blow leaves of the crystals (0x022577E0)
function R:chip(l)
  self:within(l, function(i, x, y)
    l.value[i] = clamp(l.value[i] - (l.amount[i] or 0), 0, l.strength)
    if l.value[i] < 1 and not l.clear[i] then
      l.clear[i] = true
      if l.goal and l.goal[i] then
        l.left, l.gone = l.left - 1, l.gone + 1
      end
      changed(l, i, x, y)
      redraw(l, x, y)
      self:hear("crystal")
      self:flies("crystal", x, y)
    end
  end)
end

-- What it leaves of the plate: a new hole hurts it. An amount below zero fills one (0x02258BB8)
function R:dent()
  local l = self.holes
  self:within(l, function(i, x, y)
    local by = l.amount[i] or 0
    if by == 0 then return end
    l.value[i] = clamp(l.value[i] - by, 0, l.strength)
    if l.value[i] < 1 then
      self:hurt()
      self:flies("plate", x, y)
      if not l.clear[i] then
        l.clear[i], l.left, l.more = true, l.left + 1, l.more + 1
        changed(l, i, x, y)
        self:hear("hole")
      end
    elseif l.clear[i] then
      l.clear[i], l.left, l.gone = nil, l.left - 1, l.gone + 1
      if self.dust.there[i] then put(self.dust, i, 999) end
      changed(l, i, x, y)
      self:hear("smooth")
    end
  end)
end

-- Where a blow takes away the last of a layer, a share of it goes on into the next one (0x02257D1C). faint: nothing
-- does
function R:pass(faint)
  local layers = self:layers()
  for k = 1, #layers - 1 do
    local l, below = layers[k], layers[k + 1]
    self:within(l, function(i)
      if not l.struck[i] or l.value[i] - l.amount[i] >= 1 or not below.there[i] or below.clear[i] then return end
      if below.kind == "holes" and self.stun > 0 then return end
      put(below, i, faint and 0 or l.power[i] - whole(l.power[i] * l.through / 100))
    end)
  end
end

-- One ring further (0x02257A04); returns whether there was something to do
function R:spread(k, faint)
  local l, above = self:layers()[k], self:layers()[k - 1]
  if l.kind == "holes" and self.stun > 0 and not next(l.front) then return false end
  local a, any = self.around, false
  for y = a[2], a[4] - 1 do
    for x = a[1] + 1, a[3] - 2 do
      local i = at(x, y)
      if l.there[i] and l.front[i] then
        any = any or l.struck[i] == true
        l.front[i] = nil
        local power = l.power[i]
        local rest = faint and 0 or l.amount[i] - whole(power * l.spread / 100)
        for n = 1, rest >= 1 and 6 or 0 do
          local d = NEAR[x % 2][n]
          local j = at(x + d[1], y + d[2])
          if l.there[j] and not l.over[j] and (l.amount[j] or 0) < rest and (not above or above.clear[j]) then
            l.power[j], l.amount[j], l.fresh[j], l.touched[j], any = power, rest, true, true, true
          end
        end
        if rest >= 1 then redraw(l, x, y) end
      end
    end
  end
  for i in pairs(l.fresh) do
    l.fresh[i], l.front[i] = nil, true
  end
  return any
end

local function drawn(l)
  for i in pairs(l.touched) do
    if l.kind == "crystals" and l.clear[i] then -- (0x0225805C)
      local x, y = i % W, math.floor(i / W)
      l.rim[i] = nil
      for _, d in ipairs(NEAR[x % 2]) do
        local j = at(x + d[1], y + d[2])
        if l.there[j] and not l.clear[j] then l.rim[i] = true end
      end
    end
    l.touched[i], l.over[i] = nil, true
  end
end

-- A blow is on its way: one ring of one layer in two steps (0x022575D8)
function R:work()
  local w = self.busy
  if w.drawing then
    drawn(self:layers()[w.at])
    w.drawing, w.idle, w.at = nil, 0, w.at % #self:layers() + 1
    return
  end
  if not w.begun then
    self:pass(w.faint)
    w.begun = true
  end
  for _ = 1, #self:layers() do
    local l = self:layers()[w.at]
    if self:spread(w.at, w.faint) then
      if l.kind == "holes" then
        self:dent()
      else
        self:chip(l)
      end
      w.drawing, w.faint = true, nil
      return
    end
    w.at = w.at % #self:layers() + 1
  end
  self.busy = nil
end

-- The laser reaches only its own cell: a layer in each step, also where there is none (0x02257728). Returns whether that
-- was the last one
local THROUGH = 4
function R:burn()
  local w = self.busy
  w.at = (w.at or 0) + 1
  if w.at == THROUGH then
    self:dent()
  elseif self.crystals[w.at] then
    self:chip(self.crystals[w.at])
    drawn(self.crystals[w.at])
  end
  return w.at == THROUGH
end

-- The tools: p = their numbers from game.restoration.tools ------------------------------------------------------------

local TOOL = {}

-- A blow on the cell and its neighbours
function R:blow(x, y, centre, ring, name)
  self:area(x, y, 13)
  local hit
  for n = 7, 1, -1 do
    local d = NEAR[x % 2][n]
    local cx, cy = x + d[1], y + d[2]
    if inside(cx, cy) then
      local what = self:strike(n == 7 and centre or ring, cx, cy)
      hit = hit or what
      if what ~= false then self:hear(name .. "." .. (what or "nothing")) end
    end
  end
  self:hear(name)
  return hit
end

-- Mega Laser: burns what is below it as long as it is held (0x0225F7B8)
TOOL[0] = function(g, p, u, x, y, held)
  if not held then
    u.next = nil
    return
  end
  u.next = u.next or g.time + p.every
  if u.next > g.time or not x then return end
  if not inside(x, y) then
    u.next = g.time + p.every
    return g:hear("laser.nothing")
  end
  g:area(x, y, 7)
  local what = g:strike(p.power, x, y)
  if what ~= false then g:hear("laser." .. (what or "nothing")) end
  if what then g:flies(what == "crystals" and "burnt" or "scorched", x, y) end
  g.busy, u.next = { burn = true }, g.time + p.every
end

-- Giga Pick: small blows, again and again (0x0225F50C)
TOOL[1] = function(g, p, u, x, y, held, pressed)
  if not held then
    u.again = nil
    return
  end
  u.again = u.again or g.time + p.every
  if not pressed and u.again > g.time or (u.next or 0) > g.time then return end
  if x and g:blow(x, y, p.power, p.ring, "pick") then g.busy = { at = 1, faint = true } end
  u.again, u.next = g.time + p.every, g.time + p.rest
end

-- Tera Hammer: one heavy blow each time (0x0225F334)
TOOL[2] = function(g, p, u, x, y, _, pressed)
  if not pressed or (u.next or 0) > g.time then return end
  if x and g:blow(x, y, p.power, p.power, "hammer") then g.busy = { at = 1 } end
  u.next = g.time + p.rest
end

-- Some putty into a cell that has none (0x0225860C); it is heard and counted also where there is some
local function pour(g, i, power)
  local l = g.putty
  g:hear("putty")
  if l.value[i] ~= 0 then return end
  put(l, i, power)
  l.left, l.more = l.left + 1, l.more + 1
end

-- What was poured in, and what the file took: smooth putty is a part of the plate (0x022589B8)
function R:set()
  local l = self.putty
  self:within(l, function(i, x, y)
    l.value[i] = clamp(l.value[i] + (l.amount[i] or 0), 0, FULL)
    if l.value[i] < 1 then
      self:hear("smooth")
      if not l.clear[i] then
        self.wet, l.clear[i] = self.wet - 1, true
        l.left, l.gone = l.left - 1, l.gone + 1
        if self.holes.there[i] then
          self.holes.amount[i], self.holes.touched[i] = -9999, true
        end
      end
    elseif l.clear[i] then
      self.wet, l.clear[i] = self.wet + 1, nil
    end
    changed(l, i, x, y)
  end)
  drawn(l)
end

-- Putty and clay: into the cell, and drawn from there into others; held still, into all around (0x0225FA1C)
TOOL[3] = function(g, p, u, x, y, held)
  if not held then
    u.on, u.over = nil, nil
    return
  end
  if u.over then return end
  local there = x and g.ground.there[at(x, y)]
  if not u.on then
    if not there then return x and g:hear("beside") end
    u.on, u.x, u.y, u.still, u.count, u.px, u.py = "first", x, y, 0, 0, x, y
    return
  end
  local moved = x ~= u.x or y ~= u.y
  local function into(cx, cy)
    pour(g, at(cx, cy), p.power)
    u.count = u.count + 1
  end
  if u.on == "drawn" then
    if moved and not there then
      u.over = true
      if x then g:hear("beside") end
    elseif moved and (x ~= u.px or y ~= u.py) then
      g:area(x, y, 5)
      into(x, y)
      g:set()
      u.over, u.px, u.py = u.count >= p.cells, x, y
    end
  else
    if x then g:area(x, y, 5) end
    if not moved then
      if u.on == "first" then
        into(x, y)
        u.on = "poured"
      elseif u.still >= p.wait then
        for n = 1, 6 do
          local d = NEAR[x % 2][n]
          if g.ground.there[at(x + d[1], y + d[2])] then into(x + d[1], y + d[2]) end
        end
        u.over = true
      end
    elseif u.on == "poured" then
      if there then
        into(x, y)
        u.on, u.px, u.py = "drawn", u.x, u.y
      else
        u.over = true
        if x then g:hear("beside") end
      end
    end
    if x then g:set() end
  end
  if moved then u.still = 0 end
  u.x, u.y, u.still = x, y, u.still + 1
end

-- Takes putty off, or where there is none, some of the plate (0x02258E64)
local function grind(g, power, x, y)
  local i, putty, holes = at(x, y), g.putty, g.holes
  if not holes.there[i] then return false end
  local l, by = holes, power
  if not putty.clear[i] then
    l, by = putty, -power
  end
  l.amount[i], l.touched[i] = by, true
  return true
end

-- File: rubbed to and fro over putty until it is smooth (0x0225FFDC)
TOOL[4] = function(g, p, u, x, y, held, _, px, py)
  if not held then
    u.on = nil
    return
  end
  u.first = not u.on -- only then it is seen before it is known to move
  if not u.on then
    u.on, u.way, u.look, u.next, u.fast, u.count, u.px, u.py = true, 0, 0, p.every, false, 0, px, py
    return
  end
  u.way, u.px, u.py, u.look = u.way + (px - u.px) ^ 2 + (py - u.py) ^ 2, px, py, u.look - 1
  if u.look < 1 then -- does it move? asked every eighth step, and it has to say the same twice
    local moves = math.floor(u.way / 8) >= 1
    u.way, u.look = 0, 8
    if moves == u.fast then
      u.count = 0
    else
      u.count = u.count + 1
      if u.count >= 2 then
        u.fast, u.next, u.count = moves, p.every, 0
      end
    end
  end
  if not u.fast then return end
  u.next = u.next - 1
  if u.next >= 1 then return end
  u.next = p.every
  if not x then return end
  g:area(x, y, 5)
  local works = grind(g, p.power, x, y)
  g:hear(works and "file" or "beside")
  if works then g:flies(g.putty.value[at(x, y)] ~= 0 and "putty" or "dust", x, y) end
  g:set()
  g:dent()
  g:dusted()
end

-- What was wiped: a cell counts as clean below the first of four levels. Not below putty (0x02259060)
function R:dusted()
  local l = self.dust
  local step = math.max(1, math.floor(l.strength / LEVELS))
  self:within(l, function(i)
    if self.putty.value[i] ~= 0 then return end
    local old = math.floor(l.value[i] / step)
    l.value[i] = clamp(l.value[i] - (l.amount[i] or 0), 0, 999)
    local new = math.floor(l.value[i] / step)
    if new == old then return end
    l.dirty[i] = true
    if new == 0 and not l.clear[i] then
      l.clear[i], l.left, l.gone = true, l.left - 1, l.gone + 1
      self:hear("clean")
    end
  end)
  drawn(l)
end

function R:level(i)
  return clamp(math.floor(self.dust.value[i] / math.max(1, math.floor(self.dust.strength / LEVELS))), 0, LEVELS)
end

-- Cleaner: follows the stylus slowly, every second step (0x0226050C)
TOOL[5] = function(g, p, u, _, _, held, _, px, py)
  if not held then
    u.on = nil
    return
  end
  if not u.on then
    u.on, u.x, u.y, u.fromx, u.fromy, u.odd = true, px, py, px, py, false
    return
  end
  u.x, u.y, u.odd = math.floor((u.x + px) / 2), math.floor((u.y + py) / 2), not u.odd
  if u.odd then return end
  local x, y = R.cell(u.x, u.y)
  if not x then return end
  local by = (u.x - u.fromx) ^ 2 + (u.y - u.fromy) ^ 2 >= 4 and p.moving or p.still
  g:area(x, y, 7)
  local wiped, any = false, false
  local function wipe(d, power)
    local cx, cy = x + d[1], y + d[2]
    local i = at(cx, cy)
    if not inside(cx, cy) or not g.dust.there[i] then return end
    g.dust.amount[i], g.dust.touched[i] = power, true
    any, wiped = true, wiped or g.dust.value[i] ~= 0
  end
  for _, d in ipairs(NEAR[x % 2]) do
    wipe(d, by[1])
  end
  for _, d in ipairs(FAR[x % 2]) do
    wipe(d, by[2])
  end
  g:hear("wipe" .. (p.deep and ".deep" or "") .. (wiped and "" or ".nothing"))
  if wiped then g:flies("foam", x, y) end
  if not any then g:hear("beside") end
  g:dusted()
end

-- The best one of each kind that somebody has, for R.new. all: the tools of the game; has(id) -> does one have it?
function R.best(all, has)
  local out, from = {}, {}
  for id, tool in pairs(all) do
    if has(id) and (not from[tool.kind] or from[tool.kind] < id) then
      out[tool.kind], from[tool.kind] = tool, id
    end
  end
  return out, from
end

-- One step ------------------------------------------------------------------------------------------------------------

-- What the clock shows
function R:seconds() return math.floor(self.ticks / 60) end

-- How much is done, 0 to 100, as the original counts it (0x0225AFC8)
function R:percent()
  local gone, all = 0, 0
  local last = self.crystals[#self.crystals]
  for _, l in pairs({ self.dust, self.holes, self.putty or false, last or false }) do
    if l then
      gone, all = gone + l.gone, all + l.first + l.more
    end
  end
  if all == 0 then return FULL end
  return clamp(math.floor(100 * gone / all), gone > 0 and 1 or 0, 100)
end

-- (0x02257404)
function R:look()
  if self.hp < 1 then return "broken" end
  if self.ticks < 1 then return "late" end
  local last = self.crystals[#self.crystals]
  local bare = self.phase == 2 or not last or last.left < 1
  if not bare then return nil end
  if self.holes.left < 1 and self.dust.left < 1 and self.wet < 1 then return "done" end
  return self.phase ~= 2 and "phase" or nil
end

-- What is not done yet and what the player broke, for the page at the end
function R:missed()
  local last = self.crystals[#self.crystals]
  return { crystals = last and last.left or 0, holes = self.holes.left, putty = self.wet, dust = self.dust.left }
end

-- Whole seconds that are left, as many as the original's clock could show (0x0225B108)
function R:rest(times) return math.floor(math.max(0, self.ticks) / 60 / (times or 1)) end

-- Tamer points for it: the percent and those seconds
function R:points(times)
  if self.hp < 1 then return 0 end
  return self:percent() + self:rest(times)
end

function R:step(px, py, held)
  self.heard = {}
  if self.result then return end
  local pressed = held and not self.held
  self.held, self.time = held, self.time + 1
  self.ticks = self.ticks - 1
  if self.busy then
    if self.busy.burn then
      if self:burn() then self.busy = nil end
    else
      self:work()
    end
    return
  end
  if self.stun > 0 then self.stun = self.stun - 1 end
  self.result = self:look()
  if self.result then return end
  local x, y
  if px then
    x, y = R.cell(px, py)
  end
  if self.tool then TOOL[self.kind](self, self.tool, self.use, x, y, held and px ~= nil, pressed, px, py) end
end

-- Leaves out what is on its way, for example a tool that is still held when the screen is covered
function R:lift()
  self.use, self.held = {}, false
end

return R
