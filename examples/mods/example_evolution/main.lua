-- Digivolutions between Digimon of the game. Going back works by itself.
local mod = ...

-- A level, and values it has to have at least
mod.evolution({ from = "Patamon", to = "Garurumon", level = 20, needs = { { attack = 90 }, { friendship = 60 } } })

-- `most` turns "at least" into "at most": only one that never gained much weight, so to speak
mod.evolution({
  from = "Agumon",
  to = "Wizardmon",
  level = 19,
  needs = { { spirit = 80 }, { attack = 120, most = true } },
})

-- EXP with a race, and another Digimon that one has to own
mod.evolution({
  from = "Terriermon",
  to = "Gatomon",
  level = 26,
  needs = { { exp = 3000, race = "Beast" }, { owned = "Patamon" } },
})

-- Anything else as a function. The text says what is wanted.
mod.evolution({
  from = "Gotsumon",
  to = "Guardromon",
  level = 16,
  needs = {
    {
      test = function(state) return state.money >= 10000 end,
      text = { en = "10000 bits in the purse", de = "10000 Bits im Beutel" },
    },
  },
})
