-- "Time Stranger Evolutions": Digimon digivolve as in Digimon Story: Time Stranger. What is done with these tables:
-- src/mods/timestranger.lua.
return {
  id = "timestranger",
  game = { "dwds", "dawn", "dusk", "lostevo" },
  run = "src.mods.timestranger",
  after = { { id = "dawndusk" } }, -- whose Digimon it changes, too
  lines = require("data.mods.timestranger.lines"),
  species = require("data.mods.timestranger.species"),

  -- What only two together become there, each of them with the other
  joined = {
    chaosmon = { "bancholeomon", "darkdramon" },
    dinobeemon = { "stingmon", "exveemon" },
    examon = { "slayerdramon", "breakdramon" },
    millenniummon = { "kimeramon", "machinedramon" },
    omnimon = { "wargreymon", "metalgarurumon" },
    paildramon = { "stingmon", "exveemon" },
    shakkoumon = { "angemon", "ankylomon" },
    silphymon = { "aquilamon", "gatomon" },
  },
}
