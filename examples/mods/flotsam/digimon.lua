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

-- The stranded one, and what it becomes -------------------------------------------------------------------------------

mod.digimon({
  id = "driftmon",
  like = "Gomamon",
  name = "Driftmon",
  text = { en = "Its house is a bottle. Its home is gone.", de = "Sein Haus ist eine Flasche. Seine Heimat ist weg." },
  level = 5,
  skills = { { "wet_greeting", level = 1 }, { "tide", level = 18 } },
  guards = { faded = 50 },
  wild = false, -- there is only one
  walker = walker("driftmon.png", 24, 3),
  picture = fighter("driftmon_battle.png", 72, 64),
  face = face("driftmon_face.png"),
})

mod.digimon({
  id = "harbormon",
  like = "Ikkakumon",
  name = "Harbormon",
  text = {
    en = "Room for everybody who has drifted long enough.",
    de = "Platz für alle, die lang genug getrieben sind.",
  },
  level = 20,
  tint = { hue = 120, light = 1.05 },
  skills = { { "wet_greeting", level = 1 }, { "tide", level = 1 }, { "Triple Wave", level = 35 } },
  guards = { faded = true },
  wild = false,
})
mod.evolution({ from = "driftmon", to = "harbormon", level = 22, needs = { { item = "bottle" } } })
mod.evolution({ from = "harbormon", to = "Zudomon", level = 42 })

-- Who is against them -------------------------------------------------------------------------------------------------

mod.digimon({
  id = "crumbmon",
  like = "Pagumon",
  name = "Crumbmon",
  text = { en = "What is left when something was wiped away.", de = "Was übrig bleibt, wenn etwas ausgewischt wurde." },
  tint = { hue = 60, light = 1.2 },
  skills = { { "rub_out", level = 1 } },
  wild = {
    level = 13,
    exp = 30,
    money = 40,
    stats = { hp = 190, attack = 90, defense = 32, speed = 70 },
    skills = { "rub_out" },
    drops = { { "piece", percent = 40 } },
  },
})
for _, other in ipairs({ "Lalamon", "Woodmon" }) do -- Chip Forest and Register Jungle
  mod.encounter({ digimon = "crumbmon", with = other, percent = 20 })
end
for _, small in ipairs({ "Betamon", "Hyokomon", "Salamon" }) do -- Packet Coast, chapter 1
  mod.drop({ digimon = small, item = "piece", percent = 40 })
end

mod.digimon({
  id = "wipemon",
  like = "Guardromon",
  name = "Wipemon",
  text = { en = "Twice a day, whether it is dirty or not.", de = "Zweimal am Tag, ob es schmutzig ist oder nicht." },
  tint = { hue = 300, light = 1.15 },
  skills = { { "rub_out", level = 1 }, { "Normal Missile", level = 1 } },
  wild = {
    level = 28,
    exp = 700,
    money = 1200,
    stats = { hp = 2900, attack = 205, defense = 72, speed = 120 },
    skills = { { "rub_out", weight = 60 }, { "Normal Missile", weight = 40 } },
  },
})

mod.digimon({
  id = "blankmon",
  like = "Andromon",
  name = "Blankmon",
  text = {
    en = "Tidies up what nobody remembers. It has never been told to stop.",
    de = "Räumt weg, woran sich keiner erinnert. Nie hat ihm jemand gesagt, dass es genug ist.",
  },
  resist = { Water = 250 },
  skills = { { "rub_out", level = 1 }, { "clean_slate", level = 1 } },
  guards = { faded = true },
  wild = {
    level = 52,
    exp = 2600,
    money = 5000,
    stats = { hp = 9500, attack = 430, defense = 230, speed = 210 },
    skills = { { "rub_out", weight = 70 }, { "clean_slate", weight = 30 } },
  },
  walker = walker("blankmon.png", 44, 4),
  picture = fighter("blankmon_battle.png", 144, 120),
  face = face("blankmon_face.png"),
})
