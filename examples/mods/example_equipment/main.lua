-- Equipment: a weapon, armor and a ring. They need no pictures: every kind has the usual one of the game.
local mod = ...
local fire = mod.game == "lostevo" and "Flame" or "Fire" -- what the element is called there

mod.equipment({
  id = "storm_lance",
  slot = "weapon",
  name = { en = "Storm Lance", de = "Sturmlanze" },
  text = { en = "Whoever holds it can call the wind.", de = "Wer sie hält, kann den Wind rufen." },
  level = 12, -- of the Digimon that wears it, at least
  price = 3000,
  stats = { attack = 25, critical = 5 },
  skill = "Tiny Twister", -- can be used while it is worn
})

mod.equipment({
  id = "fire_coat",
  slot = "armor",
  name = { en = "Fire Coat", de = "Feuermantel" },
  text = { en = "Keeps the heat out.", de = "Hält die Hitze ab." },
  level = 8,
  price = 1800,
  stats = { defense = 18 },
  resist = { [fire] = 150, Water = -50 }, -- more against fire, less against water
  protects = { poison = 30 }, -- percent
})

-- Nobody wears a ring in Lost Evolution
if mod.game ~= "lostevo" then
  mod.equipment({
    id = "merchant_ring",
    slot = "ring",
    name = { en = "Merchant Ring", de = "Händlerring" },
    text = { en = "More bits after a battle.", de = "Mehr Bits nach einem Kampf." },
    level = 1,
    price = 5000,
    stats = { money = 20, run = 10 },
  })
  mod.sell({ item = "merchant_ring" })
end

mod.sell({ item = "storm_lance" })
mod.sell({ item = "fire_coat" })
