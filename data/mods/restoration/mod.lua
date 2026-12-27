-- Repairing Bug Plates in Digimon Story: Lost Evolution is easier: ten times the time, or done with one press. What is
-- done with this: src/mods/restoration.lua.
return {
  id = "restoration",
  game = "lostevo",
  run = "src.mods.restoration",
  options = {
    { id = "how", choices = { "time", "click", "usual" } },
    { id = "bag", on = false }, -- also from the bag, not only in the DigiLab
  },
  times = 10,
}
