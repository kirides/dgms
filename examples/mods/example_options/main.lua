-- What the player chose in the launcher, and more than one file.
local mod = ...

-- Another Lua file of this mod. What it returns comes back, and it gets what stands behind the name.
local prices = mod.include("prices.lua", mod.option("prices"))

mod.item({
  id = "snack",
  name = { en = "Trail Snack", de = "Wegzehrung" },
  text = { en = "Restores 50 HP.", de = "Gibt 50 HP." },
  effect = "hp",
  value = 50,
  price = prices.snack,
})
mod.sell({ item = "snack" })

if mod.option("welcome") then -- a switch
  mod.npc({
    place = 4,
    x = 312,
    y = 125,
    look = "Hagurumon",
    -- a file that is no Lua can be read as text
    words = { mod.file("greeting.txt"):gsub("%s+$", "") .. "" },
  })
end
