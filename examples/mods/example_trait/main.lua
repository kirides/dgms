-- Traits: what a Digimon always has, without doing anything for it.
local mod = ...

mod.trait({
  id = "warm_blooded",
  name = { en = "Warm-Blooded", de = "Warmblütig" },
  text = { en = "Defense +10, a third less from water.", de = "Verteidigung +10, ein Drittel weniger durch Wasser." },
  stats = { defense = 10 },
  less_damage = { Water = 33 },
})

mod.trait({
  id = "light_sleeper",
  name = { en = "Light Sleeper", de = "Leichter Schlaf" },
  text = { en = "Never falls asleep.", de = "Schläft nie ein." },
  immune = { "sleep" },
  stats = { speed = 5 },
})

-- `traits` is the whole list, so these two are all they have
mod.change("digimon", "Agumon", { traits = { "warm_blooded", "light_sleeper" } })
mod.change("digimon", "Patamon", { traits = { "light_sleeper" } })
