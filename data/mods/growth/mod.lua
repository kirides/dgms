-- "Natural Growth": now and then one of the Digimon in a random encounter has digivolved. How far depends on how far the
-- player is, told by the tamer rank and the level. What is done with this: src/mods/growth.lua.
return {
  id = "growth",
  game = { "dwds", "dawn", "dusk", "lostevo" },
  run = "src.mods.growth",

  -- By tamer rank, from 0 (Normal Tamer) to 5 (Tamer King, Legend Tamer)
  chance = { [0] = 10, 12, 14, 16, 18, 20 }, -- battles in 100 in which one has digivolved
  -- The highest stage it can have then. In World DS, Champions are the rule in the wild until Silver Tamer is over;
  -- Ultimates take over from Gold Tamer on, soon followed by Megas.
  stage = { [0] = 1, 2, 2, 4, 4, 4 },
  -- The level from which a stage is common among the wild ones of a game. A lower one does not reach it, whatever the
  -- rank: the exams of Dawn and Dusk and the Colosseum of Lost Evolution can be far ahead of the story.
  common = {
    dwds = { [2] = 10, [3] = 35, [4] = 40 },
    dawn = { [2] = 20, [3] = 40, [4] = 50 },
    dusk = { [2] = 20, [3] = 40, [4] = 50 },
    lostevo = { [3] = 15, [4] = 30, [5] = 50, [6] = 60 },
  },
  below = 5, -- its level is at most this much below that of the team ...
  top = 60, -- ... but the team lifts it no higher than this, or than what its form needs to digivolve into it
  -- Games that count stages in their own way. Lost Evolution: 2 is Rookie, 5 Mega, 6 what comes after it
  stages = { lostevo = { [0] = 2, 3, 3, 5, 5, 6 } },
}
