-- What fights are made of: the sea against an eraser. Lost Evolution has no Spirit and elements of its own.
local mod = ...

-- Effects -------------------------------------------------------------------------------------------------------------

-- Parts of it are simply gone
mod.status({
  id = "faded",
  name = { en = "Faded", de = "Verblasst" },
  message = { en = "{1} is fading!", de = "{1} verblasst!" },
  turns = 3,
  stacks = 2,
  stats = { attack = "-10%", defense = "-10%" },
})

mod.status({
  id = "high_tide",
  name = { en = "High Tide", de = "Flut" },
  kind = "buff",
  turns = 3,
  each_turn = { hp = "+5%" },
  stats = { speed = "+15%" },
})

-- Skills --------------------------------------------------------------------------------------------------------------

mod.skill({
  id = "wet_greeting",
  name = { en = "Wet Greeting", de = "Nasser Gruß" },
  text = { en = "A splash from the bottle.", de = "Ein Schwall aus der Flasche." },
  element = "Water",
  power = 30,
  mp = 5,
  look = "Tear Bubble",
})

mod.skill({
  id = "tide",
  name = { en = "Tide", de = "Gezeiten" },
  text = { en = "Carries the team and brings back what faded.", de = "Trägt das Team und holt Verblasstes zurück." },
  kind = "support",
  target = "team",
  reach = "all",
  mp = 18,
  gives = { "high_tide" },
  cures = { "faded" },
})

mod.skill({
  id = "rub_out",
  name = { en = "Rub Out", de = "Ausradieren" },
  text = { en = "Takes a bit away, sometimes more.", de = "Nimmt etwas weg, manchmal mehr." },
  element = "None",
  power = 28,
  mp = 8,
  gives = { { "faded", chance = 35 } },
  look = "Nano Break",
})

-- The last boss: looks for the entry for a turn, wipes twice across everybody, and has to search again
mod.skill({
  id = "clean_slate",
  name = { en = "Clean Slate", de = "Reiner Tisch" },
  text = { en = "Nothing was ever here.", de = "Hier war nie etwas." },
  element = "None",
  power = 45,
  mp = 40,
  reach = "all",
  rounds = { charge = 1, times = 2, rest = 1, grows = 15 },
  gives = { { "faded", chance = 40 } },
  look = "Darkness Wave",
})

-- Items ---------------------------------------------------------------------------------------------------------------

local function icon(file) return { file = file, width = 16, height = 16 } end

mod.item({
  id = "piece",
  name = { en = "Picture Piece", de = "Bildstück" },
  text = { en = "Blue at the bottom, warm to the touch.", de = "Unten blau, und es fühlt sich warm an." },
  effect = "none",
  sell = 40,
  icon = icon("piece.png"),
})

mod.item({
  id = "bottle",
  name = { en = "Message Bottle", de = "Flaschenpost" },
  text = { en = '"Is anybody there?" No address.', de = '"Ist da wer?" Kein Absender.' },
  kind = "key",
  icon = icon("bottle.png"),
})

mod.item({
  id = "picture",
  name = { en = "Bottle Reef", de = "Flaschenriff" },
  text = { en = "The picture of a home, nearly whole.", de = "Das Bild von einem Zuhause, fast ganz." },
  kind = "key",
  icon = icon("picture.png"),
})

mod.item({
  id = "sea_salt",
  name = { en = "Sea Salt", de = "Meersalz" },
  text = { en = "Restores 150 HP and what has faded.", de = "Gibt 150 HP und Verblasstes zurück." },
  effect = "hp",
  value = 150,
  price = 250,
  cures = { "faded" },
  icon = icon("bottle.png"),
})
mod.sell({ item = "sea_salt" })

mod.equipment({
  id = "life_belt",
  slot = "armor",
  name = { en = "Life Belt", de = "Rettungsring" },
  text = { en = "Whoever wears it is hard to wipe away.", de = "Wer ihn trägt, lässt sich kaum auswischen." },
  level = 20,
  stats = { defense = 40, speed = 15 },
  guards = { faded = 75 },
})
