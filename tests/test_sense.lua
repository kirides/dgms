-- Whether the content of a changed ROM makes sense: other numbers do, a table read from the wrong place does not.
-- Invented content, no ROM.
package.path = "./?.lua;" .. package.path
local S = require("src.rom.sense")

local function content()
  local c = { species = {}, skills = {}, growth = { exp = { [0] = {} } }, maps = { count = 40 } }
  for i = 0, 99 do
    c.skills[i] = { id = i }
    c.growth.exp[0][i] = i * i
    local function stats(hp)
      return { level = 1, race = 2, hp = hp, atk = 30, def = 20, spd = 10, skills = { { id = i } } }
    end
    c.species[i] =
      { base = stats(50), wild = stats(4294967295), evolutions = { { target = (i + 1) % 100, level = 5 } } }
  end
  function c.maps.info(i) return i > 0 and { index = i } or nil end
  return c
end
local function odd(change)
  local c = content()
  if change then change(c) end
  return table.concat(S.odd(S.check(c)), ",")
end

assert(odd() == "")
assert(odd(function(c)
  for i, s in pairs(c.species) do -- a mod that changes the game
    s.base.atk, s.base.hp, s.evolutions = 999, 9999, i < 50 and { { target = 99 - i } } or {}
  end
end) == "")
assert(odd(function(c) c.species[3].evolutions[1].target = 700 end) == "", "one mistake is no other ROM")
assert(odd(function(c)
  for _, s in pairs(c.species) do
    s.evolutions[1].target = 700
  end
end) == "digivolutions")
assert(odd(function(c)
  for i = 0, 99 do
    c.skills[i].id = i + 1
  end
end) == "skills")
assert(odd(function(c)
  for i = 0, 99 do
    c.species[i].wild.atk = -5
  end
end) == "stats")
assert(odd(function(c)
  for i = 0, 99 do
    c.species[i].base.skills[1].id = 5000
  end
end) == "skills of Digimon")
assert(odd(function(c)
  for i = 0, 99, 2 do
    c.growth.exp[0][i] = 1
  end
end) == "EXP")
assert(odd(function(c)
  c.maps.info = function(i) return i % 2 == 0 and error("unknown opcode") or { broken = i % 3 == 0 } end
end) == "scripts")
assert(#S.odd(S.check({})) == 0, "a game without some of it")
print("sense ok")
