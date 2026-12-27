-- Pictures of games the player has: nothing of them is in this mod. mod.lua says uses = { "dawn" }, so the launcher
-- asks for Dawn when it is not imported. dwds, dusk and lostevo work the same way; the one that runs is always there.
local mod = ...
-- Where they stand
local here = ({
  dwds = { place = 2, x = 184, y = 208 },
  dusk = { place = 26, x = 354, y = 222 },
  lostevo = { place = 2020, x = 250, y = 380 },
})[mod.game]
local dawn, own = mod.games.dawn, mod.games[mod.game]

mod.npc({
  place = here.place,
  x = here.x,
  y = here.y,
  look = dawn.npc_sprite(3), -- tools/modlists.lua draws all of them with their numbers
  face = dawn.portrait("Coronamon"),
  name = { en = "Visitor from Dawn", de = "Gast aus Dawn" },
  words = { { en = "So this is your Digital World!", de = "Das ist also eure Digiwelt!" } },
})

-- Map, battle and menu picture at once
mod.digimon({
  id = "sunny",
  name = "Sunnymon",
  like = "Agumon",
  text = { en = "Came along with the visitor.", de = "Kam mit dem Gast hierher." },
  look = dawn.digimon("Coronamon"),
})
mod.evolution({ from = "Koromon", to = "sunny", level = 9 })

-- The game that runs, in other colours
mod.npc({
  place = here.place,
  x = here.x + 24,
  y = here.y - 8,
  look = own.digimon_sprite("Agumon", { hue = 200 }),
  name = { en = "Blue Agumon", de = "Blaues Agumon" },
  words = { { en = "I fell into a paint pot.", de = "Ich bin in einen Farbtopf gefallen." } },
})
