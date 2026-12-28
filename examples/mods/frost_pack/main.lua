-- A tour through what a mod can add. docs/modding.md in the repository explains each part.
local mod = ...

-- Effects -------------------------------------------------------------------------------------------------------------

-- Frozen: loses three of four turns, is easier to hit hard, and a hit may break the ice
mod.status({
  id = "frozen",
  name = { en = "Frozen", de = "Gefroren" },
  message = { en = "{1} is frozen solid!", de = "{1} ist festgefroren!" },
  turns = 2,
  stops = 75,
  takes = 15,
  wakes = 30,
})

-- Frostbite: hurts after each turn, and adds up to three times
mod.status({
  id = "frostbite",
  name = { en = "Frostbite", de = "Frostbeulen" },
  kind = "debuff",
  turns = 4,
  stacks = 3,
  each_turn = { hp = "-4%" },
  stats = { speed = "-10%" },
})

mod.status({
  id = "ice_armor",
  name = { en = "Ice Armor", de = "Eispanzer" },
  kind = "buff",
  turns = 3,
  stats = { defense = "+30%" },
  resist = { Fire = -100 },
})

-- Skills --------------------------------------------------------------------------------------------------------------

mod.skill({
  id = "frost_bite",
  name = { en = "Frost Bite", de = "Frostbiss" },
  text = { en = "An icy bite. The cold stays.", de = "Ein eisiger Biss. Die Kälte bleibt." },
  element = "Water",
  power = 45,
  mp = 8,
  gives = { { "frostbite", chance = 60 }, { "frozen", chance = 15 } },
})

-- Takes one round to gather strength, then hits in two rounds, each harder, and has to rest after it
mod.skill({
  id = "avalanche",
  name = { en = "Avalanche", de = "Lawine" },
  text = {
    en = "Builds up, then rolls over all enemies twice.",
    de = "Baut sich auf und überrollt dann alle zweimal.",
  },
  element = "Water",
  power = 60,
  mp = 30,
  reach = "all",
  rounds = { charge = 1, times = 2, rest = 1, grows = 25 },
})

mod.skill({
  id = "ice_armor",
  name = { en = "Ice Armor", de = "Eispanzer" },
  text = { en = "Ice protects the whole team.", de = "Eis schützt das ganze Team." },
  kind = "support",
  target = "team",
  reach = "all",
  mp = 12,
  gives = { "ice_armor" },
})

-- Items ---------------------------------------------------------------------------------------------------------------

mod.item({
  id = "hot_tea",
  name = { en = "Hot Tea", de = "Heißer Tee" },
  text = { en = "Restores 80 HP and thaws whoever drinks it.", de = "Gibt 80 HP und taut auf, wer ihn trinkt." },
  effect = "hp",
  value = 80,
  price = 150,
  cures = { "frozen", "frostbite" },
  icon = { file = "tea.png", width = 16, height = 16, ticks = 12 }, -- four pictures beside each other: it steams
})
mod.sell({ item = "hot_tea" })

mod.equipment({
  id = "ice_ring",
  slot = "ring",
  name = { en = "Ice Ring", de = "Eisring" },
  text = { en = "Its wearer never freezes.", de = "Wer ihn trägt, friert nie ein." },
  level = 10,
  stats = { defense = 8, speed = 3 },
  resist = { Water = 60 },
  guards = { frozen = true, frostbite = 50 },
})

-- A Digimon -----------------------------------------------------------------------------------------------------------

mod.digimon({
  id = "frostgabumon",
  like = "Gabumon", -- all that is not said here is as it is there
  name = "Frostgabumon",
  text = { en = "A Gabumon from the far north.", de = "Ein Gabumon aus dem hohen Norden." },
  tint = { hue = -20, red = 0.75, blue = 1.25 }, -- its pictures in other colours
  stats = { hp = 140, attack = 60 },
  resist = { Water = 700, Fire = 350 },
  skills = { { "frost_bite", level = 1 }, { "ice_armor", level = 14 }, { "avalanche", level = 22 } },
  guards = { frozen = true },
  wild = { drops = { { "hot_tea", percent = 20 } } },
})
mod.evolution({ from = "Tsunomon", to = "frostgabumon", level = 8, needs = { { speed = 20 } } })
mod.evolution({ from = "frostgabumon", to = "Garurumon", level = 18 })
if mod.option("wild") then mod.encounter({ digimon = "frostgabumon", with = "Gabumon", percent = 20 }) end

-- People, a boss and a quest -------------------------------------------------------------------------------------------

local PLACE, X, Y = 1, 300, 300 -- the performance display (F3) shows where the player stands
mod.quest({
  id = "cold_feet",
  title = { en = "Cold Feet", de = "Kalte Füße" },
  text = { en = "Somebody freezes and needs tea.", de = "Jemand friert und braucht Tee." },
  giver = {
    place = PLACE,
    x = X,
    y = Y,
    facing = "down",
    name = { en = "Snow Watcher", de = "Schneewache" },
    look = { file = "watcher.png", width = 16, height = 24 }, -- lines: down, left, up, right
  },
  goals = { { defeat = "frostgabumon", count = 3 }, { bring = "hot_tea" } },
  reward = { money = 1000, items = { "ice_ring" } },
  words = {
    ask = {
      en = "Brrr... Frostgabumon are everywhere. Drive off three and bring me some tea?",
      de = "Brrr ... Überall Frostgabumon. Vertreibst du drei und bringst mir Tee?",
    },
    done = { en = "Ahh, warm at last!", de = "Ahh, endlich warm!" },
  },
})

mod.boss({
  id = "old_frost",
  digimon = "frostgabumon",
  place = PLACE,
  x = X + 40,
  y = Y,
  level = mod.option("boss") == "hard" and 40 or 20,
  strength = 2.5,
  needs = { { quest = "cold_feet" } }, -- comes when the quest is done
  reward = { items = { { "hot_tea", count = 5 } } },
  words = { hello = { en = "You sent my friends away!", de = "Du hast meine Freunde vertrieben!" } },
})

-- A rule of the game --------------------------------------------------------------------------------------------------

-- Frozen ones take half as much from fire. `original` is the function of the game, or of the mod before this one.
local FIRE = mod.element("Fire")
mod.override("damage", function(original, attacker, target, skill, ...)
  local damage, critical = original(attacker, target, skill, ...) -- damage is nil when it misses
  if damage and skill.element == FIRE and mod.afflicted(target, "frozen") then damage = math.floor(damage / 2) end
  return damage, critical
end)

-- And something each day
mod.on("day", function(state)
  local mine = mod.data(state) -- kept in the save
  mine.days = (mine.days or 0) + 1
  if mine.days % 7 == 0 and mod.give(state, "hot_tea") > 0 then
    mod.say({ en = "A cup of hot tea came in the mail.", de = "Eine Tasse heißer Tee kam mit der Post." })
  end
end)
