-- Digivolution condition types (dat/sk): text with %s for the value.
-- scale: the ROM stores the value divided by this. ref: the value is an item or species id.
-- what: what is compared, see E.need in src/evolve.lua; race: whose EXP; most: the value is the highest allowed.
return {
  [2] = { what = "exp", race = 0, text = "Dragon EXP >= %s", scale = 10 },
  [3] = { what = "exp", race = 1, text = "Beast EXP >= %s", scale = 10 },
  [4] = { what = "exp", race = 2, text = "Aquan EXP >= %s", scale = 10 },
  [5] = { what = "exp", race = 3, text = "Bird EXP >= %s", scale = 10 },
  [6] = { what = "exp", race = 4, text = "Insect EXP >= %s", scale = 10 },
  [7] = { what = "exp", race = 5, text = "Machine EXP >= %s", scale = 10 },
  [8] = { what = "exp", race = 6, text = "Dark EXP >= %s", scale = 10 },
  [9] = { what = "exp", race = 7, text = "Holy EXP >= %s", scale = 10 },
  [10] = { what = "exp", text = "Total EXP >= %s", scale = 10 },
  [11] = { what = "atk", text = "Attack >= %s" },
  [12] = { what = "def", text = "Defense >= %s" },
  [13] = { what = "spirit", text = "Spirit >= %s" },
  [14] = { what = "aptitude", text = "Aptitude >= %s" },
  [15] = { what = "stress", text = "Stress >= %s%%" },
  [16] = { what = "stress", most = true, text = "Stress <= %s%%" },
  [17] = { what = "loyalty", text = "Friendship >= %s%%" },
  [18] = { what = "loyalty", most = true, text = "Friendship <= %s%%" },
  [19] = { what = "item", text = "has item %s", ref = "item" },
  [20] = { what = "owned", text = "has Digimon in party %s", ref = "species" },
  [21] = { what = "known", text = "has befriended %s", ref = "species" },
  [22] = { what = "always" },                       -- the program lets it pass
  [23] = { what = "time", text = "Play time >= %s h" },
}
