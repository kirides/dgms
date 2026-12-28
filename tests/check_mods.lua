-- The mod "dawndusk" with real ROMs (not part of the normal tests): what it adds, that all of it can be had and drawn,
-- and that nothing of it stays when it is off. ROM paths: DWDS_ROM and DAWN_ROM (Dawn or Dusk).
package.path = "./?.lua;" .. package.path
local Games, Mods, Lang = require("src.games"), require("src.mods"), require("src.lang")
local Numbers = require("src.modding.numbers")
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

-- All numbers, words and flags in a table, as one text
local function dump(t, seen)
  if type(t) ~= "table" then return tostring(type(t) == "function" and "f" or t) end
  if seen[t] then return "seen" end
  seen[t] = true
  local keys, out = {}, {}
  for k in pairs(t) do
    if type(k) ~= "table" then keys[#keys + 1] = k end
  end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for i, k in ipairs(keys) do
    out[i] = tostring(k) .. "=" .. dump(t[k], seen)
  end
  seen[t] = nil
  return "{" .. table.concat(out, ",") .. "}"
end
local function state(c)
  return table.concat(
    { dump(c.species, {}), dump(c.skills, {}), dump(c.groups, {}), dump(c.game.conditions, {}) },
    "\n"
  )
end

local start = os.clock()
local content = Games.load(ds)
local plain = os.clock() - start
local before = state(content)
local own = { sprite = content.sprite, sound = content.sound, fx = content.skillFx }
assert(#content.more == 0 and not content.species[Numbers.of("species", "dawndusk:157")], "off at first")

local function try(lines, wild)
  Mods.values = { dawndusk = true, ["dawndusk.lines"] = lines, ["dawndusk.wild"] = wild }
  Games.adjust(content)
  assert(not content.modError, content.modError)
end

start = os.clock()
try(false, true)
print(("loaded in %.2f s, the mod takes %.2f s more"):format(plain, os.clock() - start))
start = os.clock()
try(false, true)
print(("and again %.2f s"):format(os.clock() - start))
assert(#content.more == 159, #content.more)

-- Everything can be had: from the wild and from scripts on, by digivolving and going back
local GIFTS = { 772, 770, 771, 12, 59, 60, 0, 1, 4, 175, 63, 58, 2, 316, 310, 11, 10 } -- as in check_offline.lua
local NEVER = { [43] = true, [44] = true, [45] = true, [83] = true, [321] = true }
local function missing()
  local got, more = {}, true
  local function add(id)
    if id and content.species[id] and not got[id] then
      got[id], more = true, true
    end
  end
  for i = 0, 196 do
    for _, s in ipairs(content.groups[i].slots) do
      for _, id in ipairs(s.members) do
        add(id)
      end
    end
  end
  for _, id in ipairs(GIFTS) do
    add(id)
  end
  while more do
    more = false
    for id in pairs(got) do
      for _, e in ipairs(content.species[id].evolutions) do
        local ok = true
        for _, n in ipairs(e.needs) do
          local c = content.game.conditions[n.type]
          if c and (c.what == "known" or c.what == "owned") and not got[n.value] then ok = false end
          assert(n.type == 0 or n.type == 1 or c, "a condition that does not exist")
          local new = e.target >= Mods.FIRST and c and c.what == "item"
          assert(not new or content.itemName(n.value):find("DE"), "an item that is no DigiEgg")
        end
        assert(content.species[e.target], "a form that does not exist")
        if ok then add(e.target) end
      end
      add(content.species[id].degeneratesTo)
    end
  end
  local out = {}
  for id, sp in pairs(content.species) do
    if sp.base and sp.base.listed and sp.name ~= "" and not got[id] and not NEVER[id] then
      out[#out + 1] = id .. " " .. sp.name
    end
  end
  table.sort(out)
  return out
end
for _, lines in ipairs({ false, true }) do
  try(lines, true)
  local out = missing()
  assert(#out == 0, table.concat(out, ", "))
end

-- Each species of the ROM keeps its lines unless they are asked for
try(false, true)
local gaogamon
for id = 0, content.count - 1 do
  if content.species[id].name == "MachGaogamon" and content.species[id].base.listed then gaogamon = id end
end
local mega = content.species[content.species[gaogamon].evolutions[1].target]
assert(mega.name == "MirageGaogamon" and mega.stage == 4 and mega.degeneratesTo == gaogamon, mega.name)

-- Pictures, words, effects and sounds of all that is new
local archive, skills = content.sound(), 0
for _, id in ipairs(content.more) do
  local sp = content.species[id]
  assert(content.sprite(id), "no picture of " .. sp.name)
  assert(content.fieldSprite(sp.walker), "no figure of " .. sp.name)
  assert(content.menuSprite(sp.face), "no face of " .. sp.name)
  assert(sp.dex and #sp.dex > 5 and #sp.base.skills >= 1, sp.name)
  for _, list in ipairs({ sp.base.skills, sp.wild.skills }) do
    for _, s in ipairs(list) do
      assert(content.skills[s.id], sp.name .. " knows a skill that does not exist")
    end
  end
end
for id, s in pairs(content.skills) do
  if id >= Mods.FIRST then
    skills = skills + 1
    assert(content.skillText(id) and s.name ~= "", id)
    for _, party in ipairs({ false, true }) do
      local line = assert(content.skillFx.timeline(id, party), "no effect of " .. s.name)
      for _, e in ipairs(line.effects) do
        archive.effect(e.n)
      end
      for _, show in ipairs(line.shows) do
        assert(show.sprite and content.skillFx.sprite(show.id) or content.skillFx.sequence(show.id), s.name)
      end
    end
  end
end
print(("%d Digimon and %d skills are new"):format(#content.more, skills))

-- In another language they are called as there
Lang.use("de")
Lang.use("en")
assert(mega.name == "MirageGaogamon")

if os.getenv("MODS_LIST") then
  for _, id in ipairs(content.more) do
    local sp = content.species[id]
    local b, w = sp.base, sp.wild
    local evo = {}
    for i, e in ipairs(sp.evolutions) do
      evo[i] = content.species[e.target].name .. " " .. e.level
    end
    print(
      ("%d %s stage %d lv %d: hp %d sp %d atk %d def %d spi %d spd %d apt %d; wild hp %d; back %s; to %s"):format(
        id,
        sp.name,
        sp.stage,
        b.level,
        b.hp,
        b.sp,
        b.atk,
        b.def,
        b.spirit,
        b.spd,
        b.aptitude,
        w.hp,
        sp.degeneratesTo and content.species[sp.degeneratesTo].name or "-",
        table.concat(evo, ", ")
      )
    )
  end
end

-- Off again: as before
Mods.values = {}
Games.adjust(content)
assert(state(content) == before, "something stayed")
assert(content.sprite == own.sprite and content.sound == own.sound and content.skillFx == own.fx and #content.more == 0)
content.close()
print("mods checks passed")
