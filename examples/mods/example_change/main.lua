-- Changes to what is in the game. Only the values that are written here change, and only while the mod is on.
local mod = ...

mod.change("item", "HP Chip S", { price = 50, value = 120 })
mod.change(
  "equipment",
  "Novice Bld",
  { stats = { attack = 15 }, name = { en = "Better Blade", de = "Bessere Klinge" } }
)
mod.change("skill", "Pepper Breath", { power = 60, mp = 4 })
mod.change("digimon", "Koromon", { stats = { hp = 90, speed = 40 }, resist = { Fire = 650 } })
mod.change("digimon", "Agumon", { tint = { hue = 70 } }) -- other colours, everywhere

-- For many at once, look first. mod.get gives a copy: changing that changes nothing.
for _, name in ipairs({ "Revive S", "Revive D", "Revive T" }) do
  local price = mod.get("item", name).price
  if price then mod.change("item", name, { price = math.floor(price * 0.75) }) end
end
