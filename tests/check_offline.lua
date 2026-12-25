-- Which Digimon a single player can get, with and without the fixes of src/offline.lua, worked out from a real ROM (not
-- part of the normal tests). ROM path: environment variable DWDS_ROM, of any of the three games. Levels, stats, story
-- flags and items count as reachable.
package.path = "./?.lua;" .. package.path
local Fixes, Offline = require("src.fixes"), require("src.offline")
local path = assert(os.getenv("DWDS_ROM"), "set DWDS_ROM to the ROM path")
local f = assert(io.open(path, "rb"))
local rom = f:read("*a")
f:close()
local content = require("src.games").load(rom)
local game = content.game

-- gifts: species from scripts: scan data or the Digimon itself. closed: dungeons of the other game. never: can't be had
-- in any way.
-- off: a flag that is always on, so whoever wants it off never comes. groups: the last one that scripts use.
local KNOWN = {
  dwds = {
    gifts = { 772, 770, 771, 12, 59, 60, 0, 1, 4, 175, 63, 58, 2, 316, 310, 11, 10 },
    groups = 196,
    never = { [43] = true, [44] = true, [45] = true, [83] = true, [321] = true },
  },
  dawn = {
    gifts = { 77, 493, 174, 149, 427, 65 },
    closed = { ["Magnet Mine"] = true, ProcessFactory = true, ["Shadow Abyss"] = true },
    off = 100,
    never = {},
  },
  dusk = {
    gifts = { 77, 494, 181, 144, 495, 65 },
    closed = { ["Task Canyon"] = true, HighlightHaven = true },
    never = {},
  },
}
local known = KNOWN[game.id]

local function wild(add)
  if known.groups then
    for i = 0, known.groups do
      for _, s in ipairs(content.groups[i].slots) do
        for _, id in ipairs(s.members) do
          add(id)
        end
      end
    end
    return
  end
  for i = 0, content.maps.count - 1 do
    local info = content.maps.info(i)
    for _, p in ipairs(info and info.group and not known.closed[info.name] and content.groups[info.group].pick or {}) do
      local never = false
      for _, c in ipairs(p.when or {}) do
        never = never or c and c[1] == known.off and not c[2]
      end
      if not never then add(p.species) end
    end
  end
end

local function reachable()
  local got, more = {}, true
  local function add(id)
    if id and content.species[id] and not got[id] then
      got[id], more = true, true
    end
  end
  local function met(needs)
    for _, n in ipairs(needs or {}) do
      local c = game.conditions[n.type]
      if c and (c.what == "known" or c.what == "owned") and not got[n.value] then return false end
    end
    return true
  end
  wild(add)
  for _, id in ipairs(known.gifts) do
    add(id)
  end
  while more do
    more = false
    for id = 0, content.count - 1 do
      if got[id] then
        local sp = content.species[id]
        for _, e in ipairs(sp.evolutions) do
          if met(e.needs) then add(e.target) end
        end
        if met(sp.degenerateNeeds) then add(sp.degeneratesTo) end
        for _, e in ipairs(content.lab and content.lab.dna[id] or {}) do
          if got[e.with] and met(e.needs) then add(e.id) end
        end
        for _, e in ipairs(content.lab and content.lab.armor[id] or {}) do
          add(e.id)
        end
      end
    end
  end
  return got
end

local function missing()
  local got, out = reachable(), {}
  for id = 1, content.count - 1 do
    local sp = content.species[id]
    if sp.base and sp.base.listed and sp.name ~= "" and not got[id] and not known.never[id] then
      out[#out + 1] = id .. " " .. sp.name
    end
  end
  return out
end

local ids = {}
for id in pairs(game.offline) do
  ids[#ids + 1] = id
end
table.sort(ids)

-- Only these fixes are on; the first line of the output is the game as in the original
local function try(label, on)
  for _, id in ipairs(ids) do
    Fixes.set(game, id, on[id] == true)
  end
  Offline.apply(content)
  local out = missing()
  print(("%s, %s: %d missing (%s)"):format(game.title, label, #out, table.concat(out, ", ")))
  return #out
end

local none, all = try("original", {}), {}
for _, id in ipairs(ids) do
  all[id] = true
  assert(try("only " .. id, { [id] = true }) < none, id .. " changes nothing")
end
assert(try("all fixes", all) == 0 and none > 0)
print("offline checks passed")
