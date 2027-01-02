-- The farm islands of Digimon Story: Super Xros Wars. Trainings, goods and boards are kept as in Lost Evolution
-- (src/rom/lefarm.lua); workshops and what those who explore bring home have tables of their own here.
local lefarm = require("src.rom.lefarm")
local Words = require("src.rom.words")
local M = {}

-- rows of `n` numbers
local function rows(main, at, count, n)
  local out = {}
  for i = 0, count - 1 do
    out[i] = {}
    for k = 1, n do
      out[i][k] = main:s16(at + 2 * (n * i + k - 1))
    end
  end
  return out
end

-- { up to here, what } each
local function steps(main, at, count)
  local out = {}
  for i = 1, count do
    out[i] = { main:s16(at + 4 * i - 4), main:s16(at + 4 * i - 2) }
  end
  return out
end

function M.load(rom, cfg, items)
  local main, farm = rom.main, nil
  farm = lefarm.load(main, main, 0, cfg, rom.name, items, function(i)
    local p = rom.person(i)
    return p and p.sprite
  end)
  -- The name a new one gets when nobody types another
  function farm.suggested(i) return rom.message(cfg.names[1], cfg.names[2] + i - 1) end
  -- Workshops, 24 bytes: number, name, icon, sound, text and percent, all 32 bits. What they make: u16 each, more the
  -- higher the number the worker reaches, which has to stay below one of the limits
  local w, t = cfg.workshops, cfg.workshops.texts
  farm.limits = {}
  for i = 1, w.steps do
    farm.limits[i] = main:u16(w.limits + 2 * i - 2)
  end
  local made = rows(main, w.makes, w.count, w.steps)
  for i = 0, w.count - 1 do
    farm.workshops[i] = { chance = main:s32(w.address + 24 * i + 20), needs = {}, makes = made[i] }
    Words.put(farm.workshops[i], "text", rom.raw(t, main:s32(w.address + 24 * i + 16)))
  end
  -- What they find: percentages in two steps, then a list of things for each kind; 10000 and more: a melody
  local e = cfg.expedition
  farm.explore = {
    first = steps(main, e.first, 4),
    second = steps(main, e.second, 6),
    late = steps(main, e.late, 7), -- once the story is over
    lists = rows(main, e.lists, 9, e.count),
  }
  return farm
end

return M
