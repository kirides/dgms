-- Effects of your own in battle: what they do, who brings them, and what ends them.
local mod = ...

-- Hurts each turn and adds up. kind is "status" without a line of its own, so what cures everything ends it.
mod.status({
  id = "burning",
  name = { en = "Burning", de = "Brennt" },
  turns = 3,
  stacks = 2,
  each_turn = { hp = "-5%" },
  stats = { attack = "-10%" },
})

-- Something good: takes 40 % less damage until it is over
mod.status({
  id = "shielded",
  name = { en = "Shielded", de = "Schild" },
  kind = "buff",
  turns = 2,
  takes = -40,
})

-- With functions: when the time is up it takes a quarter of the HP that are left. `one` is this effect on this fighter.
mod.status({
  id = "hourglass",
  name = { en = "Hourglass", de = "Sanduhr" },
  kind = "debuff",
  turns = 3,
  on_turn = function(unit, one)
    if one.turns <= 1 and unit.hp > 1 then unit.hp = math.max(1, math.floor(unit.hp * 0.75)) end
  end,
})

mod.skill({
  id = "sandstorm",
  name = { en = "Sandstorm", de = "Sandsturm" },
  text = { en = "Turns an hourglass over the enemy.", de = "Dreht dem Gegner eine Sanduhr um." },
  element = "Dark",
  power = 25,
  mp = 10,
  gives = { "hourglass", { "burning", chance = 40, turns = 2 }, { "shielded", to_self = true } },
})

mod.item({
  id = "fire_blanket",
  name = { en = "Fire Blanket", de = "Löschdecke" },
  text = { en = "Puts the fire out and shields for a moment.", de = "Löscht das Feuer und schützt kurz." },
  effect = "none",
  price = 200,
  cures = { "burning" },
  gives = { "shielded" },
})
mod.sell({ item = "fire_blanket" })

-- Something to try it with: this staff gives the skill to its wearer, and keeps fire off half of the time
mod.equipment({
  id = "sand_staff",
  slot = "weapon",
  name = { en = "Sand Staff", de = "Sandstab" },
  text = { en = "Knows a storm.", de = "Kennt einen Sturm." },
  price = 500,
  skill = "sandstorm",
  guards = { burning = 50 },
})
mod.sell({ item = "sand_staff" })
