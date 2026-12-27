-- Wild Digimon somewhere else. In World DS a battle has a fixed group, and each new one makes the others a bit rarer.
local mod = ...

-- Wherever another one lives: every tenth battle is one with two of them
mod.encounter({ digimon = "Penguinmon", with = "Betamon", percent = 10, count = 2 })

-- In the parts of the world with these numbers; tools/modlists.lua lists the groups and their areas
mod.encounter({ digimon = "Kumamon", areas = { 3, 4, 5 }, percent = 8 })

-- In exactly these groups
mod.encounter({ digimon = "Tentomon", groups = { 27, 30, 32 }, percent = 15, count = 3 })
