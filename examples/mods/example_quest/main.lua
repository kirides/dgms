-- Quests: somebody asks, one accepts, does it and comes back. The second one waits for the first.
local mod = ...
-- What differs from game to game
local here = ({
  dwds = {
    place = 3,
    x = 257,
    y = 317,
    look = 33,
    first = "FARM_NAMED",
    second = "DIGI_CAKE_ASKED",
    from = { "Koromon", "Tsunomon", "Tanemon" },
    forest = "Data Forest",
    snack = "HP Chip S",
    prize = "Speed Ring α",
  },
  dawn = {
    place = 4,
    x = 452,
    y = 298,
    look = 26,
    face = 1548,
    first = "FARM_RECEIVED",
    second = "FIRST_MISSION_DONE",
    from = { "Kokomon", "Gummymon", "Tanemon" },
    forest = "Chip Forest",
    snack = "Digiar150S",
    prize = "Speed Ringα",
  },
  dusk = {
    place = 26,
    x = 452,
    y = 298,
    look = 26,
    face = 1548,
    first = "FARM_RECEIVED",
    second = "FIRST_MISSION_DONE",
    from = { "Kokomon", "Gummymon", "Tanemon" },
    forest = "Chip Forest",
    snack = "Digiar150S",
    prize = "Speed Ringα",
  },
  lostevo = {
    place = 2021,
    x = 575,
    y = 85,
    look = 304,
    face = 1910,
    first = "QUESTS_OPEN",
    second = "HOLE_FOUND",
    from = { "Gigimon", "Salamon", "Hyokomon" },
    forest = "Packet Coast",
    snack = "Bandage",
    prize = "Veteran Guard",
  },
})[mod.game]
local BAKER = {
  place = here.place,
  x = here.x,
  y = here.y,
  look = here.look,
  face = here.face and mod.games[mod.game].npc_portrait(here.face), -- beside the words
  facing = "down",
  name = { en = "Baker", de = "Bäcker" },
}

mod.item({
  id = "flour",
  name = { en = "Wild Flour", de = "Wildes Mehl" },
  text = { en = "Found in " .. here.forest .. ".", de = "Gibt es in " .. here.forest .. "." },
  effect = "none",
})
for _, name in ipairs(here.from) do
  mod.drop({ digimon = name, item = "flour", percent = 50 })
end

mod.quest({
  id = "flour",
  title = { en = "Flour for the Baker", de = "Mehl für den Bäcker" },
  text = {
    en = "Little Digimon in " .. here.forest .. " have flour.",
    de = "Kleine Digimon in " .. here.forest .. " haben Mehl.",
  },
  giver = BAKER,
  needs = { { flag = mod.flags[here.first] } }, -- not before one has got so far
  goals = { { bring = "flour", count = 3 } },
  reward = { money = 300, points = 5, items = { { here.snack, count = 3 } } },
  words = {
    ask = { en = "I am out of flour. Get me three bags?", de = "Mir fehlt Mehl. Holst du mir drei Beutel?" },
    accept = { en = "Look in " .. here.forest .. "!", de = "Schau in " .. here.forest .. "!" },
    busy = { en = "No flour, no bread.", de = "Ohne Mehl kein Brot." },
    done = { en = "Now I can bake again!", de = "Jetzt kann ich wieder backen!" },
    thanks = { en = "Smell that? Fresh bread!", de = "Riechst du das? Frisches Brot!" },
  },
})

-- The quest before is done, and so far in the story. `stays = false`: gone when this one is done, as the first giver
-- stands at the same spot and stays.
local THIEVES = {
  place = here.place,
  x = here.x + 24,
  y = here.y,
  look = "Goburimon",
  stays = false,
  name = { en = "Hungry Goburimon", de = "Hungriges Goburimon" },
}
mod.quest({
  id = "thieves",
  title = { en = "Bread Thieves", de = "Brotdiebe" },
  text = { en = "Somebody has to tell the others off.", de = "Jemand muss den anderen die Meinung sagen." },
  giver = THIEVES,
  needs = { { quest = "flour" }, { flag = mod.flags[here.second] } },
  goals = {
    { defeat = "Goburimon", count = 4 },
    { level = 10 },
    -- a goal of your own, with the words that say it
    {
      test = function(state) return state.money >= 500 end,
      text = { en = "Have 500 bits for a loaf", de = "500 Bits für ein Brot haben" },
    },
  },
  reward = { points = 10, items = { here.prize } },
  words = {
    ask = { en = "The others steal bread! Stop them?", de = "Die anderen klauen Brot! Hältst du sie auf?" },
    done = { en = "No more stealing. I will buy mine.", de = "Schluss mit Klauen. Ich kaufe meins." },
  },
})
