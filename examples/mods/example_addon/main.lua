-- Builds on another mod. mod.lua says requires = { example_item = "1.0" }, so that one has to be on and come first.
local mod = ...

-- Its things have its id in front
mod.drop({ digimon = "Koromon", item = "example_item:lunch_box", percent = 5 })
mod.change("item", "example_item:lunch_box", { value = 90 })

mod.item({
  id = "big_lunch_box",
  like = "example_item:lunch_box",
  name = { en = "Big Lunch Box", de = "Große Vesperbox" },
  text = { en = "Restores 200 HP of the whole team.", de = "Gibt dem ganzen Team 200 HP." },
  value = 200,
  price = 700,
})
mod.sell({ item = "big_lunch_box" })

-- One that may be there or not: `after` in mod.lua only gives the order
if mod.find("digimon", "example_digimon:embermon") then
  mod.drop({ digimon = "example_digimon:embermon", item = "big_lunch_box", percent = 10 })
end
