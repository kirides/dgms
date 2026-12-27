-- "Repel": an item that keeps the wild Digimon away while one walks. What is done with this: src/mods/repel.lua.
return {
  id = "repel",
  game = { "dwds", "dawn", "dusk", "lostevo" },
  run = "src.mods.repel",
  owns = { items = { 10000, 10000 } }, -- whose number that is, also while it is off
  item = 10000, -- its number in the bag and in saves
  price = 200, -- bits, as much as a Gate Disk in Dawn, Dusk and Lost Evolution
  -- So many field steps (60 a second) one is left alone. A battle comes after about 180 in World DS, 90 in Dawn and Dusk,
  -- 240 in Lost Evolution.
  steps = 1500,
}
