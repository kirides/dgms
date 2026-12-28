-- The move a Digimon is known for, which its figure shows with an animation of its own where a resource pack has one
-- ("special", see src/modding/art.lua). Dawn and Dusk mark it: each has one that it always knows. For Digimon World DS
-- data/games/dwds/ownmoves.lua has those that are its own in Dawn as well. For all others it is the attack that the
-- fewest can learn, and of several the one that is learned last.
local M = {}
local known = setmetatable({}, { __mode = "k" }) -- of a content: { [species] = skill }

local function skillsOf(species) return species and species.base and species.base.skills or {} end

local function all(content)
  local learn, out = {}, {}
  for _, s in pairs(content.species or {}) do
    if type(s) == "table" then
      for _, k in ipairs(skillsOf(s)) do
        learn[k.id] = (learn[k.id] or 0) + 1
      end
    end
  end
  local listed = content.game and content.game.ownMoves or {}
  for id, s in pairs(content.species or {}) do
    local best, from
    for _, k in ipairs(type(s) == "table" and skillsOf(s) or {}) do
      local skill = content.skills and content.skills[k.id]
      local rank = k.own and 0 or k.id == listed[id] and 1 or skill and skill.kind == 0 and 1 + learn[k.id]
      if rank and (not best or rank < from or rank == from and (k.level or 0) >= (best.level or 0)) then
        best, from = k, rank
      end
    end
    out[id] = best and best.id
  end
  return out
end

-- Is this skill the one that species id is known for?
function M.is(content, id, skill)
  known[content] = known[content] or all(content)
  return skill ~= nil and skill.id ~= nil and known[content][id] == skill.id
end

return M
