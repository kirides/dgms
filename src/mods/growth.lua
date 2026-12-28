-- Mod "growth": in random encounters one of the enemies can have digivolved. Numbers: data/mods/growth/mod.lua. The
-- seed of the playthrough says into which form, so a species grows the same way each time at the same rank.
local Grown = require("src.grown")
local Seed = require("src.seed")
local clamp = require("src.num").clamp

return function(add)
  local mod = add.mod
  local stages = mod.stages[add.content.game.id] or mod.stage

  -- What enemy m becomes: a form of the stage `most`, or of the highest one below it that its line has. nil: none
  local function form(state, content, m, most)
    local sp = content.species[m.id]
    if m.parts or sp.boss and not sp.of then return nil end -- in Lost Evolution every enemy has a record of its own
    local list, highest = {}, 0
    for _, f in ipairs(Grown.later(content, m.id, most)) do
      if f.stage > highest then
        list, highest = {}, f.stage
      end
      if f.stage == highest then list[#list + 1] = f.id end
    end
    return Seed.pick(state, list, "growth", Grown.kind(content, m.id), most)
  end

  -- Its level: not more than mod.below under the mean of the team, but the team lifts it only up to mod.top, or up to
  -- the level at which one digivolves into that form if that is higher. One that is above that already keeps its own.
  local function level(state, content, to)
    local sum, party = 0, state.party or {}
    for _, m in ipairs(party) do
      sum = sum + m.level
    end
    if #party == 0 then return 1 end
    return math.min(math.floor(sum / #party) - mod.below, math.max(mod.top, Grown.needs(content, to) or 0))
  end

  add.hook("enemies", function(state, content, wild, enemies, rng)
    local rank = clamp(state.rank or 0, 0, 5)
    if wild.fixed or rng(100) > mod.chance[rank] then return end
    local can = {}
    for i, m in ipairs(enemies) do
      local to = form(state, content, m, stages[rank])
      if to then can[#can + 1] = { at = i, to = to } end
    end
    if #can == 0 then return end
    local one = can[rng(#can)]
    enemies[one.at] = Grown.wild(content, enemies[one.at].id, one.to, rng, level(state, content, one.to))
  end)
end
