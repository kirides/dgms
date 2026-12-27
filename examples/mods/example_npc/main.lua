-- People. The place and the numbers x and y: the performance display (F3, all numbers) says where you stand.
-- mod.flags has a name for all that happens in the story of World DS: data/games/dwds/flags.lua.
local mod = ...
local GARDENER =
  { place = 5, x = 214, y = 196, look = 31, facing = "down", name = { en = "Gardener", de = "Gärtnerin" } }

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
  name = GARDENER.name,
  needs = { { flag = mod.flags.STORY_DONE } },
  talk = function(state)
    local mine = mod.data(state) -- kept in the save
    mine.visits = (mine.visits or 0) + 1
    if mine.visits == 1 and mod.give(state, "HP Full S") > 0 then
      return { en = "The Tamer King, here! Take this.", de = "Der Tamer King, hier! Nimm das." }
    end
    return { en = "You have come " .. mine.visits .. " times now.", de = "Schon " .. mine.visits .. " Mal da." }
  end,
})

-- A Digimon stands there just as well
mod.npc({ place = 5, x = 238, y = 206, look = "Floramon", facing = "left", words = { en = "Flora!", de = "Flora!" } })
