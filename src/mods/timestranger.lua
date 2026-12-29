-- Mod "timestranger": Digimon digivolve as in Digimon Story: Time Stranger. Which ones: data/mods/timestranger/.
-- Only lines between two Digimon that both games have are changed. A line of the game stays when Time Stranger has
-- none instead: where all it leads to there, or all that leads to its form, is missing here. So nothing gets out of
-- reach. What a new line asks for is what the game asks for the same form elsewhere.
-- The DigiLab of Dawn and Dusk keeps its recipes, DNA and armor; those of Time Stranger are among them.
local Evolve = require("src.evolve")
local Numbers = require("src.modding.numbers")

local FREE = { { type = 0, value = 0 } }

return function(add)
  local mod, content = add.mod, add.content
  local species, game = content.species, content.game
  local lab = content.lab or { dna = {}, armor = {} }

  -- who[number] = name in lines.lua, numbers[name] = { number, ... }
  local who, numbers = {}, {}
  local function meet(id, name)
    if not (species[id] and species[id].base) or who[id] then return end
    who[id], numbers[name] = name, numbers[name] or {}
    table.insert(numbers[name], id)
  end
  local function all(list, number)
    local ids = {}
    for id in pairs(list) do
      ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
      meet(number(id), list[id])
    end
  end
  all(mod.species[game.id], function(id) return id end)
  if game.id == "dwds" then -- the guests of the mod "dawndusk", if it is on
    all(mod.species.dawn, function(id) return Numbers.of("species", "dawndusk:" .. id) end)
  end

  local function kind(what) -- the number of a kind of condition in this game
    for t = 1, 40 do
      if game.conditions[t] and game.conditions[t].what == what and not game.conditions[t].most then return t end
    end
  end

  -- what the game asks for each form -----------------------------------------------------------------------------------
  local ways, levels = {}, {} -- ways[to] = { { from, level, needs }, ... }; levels[stage] = the levels asked for it
  local function way(from, to, level, needs)
    ways[to] = ways[to] or {}
    table.insert(ways[to], { from = from, level = level, needs = needs })
    local s = Evolve.step(content, to)
    levels[s] = levels[s] or {}
    table.insert(levels[s], level)
  end
  -- Without the DigiPlates of Lost Evolution that lie on the way in its trees
  local function own(e)
    local on, out = {}, {}
    for _, thing in ipairs(e.path or {}) do
      on[thing] = true
    end
    for _, n in ipairs(e.needs) do
      local c = game.conditions[n.type]
      if not (c and c.what == "set" and on[n.value]) then out[#out + 1] = n end
    end
    return out
  end
  local function recipes(from, list)
    for _, r in ipairs(list or {}) do
      local level, rest = 1, {}
      for _, n in ipairs(r.needs) do
        if n.type == 1 then
          level = n.value
        elseif n.type ~= 0 then
          rest[#rest + 1] = n
        end
      end
      way(from, r.id, level, rest)
    end
  end
  local ids, plain = {}, {}
  for id, sp in pairs(species) do
    if sp.base and not sp.boss then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    for _, e in ipairs(species[id].evolutions) do
      way(id, e.target, e.level, own(e))
      plain[e.target] = true
    end
  end
  for _, id in ipairs(ids) do
    for _, list in ipairs({ lab.dna[id] or {}, lab.armor[id] or {} }) do
      for _, r in ipairs(list) do
        if not plain[r.id] then recipes(id, { r }) end -- a form that only the lab makes
      end
    end
  end

  local function asked(to)
    local best
    for _, w in ipairs(ways[to] or {}) do
      if w.from == species[to].degeneratesTo then return w.level, w.needs end
      if not best or w.level < best.level then best = w end
    end
    if best then return best.level, best.needs end
    local l = levels[Evolve.step(content, to)]
    if not l then return species[to].base.level or 1, {} end
    table.sort(l)
    return l[math.floor(#l / 2) + 1], {}
  end

  -- new lines ---------------------------------------------------------------------------------------------------------
  local lines, origins = {}, {} -- lines[from] = { { target, with }, ... }, origins[to] = { from, ... }
  local function made(list, to) -- by the lab
    for _, r in ipairs(list or {}) do
      if r.id == to then return true end
    end
    return false
  end
  local function has(id, to) -- the game's own line
    for _, e in ipairs(species[id].evolutions) do
      if e.target == to then return true end
    end
    return false
  end
  local function partner(name, to)
    local two = mod.joined[to]
    return two and (two[1] == name and two[2] or two[1])
  end
  for _, id in ipairs(ids) do
    for _, name in ipairs(mod.lines[who[id]] or {}) do
      local other = partner(who[id], name)
      for _, to in ipairs(numbers[name] or {}) do
        local up = Evolve.step(content, to) - Evolve.step(content, id)
        if (up > 0 or up == 0 and Evolve.step(content, to) >= 4) and (not other or numbers[other]) then
          lines[id], origins[to] = lines[id] or {}, origins[to] or {}
          local with = other and numbers[other][1]
          local there = made(lab.armor[id], to) or with and (made(lab.dna[id], to) or made(lab.dna[with], to))
          if not there or has(id, to) then table.insert(lines[id], { target = to, with = with }) end
          table.insert(origins[to], id)
        end
      end
    end
  end

  local function needs(from, line)
    local level, list = asked(line.target)
    local out, owned = {}, kind("owned")
    for _, n in ipairs(list) do
      local c = game.conditions[n.type]
      local whom = c and (c.what == "owned" or c.what == "known") and n.value -- not itself, and its partner only once
      whom = whom and (whom == from or whom == line.target or whom == line.with)
      if n.type ~= 0 and not whom then out[#out + 1] = n end
    end
    if line.with and owned then out[#out + 1] = { type = owned, value = line.with } end
    return level, #out > 0 and out or FREE
  end

  for _, id in ipairs(ids) do
    if lines[id] then
      local before, out = {}, {}
      for _, e in ipairs(species[id].evolutions) do
        before[e.target] = e
      end
      for _, e in ipairs(species[id].evolutions) do
        if not (who[e.target] and origins[e.target]) then out[#out + 1] = e end -- nothing instead of it
      end
      for _, line in ipairs(lines[id]) do
        local e = before[line.target]
        if not e then
          local level, list = needs(id, line)
          e = { target = line.target, level = level, needs = list }
        end
        out[#out + 1] = e
      end
      add.set(species[id], "evolutions", out)
    end
  end

  -- the ways back -----------------------------------------------------------------------------------------------------
  local from, back = {}, {} -- from[to] = { [id] = line }; back[id] = what Lost Evolution asks for going back to it
  for _, id in ipairs(ids) do
    for _, e in ipairs(species[id].evolutions) do
      from[e.target] = from[e.target] or {}
      from[e.target][id] = e
    end
    for _, b in ipairs(species[id].before or {}) do
      back[b.id] = back[b.id] or b
    end
  end
  for _, to in ipairs(ids) do
    local sp, list = species[to], origins[to]
    if list then
      local old, new = sp.degeneratesTo, nil
      if not (old and from[to] and from[to][old]) then
        for _, id in ipairs(list) do
          local up = Evolve.step(content, to) - Evolve.step(content, id)
          if not new and up == 1 then new = id end
        end
      end
      if new then
        add.set(sp, "degeneratesTo", new)
        if sp.degenerateNeeds then
          local out = {}
          for i, n in ipairs(sp.degenerateNeeds) do
            local c = game.conditions[n.type]
            local whom = c and (c.what == "owned" or c.what == "known") and n.value == old
            out[i] = whom and { type = n.type, value = new } or n
          end
          add.set(sp, "degenerateNeeds", out)
        end
      end
      if game.evolve.near then -- Lost Evolution lists all of them
        local out, there = {}, {}
        for _, b in ipairs(sp.before or {}) do
          if from[to] and from[to][b.id] then
            out[#out + 1], there[b.id] = b, true
          end
        end
        for _, id in ipairs(list) do
          if not there[id] and from[to] and from[to][id] then
            local b = back[id]
            out[#out + 1] = { id = id, level = b and b.level or 1, needs = b and own(b) or FREE }
          end
        end
        add.set(sp, "before", out)
      end
    end
  end
end
