-- Bosses stand on the map, talk, and fight when the player wants to.
local mod = ...

-- One that is there once. Level and strength count for this fight only, wild ones of its kind stay as they are.
mod.boss({
  id = "log_boss",
  digimon = "Ogremon",
  place = 17,
  x = 290,
  y = 188,
  facing = "left",
  level = 12,
  strength = 2, -- times all its values
  needs = { { flag = mod.flags.OGREMON_BEATEN } }, -- after the one of the story
  reward = { money = 800, items = { "Horned Axe" } },
  words = {
    hello = { en = "You beat my brother? Now me!", de = "Du hast meinen Bruder besiegt? Jetzt ich!" },
    won = { en = "Ugh. It runs in the family.", de = "Uff. Liegt wohl in der Familie." },
  },
})

-- Two at once who come back. `place` is where one stands in the row, 1 to 5.
mod.boss({
  id = "sparring",
  members = { { "Angemon", level = 30, place = 2 }, { "Devimon", level = 30, place = 4 } },
  look = "Angemon", -- who stands on the map
  place = 11,
  x = 306,
  y = 220,
  returns = true,
  needs = { { flag = mod.flags.RANK_SILVER } },
  reward = { points = 5 },
  words = { hello = { en = "We train here. Join us?", de = "Wir trainieren hier. Machst du mit?" } },
})
