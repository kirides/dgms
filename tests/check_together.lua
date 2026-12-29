-- The mods "rematch" and "growth" with real ROMs (not part of the normal tests), with and without the Digimon and lines
-- that "dawndusk" and "timestranger" bring to Digimon World DS: whatever a boss or a wild Digimon can become is a whole
-- fighter with pictures. ROM paths: DWDS_ROM and DAWN_ROM (Dawn or Dusk). MODS_LIST=1 lists the next forms of the bosses.
package.path = "./?.lua;" .. package.path
local Games, Mods, Grown = require("src.games"), require("src.mods"), require("src.grown")
local St, Rules = require("src.state"), require("data.rules")
local Numbers = require("src.modding.numbers")
local bosses = require("data.mods.rematch.dwds")
local function read(name)
  local f = assert(io.open(assert(os.getenv(name), "set " .. name .. " to the ROM path"), "rb"))
  local s = f:read("*a")
  f:close()
  return s
end
local ds, dawn = read("DWDS_ROM"), read("DAWN_ROM")
local other = Games.find(dawn).id
function Mods.has(id) return id == other end
function Mods.open() return Games.guest(dawn) end
local content = Games.load(ds)
local function rng(a) return a and 1 or 0.5 end

local drawn = {} -- those whose pictures were looked at
local function whole(id, to)
  local sp = content.species[to]
  local what = content.species[id].name .. " > " .. sp.name
  local level = math.max(Grown.needs(content, to) or 0, content.species[id].wild.level)
  local own, r = Grown.level(content, content.species[id].wild, level), Grown.record(content, id, to, level)
  assert(r.level <= 99 and r.money >= own.money and r.expTotal >= own.expTotal, what)
  for _, k in ipairs({ "hp", "atk", "def", "spirit", "spd" }) do
    assert(r[k] >= own[k] and r[k] <= own[k] * 3, what .. ": " .. k .. " " .. own[k] .. " > " .. r[k])
  end
  for _, s in ipairs(r.skills) do
    assert(content.skills[s.id] and content.skillFx.timeline(s.id, false), what .. ": skill " .. s.id)
  end
  local m = St.newWild(content, to, Rules.wildLevels, rng, r)
  assert(m.name ~= "" and #m.skills > 0 and m.hp > 0, what)
  for i = 1, 7 do
    assert(type(m.resist[i]) == "number", what)
  end
  if not drawn[to] then
    assert(content.sprite(to), "no picture: " .. what)
    assert(content.fieldSprite(sp.walker), "no figure: " .. what)
    drawn[to] = true
  end
end

local function check(label, values)
  values.rematch, values.growth = true, true
  Mods.values = values
  Games.adjust(content)
  assert(not content.modError, content.modError)
  local can, wild, foreign, seen = 0, 0, 0, {}
  if os.getenv("MODS_LIST") then print(label) end
  for _, b in ipairs(bosses) do
    local names, id = {}, b[1]
    for _, l in ipairs(Grown.later(content, id)) do
      whole(id, l.id)
      if l.steps == 1 then
        names[#names + 1] = ("%s (%d)"):format(content.species[l.id].name, Grown.needs(content, l.id))
      end
    end
    if #names > 0 then can = can + 1 end
    if os.getenv("MODS_LIST") then print("  " .. content.species[id].name .. ": " .. table.concat(names, ", ")) end
  end
  for _, g in pairs(content.groups) do
    for _, s in ipairs(g.slots or {}) do
      for _, id in ipairs(s.members or {}) do
        local sp = content.species[id]
        if not seen[id] and not sp.boss and not sp.partOf then
          seen[id] = true
          local later = Grown.later(content, id)
          if #later > 0 then wild = wild + 1 end
          for _, l in ipairs(later) do
            whole(id, l.id)
            if Numbers.isOurs(l.id) then foreign = foreign + 1 end
          end
        end
      end
    end
  end
  assert((foreign > 0) == (values.dawndusk == true), "forms of the other game")
  print(("%s: %d of %d bosses and %d wild Digimon can digivolve"):format(label, can, #bosses, wild))
  return can, wild
end

local can, wild = check("alone", {})
for _, v in ipairs({
  { "with timestranger", { timestranger = true } },
  { "with dawndusk", { dawndusk = true } },
  { "with both", { dawndusk = true, timestranger = true } },
  { "with the lines of dawndusk", { dawndusk = true, ["dawndusk.lines"] = true } },
  { "with both and the lines of dawndusk", { dawndusk = true, ["dawndusk.lines"] = true, timestranger = true } },
}) do
  local c, w = check(v[1], v[2])
  assert(c >= can and w >= wild, "fewer than without")
end
Mods.values = {}
Games.adjust(content)
for _, b in ipairs(bosses) do
  assert(not content.species[b[1]].kind, "something stayed")
end
content.close()
print("ok")
