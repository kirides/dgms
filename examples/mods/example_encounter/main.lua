-- Wild Digimon somewhere else. In World DS a battle has a fixed group, so `count` says how many come; in the other
-- games each one is drawn on its own. Every new one makes the others a bit rarer.
local mod = ...
-- What differs from game to game
local here = ({
  dwds = { cold = "Penguinmon", with = "Betamon", areas = { 3, 4, 5 }, groups = { 27, 30, 32 } },
  dawn = { cold = "Penguinmon", with = "Betamon", groups = { 8, 9 } },
  dusk = { cold = "Penguinmon", with = "Betamon", groups = { 8, 9 } },
  lostevo = { cold = "Gomamon", with = "Betamon", groups = { 2061, 2062, 2063 } },
})[mod.game]

-- Wherever another one lives: every tenth battle is one with two of them
mod.encounter({ digimon = here.cold, with = here.with, percent = 10, count = 2 })

-- In exactly these groups; tools/modlists.lua lists them. In Lost Evolution they have the numbers of the places.
mod.encounter({ digimon = "Tentomon", groups = here.groups, percent = 15, count = 3 })

-- World DS also has parts of the world with a number each
if here.areas then mod.encounter({ digimon = "Kumamon", areas = here.areas, percent = 8 }) end
