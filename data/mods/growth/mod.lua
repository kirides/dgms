-- "Natural Growth": now and then one of the Digimon in a random encounter has digivolved. How far depends on how far the
-- player is, told by the tamer rank. What is done with this: src/mods/growth.lua.
return {
  id = "growth",
  game = { "dwds", "dawn", "dusk", "lostevo" },
  run = "src.mods.growth",

  -- By tamer rank, from 0 (Normal Tamer) to 5 (Tamer King, Legend Tamer)
  chance = { [0] = 10, 12, 14, 16, 18, 20 }, -- battles in 100 in which one has digivolved
  -- The stage it has then. As far as the ranks 0 to 2 can handle a Digimon in World DS and Dawn (`obeys` in
  -- data/games/<id>/evolve.lua): Rookie, Champion, Ultimate, and Mega from Gold Tamer on.
  stage = { [0] = 1, 2, 3, 4, 4, 4 },
  below = 5, -- its level is at most this much below that of the team ...
  top = 60, -- ... but the team lifts it no higher than this, or than what its form needs to digivolve into it
  -- Games that count stages in their own way. Lost Evolution: 2 is Rookie, 5 Mega, 6 what comes after it
  stages = { lostevo = { [0] = 2, 3, 4, 5, 5, 6 } },
}
