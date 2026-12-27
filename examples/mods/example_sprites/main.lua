-- Pictures of your own: one file for the map, one for battles, one for the menus and an icon. All are .png files with
-- pictures of the same size beside each other, counted from 1 line by line.
local mod = ...
-- Where one stands
local here = ({
  dwds = { place = 2, x = 328, y = 213 },
  dawn = { place = 4, x = 540, y = 290 },
  dusk = { place = 26, x = 540, y = 290 },
  lostevo = { place = 2020, x = 584, y = 238 },
})[mod.game]

mod.digimon({
  id = "blobmon",
  like = "Betamon",
  name = "Blobmon",
  text = { en = "Nobody knows where its mouth is.", de = "Niemand weiß, wo sein Mund ist." },
  -- On the map: 4 lines are down, left, up, right; the first picture of a line stands, the line is the walk.
  walker = { file = "map.png", width = 24, height = 24, ticks = 10, feet = { 12, 21 }, body = { 14, 8 } },
  -- In battle: with names, so pictures can be used twice and stay longer. ticks are sixtieths of a second.
  picture = {
    file = "battle.png",
    width = 64,
    height = 56,
    animations = {
      stand = { 1, 2, 3, 2, ticks = 12 },
      attack = { 4, { 5, ticks = 24 }, 4 },
      hurt = { 6 },
    },
  },
  face = { file = "face.png", width = 24, height = 24 },
  wild = { level = 5, exp = 20, money = 15 },
})
mod.encounter({ digimon = "blobmon", with = "Betamon", percent = 25, count = 2 })

mod.item({
  id = "jelly",
  name = { en = "Blob Jelly", de = "Blobgelee" },
  text = { en = "Restores 120 HP. Do not ask.", de = "Gibt 120 HP. Frag lieber nicht." },
  effect = "hp",
  value = 120,
  price = 200,
  icon = { file = "jelly.png", width = 16, height = 16 },
})
mod.sell({ item = "jelly" })

mod.npc({ place = here.place, x = here.x, y = here.y, look = "blobmon", words = { en = "Blob.", de = "Blob." } })
