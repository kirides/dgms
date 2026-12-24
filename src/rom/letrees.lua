-- The evolution trees of Digimon Story: Lost Evolution. 35 of them, 24 bytes each: u32 where its places lie, then what
-- it is called and whose it is. A place has 12 bytes: u8 column, u8 row (0 on top), u8 kind, u8 1 or 2 in larger
-- frames, s16 id, s16 another tree and s16 the place there (u8 column, u8 row), u16 where lines go. Kinds: 0 a species, 1
-- and 2 a DigiEgg or a spirit (a thing), 3 the way to another tree, which some thing opens; 255 ends the tree. Lines: bit 0
-- to 4 columns of the row above, 5 to 9 of the row below, 10 to the left, 11 to the right.
--
-- What a species asks of the one that becomes it: 314 records of 28 bytes, s16 species, at 8 up to five u32, the kind in
-- the lowest byte (255 none) and the value above; see data/games/lostevo/conditions.lua.
local M = {}
local NEEDS_ITEM = 12 -- the kind of a thing that must be there

local function trees(a9, at)
  local out = {}
  for i = 0, at.treeCount - 1 do
    local o = a9:u32(at.trees + 24 * i)
    local t = { name = a9:s16(at.trees + 24 * i + 6), places = {} }
    while a9:u8(o + 2) ~= 255 do
      local p = {
        x = a9:u8(o),
        y = a9:u8(o + 1),
        kind = a9:u8(o + 2),
        frame = a9:u8(o + 3),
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

-- Fills in species[i].evolutions = { { target, level, needs = { { type, value }, ... }, path = { thing on the way, ... } },
-- ... }, degeneratesTo, and before = { { id, level, needs, path }, ... }, the forms that become it with what they ask.
-- plates: { first, double = { species, ... } }, the things that bring a species back, in the order of the species that ask
-- for them; those in `double` have two. Returns the trees.
function M.load(a9, at, species, plates)
  local all = trees(a9, at)
  -- what each species asks for
  local double, asks, item, order = {}, {}, {}, {}
  for _, id in ipairs(plates.double) do
    double[id] = true
  end
  for i = 0, at.evolutionCount - 1 do
    local o = at.evolutions + 28 * i
    local a = { level = 1, needs = {} }
    local id = a9:s16(o)
    for k = 0, 4 do
      local v = a9:u32(o + 8 + 4 * k)
      local kind, value = v % 256, math.floor(v / 256)
      if kind == 0 then
        a.level = value
      elseif kind ~= 255 then
        a.needs[#a.needs + 1] = { type = kind + 1, value = value }
        if kind == 10 and value == id then order[#order + 1] = id end
      end
    end
    asks[id] = a
  end
  table.sort(order)
  local n = plates.first
  for _, id in ipairs(order) do
    item[id] = double[id] and { n, n + 1 } or { n }
    n = n + #item[id]
  end
  for id, a in pairs(asks) do -- "brought back" is to own the plates
    local needs = {}
    for _, need in ipairs(a.needs) do
      if need.type == 11 then
        for _, thing in ipairs(item[need.value] or {}) do
          needs[#needs + 1] = { type = NEEDS_ITEM, value = thing }
        end
      else
        needs[#needs + 1] = need
      end
    end
    asks[id] = { level = a.level, needs = needs }
  end

  for i = 0, #all do
    for _, from in ipairs(all[i].places) do
      if from.kind == 0 and species[from.id] then
        local list, seen = species[from.id].evolutions, {}
        for _, e in ipairs(list) do
          seen[e.target] = true
        end
        -- up along the lines; things on the way are needed as well
        local function go(t, p, things, been)
          for _, q in ipairs(beside(t, p, true)) do
            if not been[q] then
              been[q] = true
              local more = { unpack(things) }
              if q.kind ~= 0 and q.id > 0 then more[#more + 1] = { type = NEEDS_ITEM, value = q.id } end
              if q.kind == 0 then
                local a = asks[q.id]
                if a and not seen[q.id] and q.id ~= from.id then
                  local needs, has, path = {}, {}, {}
                  for k, need in ipairs(more) do
                    path[k] = need.value
                  end
                  for _, l in ipairs({ a.needs, more }) do
                    for _, need in ipairs(l) do
                      local key = need.type .. "/" .. need.value
                      if not has[key] then
                        needs[#needs + 1], has[key] = need, true
                      end
                    end
                  end
                  seen[q.id] = true
                  list[#list + 1] = { target = q.id, level = a.level, needs = needs, path = path }
                  local b = asks[from.id] or { level = 1, needs = {} }
                  species[q.id].before = species[q.id].before or {}
                  table.insert(species[q.id].before, { id = from.id, level = b.level, needs = b.needs, path = path })
                  if not species[q.id].degeneratesTo then species[q.id].degeneratesTo = from.id end
                end
              elseif q.kind == 3 and all[q.tree] then
                local there = all[q.tree].places[q.to % 256 .. "/" .. math.floor(q.to / 256)]
                if there and not been[there] then
                  been[there] = true
                  go(all[q.tree], there, more, been)
                end
              else
                go(t, q, more, been)
              end
            end
          end
        end
        go(all[i], from, {}, { [from] = true })
      end
    end
  end
  return all, item
end

return M
