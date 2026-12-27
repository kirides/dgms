-- The evolution trees of Digimon Story: Lost Evolution. 35 of them, 24 bytes each: u32 where its places lie, then what
-- it is called and whose it is. A place has 12 bytes: u8 column, u8 row (0 on top), u8 kind, u8 how many DigiPlates of a
-- species must be set until one reads its name, s16 id, s16 another tree and s16 the place there (u8 column, u8 row),
-- u16 where lines go. Kinds: 0 a species, 1 and 2 a DigiEgg or a spirit (a thing), 3 the way to another tree, which some
-- thing opens; 255 ends the tree. Lines: bit 0 to 4 columns of the row above, 5 to 9 of the row below, 10 to the left,
-- 11 to the right.
--
-- What a species asks of the one that becomes it: 314 records of 28 bytes, s16 species, at 8 up to five u32, the kind
-- in the lowest byte (255 none) and the value above; see data/games/lostevo/conditions.lua.
local M = {}
local NEEDS_ITEM = 12 -- the kind of a thing that must be there
local SPECIES, WAY = 0, 3 -- kinds of places

local function trees(a9, at)
  local out = {}
  for i = 0, at.treeCount - 1 do
    local o = a9:u32(at.trees + 24 * i)
    local own = at.trees + 24 * i -- what it is called and about, a sign, then up to six species that stand for it
    local t =
      { name = a9:s16(own + 4), about = a9:s16(own + 6), sign = a9:s16(own + 8), shown = {}, stands = {}, places = {} }
    for k = 0, 5 do
      local id = a9:s16(own + 10 + 2 * k)
      if id > 0 then
        t.shown[#t.shown + 1] = id
        t.stands[k] = id
      end
    end
    while a9:u8(o + 2) ~= 255 do
      local p = {
        x = a9:u8(o),
        y = a9:u8(o + 1),
        kind = a9:u8(o + 2),
        asks = a9:u8(o + 3),
        id = a9:s16(o + 4),
        tree = a9:s16(o + 6),
        to = a9:s16(o + 8),
        lines = a9:u16(o + 10),
      }
      t.places[#t.places + 1], t.places[p.x .. "/" .. p.y] = p, p
      o = o + 12
    end
    out[i] = t
  end
  return out
end

local function bit(v, n) return math.floor(v / 2 ^ n) % 2 == 1 end

-- The places above (or below) that lines of p reach, on its own row, too
local function beside(t, p, above)
  local out = {}
  local function add(x, y) out[#out + 1] = t.places[x .. "/" .. y] end
  for x = 0, 4 do
    if bit(p.lines, above and x or x + 5) then add(x, p.y + (above and -1 or 1)) end
  end
  if bit(p.lines, 10) then add(p.x - 1, p.y) end
  if bit(p.lines, 11) then add(p.x + 1, p.y) end
  return out
end

-- What each species asks of the one that becomes it: asks[species] = { level, needs }, and which ones ask for a species
-- to be brought back
local BROUGHT_BACK = 11
local function conditions(a9, at)
  local asks, order = {}, {}
  for i = 0, at.evolutionCount - 1 do
    local o = at.evolutions + 28 * i
    local id, a = a9:s16(o), { level = 1, needs = {}, lines = {} }
    for k = 0, 4 do
      local v = a9:u32(o + 8 + 4 * k)
      local kind, value = v % 256, math.floor(v / 256)
      if kind ~= 255 then a.lines[#a.lines + 1] = { type = kind + 1, value = value } end
      if kind == 0 then
        a.level = value
      elseif kind ~= 255 then
        a.needs[#a.needs + 1] = { type = kind + 1, value = value }
        if kind + 1 == BROUGHT_BACK and value == id then order[#order + 1] = id end
      end
    end
    asks[id] = a
  end
  table.sort(order)
  return asks, order
end

-- The plates that bring back each species of `order`: { [species] = { thing, ... } }; those in plates.double have two
local function platesOf(order, plates)
  local double, out, n = {}, {}, plates.first
  for _, id in ipairs(plates.double) do
    double[id] = true
  end
  for _, id in ipairs(order) do
    out[id] = double[id] and { n, n + 1 } or { n }
    n = n + #out[id]
  end
  return out
end

-- "Brought back" is that its plates are set
local function needPlates(asks, items)
  for _, a in pairs(asks) do
    local needs = {}
    for _, need in ipairs(a.needs) do
      if need.type == BROUGHT_BACK then
        for _, thing in ipairs(items[need.value] or {}) do
          needs[#needs + 1] = { type = NEEDS_ITEM, value = thing }
        end
      else
        needs[#needs + 1] = need
      end
    end
    a.needs = needs
  end
end

-- Both lists of conditions in one, each condition once
local function joined(a, b)
  local out, has = {}, {}
  for _, l in ipairs({ a, b }) do
    for _, need in ipairs(l) do
      local key = need.type .. "/" .. need.value
      if not has[key] then
        out[#out + 1], has[key] = need, true
      end
    end
  end
  return out
end

-- Follows the lines up from the place `from` of tree t: reached(species, things) for each next form, with the things on
-- the way that are needed as well: also those at both ends of a way to another tree (0x0210C998)
local function climb(all, t, from, reached)
  local been = { [from] = true }
  local function go(tree, p, things)
    for _, q in ipairs(beside(tree, p, true)) do
      if not been[q] then
        been[q] = true
        local more = { unpack(things) }
        if q.kind ~= SPECIES and q.id > 0 then more[#more + 1] = { type = NEEDS_ITEM, value = q.id } end
        if q.kind == SPECIES then
          reached(q.id, more)
        elseif q.kind == WAY and all[q.tree] then
          local there = all[q.tree].places[q.to % 256 .. "/" .. math.floor(q.to / 256)]
          if there and not been[there] then
            been[there] = true
            if there.id > 0 then more[#more + 1] = { type = NEEDS_ITEM, value = there.id } end
            go(all[q.tree], there, more)
          end
        else
          go(tree, q, more)
        end
      end
    end
  end
  go(t, from, {})
end

-- What the page of a tree is made of, in tiles of 8 px: rows[y] = { rectangle of a Digimon, of a thing, at = { [x] =
-- where it stands } }, cuts = rectangles of the lines, lines["x/y/x/y"] = { cut, x, y } from the upper (or left) place to
-- the other, ways[y] = the sprite of a way to another tree. Rectangles are { x, y, w, h }. cfg: game.treepage.
function M.page(a9, cfg)
  local out = { cfg = cfg, rows = {}, cuts = {}, lines = {}, ways = {} }
  local function some(at, n)
    local v = {}
    for i = 1, n do
      v[i] = a9:s8(at + i - 1)
    end
    return v
  end
  for y = 0, 5 do
    local at = cfg.rows + 18 * y
    local row = { some(at, 4), some(at + 4, 4), at = {} }
    for x = 0, 4 do
      row.at[x] = some(at + 8 + 2 * x, 2)
    end
    out.rows[y], out.ways[y] = row, a9:s16(cfg.ways + 2 * y)
  end
  for i = 0, cfg.lineCount - 1 do
    local v = some(cfg.lines + 7 * i, 7)
    out.lines[table.concat(v, "/", 1, 4)] = { cut = v[5], x = v[6], y = v[7] }
    out.cuts[v[5]] = out.cuts[v[5]] or some(cfg.cuts + 4 * v[5], 4)
  end
  return out
end

-- Fills in, for each species:
--   evolutions = { { target, level, needs = { { type, value }, ... }, path = { thing on the way, ... } }, ... }
--   asks = { { type, value }, ... }: what it asks in the order in which its text tells it, 1 the level
--   degeneratesTo, and before = { { id, level, needs, path }, ... }: the forms that become it with what they ask
-- plates: { first, double = { species, ... } }, the things that bring a species back, in the order of the species that
-- ask for them; those in `double` have two. Returns the trees and the plates of each species.
function M.load(a9, at, species, plates)
  local all = trees(a9, at)
  local asks, order = conditions(a9, at)
  local items = platesOf(order, plates)
  needPlates(asks, items)
  for id, a in pairs(asks) do
    if species[id] then species[id].asks = a.lines end
  end

  -- a species may stand in several trees, and `seen` keeps each step only once
  local function connect(t, from)
    local id = from.id
    local own, list, seen = asks[id] or { level = 1, needs = {} }, species[id].evolutions, {}
    for _, e in ipairs(list) do
      seen[e.target] = true
    end
    climb(all, t, from, function(target, things)
      local a = asks[target]
      if not a or seen[target] or target == id then return end
      seen[target] = true
      local path, sp = {}, species[target]
      for k, need in ipairs(things) do
        path[k] = need.value
      end
      list[#list + 1] = { target = target, level = a.level, needs = joined(a.needs, things), path = path }
      sp.before = sp.before or {}
      table.insert(sp.before, { id = id, level = own.level, needs = own.needs, path = path })
      sp.degeneratesTo = sp.degeneratesTo or id
    end)
  end
  for i = 0, #all do
    for _, from in ipairs(all[i].places) do
      if from.kind == SPECIES and species[from.id] then connect(all[i], from) end
    end
  end
  return all, items
end

return M
