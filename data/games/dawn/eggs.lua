-- DigiEggs of Dawn and Dusk. The conditions of parents and eggs: the jump table at 0x020351A8, other numbers than for
-- digivolving.
local S = require("data.games.dawn.sprites").egg
local need = {
  [2] = { what = "exp", race = 2, text = "Dragon EXP >= %s" },
  [3] = { what = "exp", race = 3, text = "Beast EXP >= %s" },
  [4] = { what = "exp", race = 6, text = "Aquan EXP >= %s" },
  [5] = { what = "exp", race = 4, text = "Bird EXP >= %s" },
  [6] = { what = "exp", race = 7, text = "InsectPlant EXP >= %s" },
  [7] = { what = "exp", race = 5, text = "Machine EXP >= %s" },
  [8] = { what = "exp", race = 1, text = "Dark EXP >= %s" },
  [9] = { what = "exp", race = 0, text = "Holy EXP >= %s" },
  [10] = { what = "exp", text = "Total EXP >= %s" },
  [11] = { what = "hp", text = "HP >= %s" },
  [12] = { what = "sp", text = "MP >= %s" },
  [13] = { what = "atk", text = "Attack >= %s" },
  [14] = { what = "def", text = "Defense >= %s" },
  [15] = { what = "spirit", text = "Spirit >= %s" },
  [16] = { what = "spd", text = "Speed >= %s" },
  [17] = { what = "aptitude", text = "Aptitude >= %s" },
  [20] = { what = "loyalty", text = "Friendship >= %s%%" },
  [21] = { what = "loyalty", most = true, text = "Friendship <= %s%%" },
}
for i, race in ipairs({ 2, 3, 6, 4, 7, 5, 1, 0 }) do
  need[21 + i] = { what = "race", of = race }
end
for i = 0, 7 do
  need[30 + i] = { what = "personality", of = i }
end

-- one certain species each, a list in the function (0x02101098)
-- stylua: ignore
local SPECIES = {
  0xA9, 0xB3, 0xDA, 0xCA, 0xE3, 0xBF, 0xC9, 0xB1, 0x13A, 0x12C, 0x1E3, 0x1A4, 0x1CB, 0xC0, 0xC1,
  0x1E6, 0x1E7, 0x13D, 0x12E, 0x147, 0x19E, 0x151, 0xF9, 0x1D5, 0x1C5, 0x1C4, 0x140, 0x1E8, 0x1EA, 0x10C,
}
for i, id in ipairs(SPECIES) do
  need[41 + i] = { what = "species", of = id }
end

return {
  table = 0x02101344,
  count = 64,
  conditions = need,
  usual = 9999,
  rare = { chance = 40, kind = 44 }, -- where nothing special fits, this kind may come instead (0x02034C90)
  born = { banner = S.banner, numbers = S.numbers, wait = 346 }, -- menu sprites of a new egg (0x020347BC), ticks before they show
  shell = 131, -- item left over
}
