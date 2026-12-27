-- Two with pictures of their own, three in other colours.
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

-- The courier, and what it becomes ------------------------------------------------------------------------------------

mod.digimon({
  id = "stampmon",
  like = "Patamon",
  name = "Stampmon",
  text = { en = "Knows every address, but not the way.", de = "Kennt jede Adresse, nur nicht den Weg." },
  stage = "rookie",
  level = 5,
  resist = { Wind = 800, Water = 300, Fire = 350 },
  skills = { { "express", level = 1 }, { "wax_seal", level = 24 } },
  guards = { blotted = 50 },
  wild = false, -- there is only one
  walker = walker("stampmon.png", 24, 3),
  picture = fighter("stampmon_battle.png", 72, 64),
  face = face("stampmon_face.png"),
})

mod.digimon({
  id = "parcelmon",
  like = "Aquilamon",
  name = "Parcelmon",
  text = { en = "Handle with care. It does, too.", de = "Vorsicht, zerbrechlich. Es ist auch vorsichtig." },
  stage = "champion",
  level = 24,
  tint = { hue = 190, light = 1.1 },
  resist = { Wind = 850, Water = 400 },
  skills = { { "express", level = 1 }, { "wax_seal", level = 1 }, { "Mega Twister", level = 40 } },
  guards = { blotted = true },
  wild = false,
})
mod.evolution({
  from = "stampmon",
  to = "parcelmon",
  level = 28,
  needs = { { item = "mail_bag" }, { friendship = 50 } },
})
mod.evolution({ from = "parcelmon", to = "Garudamon", level = 42 })

-- Who is against them -------------------------------------------------------------------------------------------------

mod.digimon({
  id = "blotmon",
  like = "Pagumon",
  name = "Blotmon",
  text = { en = "A drop that got away.", de = "Ein Tropfen, der entkommen ist." },
  tint = { hue = 330, light = 0.75 },
  skills = { { "ink_shot", level = 1 } },
  wild = {
    level = 22,
    exp = 40,
    money = 30,
    stats = { hp = 420, attack = 88, defense = 80, spirit = 84, speed = 82 },
    skills = { "ink_shot" },
    drops = { { "scrap", percent = 40 } },
  },
})
-- It lives next to who lives there already, from Limit Valley on
for _, other in ipairs({ "Shamamon", "Ninjamon" }) do
  mod.encounter({ digimon = "blotmon", with = other, percent = 20 })
end
for _, small in ipairs({ "Kokomon", "Gummymon", "Tanemon" }) do -- Chip Forest, chapter 1
  mod.drop({ digimon = small, item = "scrap", percent = 50 })
end

mod.digimon({
  id = "smudgemon",
  like = "Raremon",
  name = "Smudgemon",
  text = { en = "Read too much and understood nothing.", de = "Hat zu viel gelesen und nichts verstanden." },
  tint = { hue = 250, light = 0.8 },
  skills = { { "ink_shot", level = 1 }, { "Dark Blast", level = 1 } },
  wild = {
    level = 37,
    exp = 420,
    money = 900,
    stats = { hp = 2300, attack = 136, defense = 132, spirit = 128, speed = 112 },
    skills = { { "ink_shot", weight = 60 }, { "Dark Blast", weight = 40 } },
  },
})

mod.digimon({
  id = "inkwellmon",
  like = "Myotismon",
  name = "Inkwellmon",
  text = {
    en = "Every word ever written came out of a glass like this.",
    de = "Jedes geschriebene Wort kam aus so einem Glas.",
  },
  race = "Dark",
  resist = { Dark = 800, Water = 900, Light = 400, Fire = 350 },
  skills = { { "ink_shot", level = 1 }, { "crossed_out", level = 1 } },
  guards = { blotted = true },
  wild = {
    level = 50,
    exp = 1100,
    money = 3000,
    stats = { hp = 5400, attack = 176, defense = 172, spirit = 180, speed = 165 },
    skills = { { "ink_shot", weight = 70 }, { "crossed_out", weight = 30 } },
  },
  walker = walker("inkwellmon.png", 44, 4),
  picture = fighter("inkwellmon_battle.png", 144, 120),
  face = face("inkwellmon_face.png"),
})
