-- What fights are made of: silence against sound.
local mod = ...
local dwds = mod.games.dwds

-- Effects -------------------------------------------------------------------------------------------------------------

-- Without a voice there are no orders: loses some turns and does less
mod.status({
  id = "muted",
  name = { en = "Muted", de = "Stumm" },
  message = { en = "{1} makes no sound!", de = "{1} bringt keinen Ton heraus!" },
  turns = 2,
  stops = 35,
  stats = { spirit = "-20%" },
  wakes = 25,
})

mod.status({
  id = "in_tune",
  name = { en = "In Tune", de = "Im Takt" },
  kind = "buff",
  turns = 3,
  each_turn = { hp = "+4%" },
  stats = { speed = "+15%", spirit = "+15%" },
})

-- Skills --------------------------------------------------------------------------------------------------------------

mod.skill({
  id = "beep",
  name = { en = "Beep", de = "Piep" },
  text = { en = "One very high note.", de = "Ein sehr hoher Ton." },
  element = "Thunder",
  power = 24,
  mp = 4,
  look = "Thunder Ball",
})

mod.skill({
  id = "radio_wave",
  name = { en = "Radio Wave", de = "Radiowelle" },
  text = { en = "Reaches three enemies side by side.", de = "Erreicht drei Gegner nebeneinander." },
  element = "Thunder",
  power = 42,
  mp = 14,
  reach = 3,
  look = "Electro Shocker",
})

mod.skill({
  id = "encore",
  name = { en = "Encore", de = "Zugabe" },
  text = { en = "The team is in tune for 3 turns.", de = "Das Team ist 3 Runden im Takt." },
  kind = "support",
  target = "team",
  reach = "all",
  mp = 20,
  gives = { "in_tune" },
  cures = { "muted" },
})

mod.skill({
  id = "white_noise",
  name = { en = "White Noise", de = "Weißes Rauschen" },
  text = { en = "Drowns everything out, sometimes voices.", de = "Übertönt alles, manchmal auch Stimmen." },
  element = "Energy",
  power = 26,
  mp = 8,
  gives = { { "muted", chance = 20 } },
  look = "Electrify",
})

-- The last boss: one turn to breathe in, two to hit everybody, one to rest. That one is the time to heal.
mod.skill({
  id = "great_silence",
  name = { en = "Great Silence", de = "Große Stille" },
  text = { en = "The world holds its breath.", de = "Die Welt hält den Atem an." },
  element = "Dark",
  power = 60,
  mp = 40,
  reach = "all",
  rounds = { charge = 1, times = 2, rest = 1, grows = 15 },
  gives = { { "muted", chance = 25 } },
  look = "Darkness Zone",
})

mod.skill({
  id = "hush",
  name = { en = "Hush", de = "Pst" },
  text = { en = "Not another word.", de = "Kein Wort mehr." },
  element = "Dark",
  power = 70,
  mp = 12,
  gives = { { "muted", chance = 40 } },
  look = "Touch of Evil",
})

-- Items ---------------------------------------------------------------------------------------------------------------

local function icon(file) return { file = file, width = 16, height = 16 } end

mod.item({
  id = "shard",
  name = { en = "Signal Shard", de = "Signalsplitter" },
  text = { en = "It hums when you hold it to your ear.", de = "Es summt, wenn man es ans Ohr hält." },
  effect = "none",
  sell = 60,
  icon = icon("shard.png"),
})

mod.item({
  id = "radio",
  name = { en = "Pocket Radio", de = "Taschenradio" },
  text = { en = "Nera's voice comes out of it.", de = "Neras Stimme kommt heraus." },
  kind = "key",
  icon = icon("radio.png"),
})

mod.item({
  id = "tuning_fork",
  name = { en = "Tuning Fork", de = "Stimmgabel" },
  text = { en = "A small voice grows up with it.", de = "Damit wird eine kleine Stimme groß." },
  kind = "key",
  icon = icon("fork.png"),
})

mod.item({
  id = "throat_drops",
  name = { en = "Throat Drops", de = "Halsbonbons" },
  text = { en = "Restores 150 HP and the voice.", de = "Gibt 150 HP und die Stimme zurück." },
  effect = "hp",
  value = 150,
  price = 250,
  cures = { "muted" },
  icon = dwds.item_icon("Chocolate"),
})
mod.sell({ item = "throat_drops" })

mod.equipment({
  id = "headphones",
  slot = "ring",
  name = { en = "Headphones", de = "Kopfhörer" },
  text = { en = "Keeps noise out, half of the time.", de = "Hält Lärm ab, jedenfalls zur Hälfte." },
  level = 10,
  stats = { spirit = 8, speed = 6 },
  guards = { muted = 50 },
  icon = icon("headphones.png"),
})

mod.equipment({
  id = "studio_headphones",
  slot = "ring",
  name = { en = "Studio Phones", de = "Studiohörer" },
  text = { en = "Whoever wears them is never muted.", de = "Wer sie trägt, verstummt nie." },
  level = 30,
  stats = { spirit = 25, speed = 15 },
  resist = { Dark = 80 },
  guards = { muted = true },
  icon = icon("headphones.png"),
})
