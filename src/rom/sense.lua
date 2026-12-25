-- Whether what a reader made of a changed ROM makes sense: the signatures (src/rom/locate.lua) say where the tables
-- are, this looks at what they mean. A table read from the wrong place, or with records of another size, gives skills
-- nobody has, digivolutions into nothing and scripts with commands that do not exist. Other numbers in the right place
-- pass, so a ROM with new stats, digivolutions or scripts is fine.
--   S.check(content) -> { { what = "skills", wrong = n, all = n }, ... }
--   S.odd(list) -> the names of those that make no sense, an empty list when all is well
local S = { MOST = 0.05 } -- so much of a kind may be wrong: a translation has mistakes too, and so have the originals

local function counter(out, what)
  local c = { what = what, wrong = 0, all = 0 }
  out[#out + 1] = c
  return function(right)
    c.all = c.all + 1
    if not right then c.wrong = c.wrong + 1 end
  end
end

local function within(v, least, most) return type(v) == "number" and v >= least and v <= most end

-- What a Digimon can have at most, with room for changes; the HP of enemies are a matter of their own
local function stats(d, hp)
  return within(d.level, 0, 99)
    and within(d.race, 0, 15)
    and within(d.hp, 1, hp)
    and within(d.atk, 1, 9999)
    and within(d.def, 1, 9999)
    and within(d.spd, 1, 9999)
end

function S.check(content)
  local out = {}
  local species, skills = content.species or {}, content.skills or {}

  local skill = counter(out, "skills")
  for id, s in pairs(skills) do
    skill(s.id == id)
  end
  local stat, learns, changes = counter(out, "stats"), counter(out, "skills of Digimon"), counter(out, "digivolutions")
  for _, sp in pairs(species) do
    if sp.base then stat(stats(sp.base, 9999)) end
    if sp.wild then stat(stats(sp.wild, 4294967295)) end -- "cannot be beaten" is the highest number there is
    for _, d in ipairs({ sp.base or {}, sp.wild or {} }) do
      for _, s in ipairs(d.skills or {}) do
        learns(skills[s.id] ~= nil)
      end
    end
    for _, e in ipairs(sp.evolutions or {}) do
      changes(species[e.target] ~= nil and within(e.level or 1, 0, 99))
    end
  end

  -- Each level asks for more EXP than the one before, apart from the last ones
  local exp = counter(out, "EXP")
  for _, curve in pairs(content.growth and content.growth.exp or {}) do
    for level = 2, 97 do
      if curve[level] and curve[level - 1] then exp(curve[level] >= curve[level - 1]) end
    end
  end

  -- Reading about a place goes through its scripts, command by command
  local script = counter(out, "scripts")
  local maps = content.maps
  for i = 0, maps and maps.count - 1 or -1 do
    local ok, place = pcall(maps.info, i)
    if not ok or place then script(ok and not place.broken) end -- not every number is a place
  end
  return out
end

function S.odd(list)
  local out = {}
  for _, c in ipairs(list) do
    if c.wrong > c.all * S.MOST then out[#out + 1] = c.what end
  end
  return out
end

return S
