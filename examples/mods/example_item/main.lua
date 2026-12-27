-- Items: food for the team, one with a function of its own, and something to sell. Where to get them comes last.
local mod = ...
-- What differs from game to game
local here = ({
  dwds = { icon = "Chocolate", shop = 2 },
  dawn = { icon = "Digiar150S", shop = 18 },
  dusk = { icon = "Digiar150S", shop = 18 },
  lostevo = { shop = 0 },
})[mod.game]

mod.item({
  id = "lunch_box",
  name = { en = "Lunch Box", de = "Vesperbox" },
  text = { en = "Restores 60 HP of the whole team.", de = "Gibt dem ganzen Team 60 HP." },
  effect = "hp",
  value = 60,
  reach = "all",
  price = 250,
  -- Borrowed; for a picture of your own see example_sprites. Lost Evolution has no icons of items to borrow.
  icon = here.icon and mod.games[mod.game].item_icon(here.icon),
})

-- Used from the bag on nobody in particular: `can` says whether it does anything now, `go` does it and says so
mod.item({
  id = "piggy_bank",
  name = { en = "Piggy Bank", de = "Sparschwein" },
  text = { en = "Something rattles in it.", de = "Darin klappert etwas." },
  price = 400,
  use = {
    ask = { en = "Break it open?", de = "Zerschlagen?" },
    can = function(state) return state.money < 999999 end,
    go = function(state)
      local bits = math.random(100, 900)
      state.money = math.min(999999, state.money + bits)
      return { en = bits .. " bits were in it!", de = bits .. " Bits waren drin!" }
    end,
  },
})

-- Does nothing, but shops pay for it
mod.item({
  id = "old_coin",
  name = { en = "Old Coin", de = "Alte Münze" },
  text = { en = "A shop may want it.", de = "Ein Laden nimmt sie vielleicht." },
  effect = "none",
  sell = 500,
})

mod.sell({ item = "lunch_box" }) -- in all shops for such things
mod.sell({ item = "piggy_bank", shops = { here.shop } }) -- only in this one; tools/modlists.lua lists the numbers
mod.drop({ digimon = "Gotsumon", item = "old_coin", percent = 15 }) -- found after a battle
