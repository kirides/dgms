-- Events: functions that are called when something happens, and values that stay in the save.
local mod = ...
local SNACK = ({ dwds = "HP Chip S", dawn = "Digiar150S", dusk = "Digiar150S", lostevo = "Bandage" })[mod.game]

mod.item({
  id = "medal",
  name = { en = "Walker's Medal", de = "Wandermedaille" },
  text = { en = "For a very long walk.", de = "Für einen sehr langen Weg." },
  kind = "key", -- cannot be used or sold
})

-- mod.data(state) is a table in the save that belongs to this mod
mod.on("step", function(state)
  local mine = mod.data(state)
  mine.steps = (mine.steps or 0) + 1 -- 60 a second, so do little here
  if mine.steps == 36000 and mod.give(state, "medal") > 0 then
    mod.say({ en = "10 minutes on foot! You got a medal.", de = "10 Minuten zu Fuß! Du bekommst eine Medaille." })
  end
end)

mod.on("day", function(state)
  mod.give(state, SNACK)
  mod.say({ en = "Something came in the mail.", de = "Es ist Post gekommen." })
end)

mod.on("defeated", function(state, enemy)
  local mine = mod.data(state)
  mine.beaten = (mine.beaten or 0) + 1
  -- numbers of Digimon can change from one day to the next: compare them, never keep them
  if enemy.id == mod.number("digimon", "Ogremon") then mine.ogres = (mine.ogres or 0) + 1 end
end)

-- The first turn of every battle: whoever is badly hurt gets a little back
mod.on("battle", function(state)
  for _, digimon in ipairs(state.party) do
    if digimon.hp > 0 and digimon.hp < digimon.stats.hp * 0.2 then
      digimon.hp = math.min(digimon.stats.hp, digimon.hp + 20)
    end
  end
end)

mod.on("place", function(state)
  local mine = mod.data(state)
  if state.flags[mod.flags.STORY_DONE] and not mine.greeted then
    mine.greeted = true
    mod.say({ en = "The world is safe. Thank you!", de = "Die Welt ist gerettet. Danke!" })
  end
end)
