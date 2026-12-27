-- Bosses stand on the map, talk, and fight when the player wants to.
local mod = ...
-- What differs from game to game
local here = ({
  dwds = {
    one = { place = 17, x = 290, y = 188, level = 12, after = "OGREMON_BEATEN", prize = "Horned Axe" },
    two = { place = 11, x = 306, y = 220 },
  },
  dawn = {
    one = { place = 73, x = 440, y = 130, level = 14, after = "FIRST_MISSION_DONE", prize = "Orc Dagger" },
    two = { place = 4, x = 620, y = 230 },
  },
  dusk = {
    one = { place = 73, x = 440, y = 130, level = 14, after = "FIRST_MISSION_DONE", prize = "Orc Dagger" },
    two = { place = 26, x = 620, y = 230 },
  },
  lostevo = {
    one = { place = 2063, x = 460, y = 200, level = 14, after = "HOLE_FOUND", prize = "Veteran Dagger" },
    two = { place = 2022, x = 620, y = 350 },
  },
})[mod.game]

-- One that is there once. Level and strength count for this fight only, wild ones of its kind stay as they are.
mod.boss({
  id = "log_boss",
  digimon = "Ogremon",
  place = here.one.place,
  x = here.one.x,
  y = here.one.y,
  facing = "left",
  level = here.one.level,
  strength = 2, -- times all its values
  needs = { { flag = mod.flags[here.one.after] } }, -- not at once
  reward = { money = 800, items = { here.one.prize } },
  words = {
    hello = { en = "You came this far? Now me!", de = "So weit bist du gekommen? Jetzt ich!" },
    won = { en = "Ugh. You may go on.", de = "Uff. Du darfst weiter." },
  },
})

-- Two at once who come back. `place` is where one stands in the row, 1 to 5.
mod.boss({
  id = "sparring",
  members = { { "Angemon", level = 30, place = 2 }, { "Devimon", level = 30, place = 4 } },
  look = "Angemon", -- who stands on the map
  place = here.two.place,
  x = here.two.x,
  y = here.two.y,
  returns = true,
  needs = { { flag = mod.flags.RANK_SILVER } },
  reward = { points = 5 },
  words = { hello = { en = "We train here. Join us?", de = "Wir trainieren hier. Machst du mit?" } },
})
