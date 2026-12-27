-- Skills: an attack, a heal, one for the team, and one over several turns. Three Digimon of the game learn them.
local mod = ...
local fire = mod.game == "lostevo" and "Flame" or "Fire" -- what the element is called there

mod.skill({
  id = "ember_claw",
  name = { en = "Ember Claw", de = "Glutklaue" },
  text = { en = "Burns two enemies, sometimes confuses them.", de = "Verbrennt zwei Gegner, verwirrt sie manchmal." },
  element = fire,
  power = 38,
  mp = 9,
  reach = 2, -- so many places side by side
  effects = { { "confusion", chance = 20 } },
  look = "Pepper Breath", -- what it looks and sounds like
})

mod.skill({
  id = "soothing_dew",
  name = { en = "Soothing Dew", de = "Heilender Tau" },
  text = { en = "Heals the team and cures poison.", de = "Heilt das Team und nimmt Gift." },
  kind = "heal",
  target = "team",
  reach = "all",
  mp = 18,
  effects = { { "hp", value = "15%" }, { "cure_poison" } },
})

mod.skill({
  id = "war_cry",
  name = { en = "War Cry", de = "Kampfschrei" },
  text = { en = "The team hits harder for 3 turns.", de = "Das Team schlägt 3 Runden härter zu." },
  kind = "support",
  target = "team",
  reach = "all",
  mp = 12,
  turns = 3,
  effects = { { "attack", value = "20%" } },
})

-- Gets ready for one turn, strikes in three, each 20 % stronger than the one before, and rests for one
mod.skill({
  id = "ice_drill",
  name = { en = "Ice Drill", de = "Eisbohrer" },
  text = { en = "Digs deeper turn by turn.", de = "Bohrt sich Runde für Runde tiefer." },
  element = "Water",
  power = 30,
  mp = 24,
  rounds = { charge = 1, times = 3, rest = 1, grows = 20 },
  look = "Little Blizzard",
})

-- `skills` is the whole list of a Digimon, so take the one it has and add to it
local function learns(who, skill, level)
  local list = {}
  for i, s in ipairs(mod.get("digimon", who).base.skills) do
    list[i] = { s.id, level = s.level }
  end
  list[#list + 1] = { skill, level = level }
  mod.change("digimon", who, { skills = list })
end
learns("Agumon", "ember_claw", 5)
learns("Agumon", "war_cry", 8)
learns("Palmon", "soothing_dew", 6)
learns("Gabumon", "ice_drill", 10)
