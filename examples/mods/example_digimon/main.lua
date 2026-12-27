-- A new Digimon without a single picture: it looks like Gabumon in other colours. With files: example_sprites.
local mod = ...

mod.digimon({
  id = "embermon",
  like = "Gabumon", -- everything that is not said here is as it is there
  name = "Embermon",
  text = { en = "It naps in fireplaces.", de = "Es döst in Kaminen." },
  tint = { hue = 150, red = 1.1, blue = 0.8 },
  race = "Beast",
  stats = { hp = 130, mp = 70, attack = 55, speed = 48 }, -- at its level
  level = 5,
  resist = { Fire = 750, Water = 300 }, -- 500 is usual
  skills = { { "Pepper Breath", level = 1 }, { "Fiery Breath", level = 14 } },
  traits = { "Powerful 1" },
  wild = { level = 9, exp = 40, money = 30, stats = { hp = 160 }, drops = { { "HP Chip S", percent = 25 } } },
})

-- What it comes from, and what becomes of it
mod.evolution({ from = "Tsunomon", to = "embermon", level = 8, needs = { { attack = 40 } } })
mod.evolution({ from = "embermon", to = "Greymon", level = 18, needs = { { friendship = 50 } } })

-- Where it lives: one battle in ten there has one of them
mod.encounter({ digimon = "embermon", with = "Gotsumon", percent = 10 })
