-- Three with pictures of their own, three in other colours.
local mod = ...

local function walker(file, size, feet)
  return { file = file, width = size, height = size, ticks = 10, feet = { size / 2, size - feet }, body = { 14, 8 } }
end
-- Six pictures: three for standing, two for an attack, one for being hit
local function fighter(file, width, height)
  return {
    file = file,
    width = width,
    height = height,
    animations = { stand = { 1, 2, 3, 2, ticks = 14 }, attack = { 4, { 5, ticks = 28 }, 4 }, hurt = { 6 } },
  }
end
local function face(file) return { file = file, width = 24, height = 24 } end

-- The one the story is about, and what it becomes ---------------------------------------------------------------------

mod.digimon({
  id = "beepmon",
  like = "Hagurumon",
  name = "Beepmon",
  text = { en = "A radio signal that learned to walk.", de = "Ein Funksignal, das laufen gelernt hat." },
  stage = "rookie",
  race = "Machine",
  level = 5,
  stats = { hp = 150, mp = 90, attack = 45, defense = 45, spirit = 62, speed = 58 },
  aptitude = 30,
  resist = { Thunder = 700, Dark = 350 },
  skills = { { "beep", level = 1 }, { "radio_wave", level = 14 }, { "encore", level = 19 } },
  guards = { muted = 50 },
  wild = false, -- there is only one
  walker = walker("beepmon.png", 24, 3),
  picture = fighter("beepmon_battle.png", 64, 64),
  face = face("beepmon_face.png"),
})

mod.digimon({
  id = "tunemon",
  like = "Guardromon",
  name = "Tunemon",
  text = { en = "Its heart is a loudspeaker.", de = "Sein Herz ist ein Lautsprecher." },
  stage = "champion",
  race = "Machine",
  level = 20,
  stats = { hp = 420, mp = 260, attack = 110, defense = 120, spirit = 165, speed = 140 },
  aptitude = 45,
  resist = { Thunder = 800, Dark = 400 },
  skills = { { "radio_wave", level = 1 }, { "encore", level = 1 }, { "Thunderbolt", level = 30 } },
  guards = { muted = true },
  wild = false,
  walker = walker("tunemon.png", 32, 3),
  picture = fighter("tunemon_battle.png", 88, 80),
  face = face("tunemon_face.png"),
})
mod.evolution({
  from = "beepmon",
  to = "tunemon",
  level = 18,
  needs = { { item = "tuning_fork" }, { friendship = 50 } },
})
mod.evolution({ from = "tunemon", to = "HiAndromon", level = 42, needs = { { spirit = 300 }, { friendship = 80 } } })

-- Who is against them -------------------------------------------------------------------------------------------------

mod.digimon({
  id = "staticmon",
  like = "Hagurumon",
  name = "Staticmon",
  text = { en = "Lives between two stations.", de = "Lebt zwischen zwei Sendern." },
  tint = { hue = 200, light = 1.15 },
  skills = { { "white_noise", level = 1 } },
  wild = {
    level = 10,
    exp = 14,
    money = 45,
    stats = { hp = 130, attack = 64, defense = 50, spirit = 58, speed = 48 },
    skills = { "white_noise" },
    drops = { { "shard", percent = 40 } },
  },
})
-- Steamy Jungle has the areas 9 to 11
mod.encounter({ digimon = "staticmon", areas = { 9, 10, 11 }, percent = 15, count = 2 })
for _, small in ipairs({ "Koromon", "Tsunomon", "Tanemon", "Poyomon", "Betamon" }) do -- Data Forest, chapter 1
  mod.drop({ digimon = small, item = "shard", percent = 30 })
end

mod.digimon({
  id = "copycatmon",
  like = "Gatomon",
  name = "Copycatmon",
  text = { en = "Says everything twice, in your voice.", de = "Sagt alles zweimal, mit deiner Stimme." },
  tint = { hue = 90, red = 1.1, light = 0.85 },
  skills = { { "white_noise", level = 1 }, { "Bloody Claws", level = 1 } },
  wild = {
    level = 21,
    exp = 90,
    money = 400,
    stats = { hp = 950, attack = 92, defense = 78, spirit = 96, speed = 82 },
    skills = { { "white_noise", weight = 40 }, { "Bloody Claws", weight = 60 } },
  },
})

mod.digimon({
  id = "jammermon",
  like = "Guardromon",
  name = "Jammermon",
  text = { en = "Broadcasts nothing, on all channels.", de = "Sendet nichts, auf allen Kanälen." },
  tint = { hue = 230, light = 0.8 },
  skills = { { "white_noise", level = 1 }, { "Power Laser", level = 1 } },
  wild = {
    level = 45,
    exp = 600,
    money = 2500,
    stats = { hp = 2800, attack = 185, defense = 185, spirit = 150, speed = 120 },
    skills = { "white_noise", "Power Laser" },
  },
})

mod.digimon({
  id = "hushmon",
  like = "Myotismon",
  name = "Hushmon",
  text = {
    en = "Nobody ever listened to it, so nobody shall ever be heard.",
    de = "Ihm hat nie jemand zugehört. Darum soll niemand mehr gehört werden.",
  },
  race = "Dark",
  resist = { Dark = 800, Thunder = 350, Holy = 400 },
  skills = { { "hush", level = 1 }, { "great_silence", level = 1 } },
  guards = { muted = true },
  wild = {
    level = 51,
    exp = 1100,
    money = 4000,
    stats = { hp = 6200, attack = 200, defense = 205, spirit = 214, speed = 170 },
    skills = { { "hush", weight = 70 }, { "great_silence", weight = 30 } },
  },
  walker = walker("hushmon.png", 44, 4),
  picture = fighter("hushmon_battle.png", 144, 120),
  face = face("hushmon_face.png"),
})
