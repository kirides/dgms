-- Bosses that were beaten can be fought again: with each day on the farm one of them comes back to its place. What is
-- done with this: src/mods/rematch.lua. The tables of the bosses come from tools/bosses.lua.
return {
  id = "rematch",
  game = { "dwds", "dawn", "dusk" },
  run = "src.mods.rematch",
  bosses = { dwds = "data.mods.rematch.dwds", dawn = "data.mods.rematch.dawn", dusk = "data.mods.rematch.dusk" },
  most = 3, -- so many wait at a time, each in another area
  levels = 1, -- it rises by so many with each rematch, and stats, EXP and bits rise as the game has them by level
  stronger = 1.15, -- on top of that: stats, EXP and bits, for each rematch
  grows = 4, -- it digivolves after so many victories in rematches, and again after as many more
  -- ... but not before so many beaten bosses are on the stage of the new form, and as many on the level it needs. By stage:
  -- Rookie, Champion, Ultimate, Mega. In World DS that makes Ultimates from Silver Tamer on and Megas from Gold.
  common = { 2, 2, 2, 5 },
  reach = 12, -- px further than others it can be spoken to, since it does not block the way
  slot = 47, -- of the person in the field; scripts use the low numbers
  near = { 28, 24 }, -- px: whoever stands this near its place has it
}
