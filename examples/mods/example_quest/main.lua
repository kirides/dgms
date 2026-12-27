-- Quests: somebody asks, one accepts, does it and comes back. The second one waits for the first.
local mod = ...
local BAKER = { place = 3, x = 257, y = 317, look = 33, facing = "down", name = { en = "Baker", de = "Bäcker" } }

mod.item({
  id = "flour",
  name = { en = "Wild Flour", de = "Wildes Mehl" },
  text = { en = "Found in Data Forest.", de = "Gibt es in Data Forest." },
  effect = "none",
})
mod.drop({ digimon = "Koromon", item = "flour", percent = 50 })
mod.drop({ digimon = "Tsunomon", item = "flour", percent = 50 })
mod.drop({ digimon = "Tanemon", item = "flour", percent = 50 })

mod.quest({
  id = "flour",
  title = { en = "Flour for the Baker", de = "Mehl für den Bäcker" },
  text = { en = "Little Digimon in Data Forest have flour.", de = "Kleine Digimon in Data Forest haben Mehl." },
  giver = BAKER,
  needs = { { flag = mod.flags.FARM_NAMED } }, -- not before one has a farm
  goals = { { bring = "flour", count = 3 } },
  reward = { money = 300, points = 5, items = { { "HP Chip S", count = 3 } } },
  words = {
    ask = { en = "I am out of flour. Get me three bags?", de = "Mir fehlt Mehl. Holst du mir drei Beutel?" },
    accept = { en = "Look in Data Forest!", de = "Schau in Data Forest!" },
    busy = { en = "No flour, no bread.", de = "Ohne Mehl kein Brot." },
    done = { en = "Now I can bake again!", de = "Jetzt kann ich wieder backen!" },
    thanks = { en = "Smell that? Fresh bread!", de = "Riechst du das? Frisches Brot!" },
  },
})

-- The quest before is done, and so far in the story. `stays = false`: gone when this one is done, as the first giver
-- stands at the same spot and stays.
local THIEVES = {
  place = 3,
  x = 281,
  y = 317,
  look = "Goburimon",
  stays = false,
  name = { en = "Hungry Goburimon", de = "Hungriges Goburimon" },
}
mod.quest({
  id = "thieves",
  title = { en = "Bread Thieves", de = "Brotdiebe" },
  text = { en = "Somebody has to tell the others off.", de = "Jemand muss den anderen die Meinung sagen." },
  giver = THIEVES,
  needs = { { quest = "flour" }, { flag = mod.flags.DIGI_CAKE_ASKED } },
  goals = {
    { defeat = "Goburimon", count = 4 },
    { level = 10 },
    -- a goal of your own, with the words that say it
    {
      test = function(state) return state.money >= 500 end,
      text = { en = "Have 500 bits for a loaf", de = "500 Bits für ein Brot haben" },
    },
  },
  reward = { points = 10, items = { "Speed Ring α" } },
  words = {
    ask = { en = "The others steal bread! Stop them?", de = "Die anderen klauen Brot! Hältst du sie auf?" },
    done = { en = "No more stealing. I will buy mine.", de = "Schluss mit Klauen. Ich kaufe meins." },
  },
})
