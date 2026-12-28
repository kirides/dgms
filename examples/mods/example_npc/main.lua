-- People. The place and the numbers x and y: the performance display (F3, all numbers) says where you stand.
-- mod.flags has a name for all that happens in the story: data/games/<game>/flags.lua.
local mod = ...
-- What differs from game to game
local here = ({
  dwds = { place = 5, x = 214, y = 196, look = 31, gift = "HP Full S" },
  dawn = { place = 4, x = 200, y = 110, look = 24, face = 1546, gift = "Full DigiarS" },
  dusk = { place = 26, x = 200, y = 110, look = 24, face = 1546, gift = "Full DigiarS" },
  lostevo = { place = 2020, x = 610, y = 220, look = 303, face = 1909, gift = "Medicine Ω" },
})[mod.game]
local GARDENER = {
  place = here.place,
  x = here.x,
  y = here.y,
  look = here.look,
  face = here.face and mod.games[mod.game].npc_portrait(here.face), -- beside the words
  facing = "down",
  name = { en = "Gardener", de = "Gärtnerin" },
}

-- Somebody at the same spot with the same looks who says something else is another entry with other `needs`
local function gardener(needs, words)
  local who = { needs = needs, words = words }
  for k, v in pairs(GARDENER) do
    who[k] = v
  end
  mod.npc(who)
end

gardener({ { flag = mod.flags.RANK_BRONZE, is = false } }, {
  { en = "These flowers grow from data, did you know?", de = "Die Blumen hier wachsen aus Daten, wusstest du das?" },
  { en = "Come back when you are a real tamer!", de = "Komm wieder, wenn du ein richtiger Tamer bist!" },
})
gardener({ { flag = mod.flags.RANK_BRONZE }, { flag = mod.flags.STORY_DONE, is = false } }, {
  { en = "A Bronze Tamer! My tulips salute you.", de = "Ein Bronze-Tamer! Meine Tulpen salutieren." },
})

-- With a function: what it returns is said instead of `words`. It gets the state of the game.
mod.npc({
  place = GARDENER.place,
  x = GARDENER.x,
  y = GARDENER.y,
  look = GARDENER.look,
  face = GARDENER.face,
  name = GARDENER.name,
  needs = { { flag = mod.flags.STORY_DONE } },
  talk = function(state)
    local mine = mod.data(state) -- kept in the save
    mine.visits = (mine.visits or 0) + 1
    if mine.visits == 1 and mod.give(state, here.gift) > 0 then
      return { en = "The hero, here! Take this.", de = "Der Held, hier! Nimm das." }
    end
    return { en = "You have come " .. mine.visits .. " times now.", de = "Schon " .. mine.visits .. " Mal da." }
  end,
})

-- A Digimon stands there just as well
mod.npc({
  place = here.place,
  x = here.x + 24,
  y = here.y + 10,
  look = "Floramon",
  facing = "left",
  words = { en = "Flora!", de = "Flora!" },
})
