-- Pictures of games the player has: nothing of them is in this mod. mod.lua says uses = { "dawn" }, so the launcher
-- asks for Dawn when it is not imported. dusk and lostevo work the same way, and dwds is there anyway.
local mod = ...
local dawn, here = mod.games.dawn, mod.games.dwds

mod.npc({
  place = 2,
  x = 184,
  y = 208,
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
  place = 2,
  x = 208,
  y = 200,
  look = here.digimon_sprite("Agumon", { hue = 200 }),
  name = { en = "Blue Agumon", de = "Blaues Agumon" },
  words = { { en = "I fell into a paint pot.", de = "Ich bin in einen Farbtopf gefallen." } },
})
