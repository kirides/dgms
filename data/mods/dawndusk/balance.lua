-- How numbers of Dawn and Dusk become numbers of World DS. Measured on the 238 Digimon and on all skills that both
-- games have (medians), so that a new Digimon is as strong as one of World DS of its stage. Nothing here is tuned by
-- feel.
return {
  -- By stage: 0 In-Training to 4 Mega, 5 Armor.
  -- level: of one that nothing digivolves into; the others: `above` the level at which the first one digivolves into it
  level = { [0] = 3, 13, 22, 34, 49, 30 },
  above = 3,
  most = 75, -- no higher level than this
  -- its own stats at that level, there and here
  stats = {
    [0] = { hp = 0.91, sp = 0.77, atk = 1.08, def = 0.94, spirit = 1.27, spd = 0.94 },
    { hp = 0.78, sp = 0.69, atk = 0.84, def = 0.70, spirit = 0.78, spd = 0.77 },
    { hp = 0.81, sp = 0.65, atk = 0.76, def = 0.66, spirit = 0.78, spd = 0.71 },
    { hp = 0.80, sp = 0.63, atk = 0.79, def = 0.66, spirit = 0.74, spd = 0.68 },
    { hp = 0.82, sp = 0.67, atk = 0.87, def = 0.68, spirit = 0.75, spd = 0.65 },
    { hp = 0.74, sp = 0.61, atk = 0.68, def = 0.67, spirit = 0.70, spd = 0.69 },
  },
  aptitude = { [0] = 0.91, 0.91, 0.82, 0.83, 0.83, 0.73 },
  eva = { [0] = 1, 1, 2, 2, 3, 2 },
  -- a wild one compared with one of the player on the same level
  wild = { hp = 0.68, atk = 0.83, def = 1, spirit = 1, spd = 0.9 },
  -- what a wild one leaves: level, EXP, bits, food
  spoils = {
    { 3, 3, 10, 5 },
    { 6, 6, 23, 5 },
    { 10, 12, 42, 10 },
    { 18, 28, 98, 25 },
    { 23, 41, 145, 35 },
    { 32, 75, 267, 60 },
    { 39, 119, 432, 100 },
    { 43, 159, 572, 135 },
    { 50, 240, 870, 210 },
    { 57, 309, 1132, 275 },
    { 65, 429, 1587, 390 },
    { 75, 623, 2322, 575 },
    { 95, 918, 3822, 920 },
  },

  -- there = here
  races = { [0] = 7, 6, 0, 1, 3, 5, 2, 4 },
  -- of skills, 1 Light, 2 Dark, 3 Fire, 4 Earth, 5 Wind, 6 Steel, 7 Water, 8 Thunder. World DS has no Earth.
  elements = { 2, 1, 4, 0, 7, 3, 6, 5 },
  -- Resistances: which of the seven of World DS goes with which one there. The original gives them in another order
  -- than it reads them (see src/rom/dwds.lua); found by comparing the Digimon both have, so the new ones follow its
  -- order.
  resist = { 6, 7, 1, false, 3, 2, 4, 5 },
  spread = 0.65, -- how far from the usual 500, there 0 to 1000

  -- Traits 0 to 177 are the same but for these, which protect from Earth or from being knocked out at once there; a
  -- Digimon then has the next one of its list, or none.
  otherTraits = { [128] = true, [129] = true, [130] = true, [131] = true, [132] = true, [133] = true },
  noTrait = 127,

  skill = {
    -- Power of an attack by its MP: a * MP ^ b, by the number of places it covers
    there = { { 5.2, 0.681 }, { 4.24, 0.695 }, { 6.1, 0.613 }, { 2.52, 0.775 }, { 0.51, 1.07 } },
    here = { { 5.65, 0.679 }, { 2.41, 0.764 }, { 3.54, 0.627 }, { 3.3, 0.59 }, { 3.05, 0.557 } },
    cost = 0.66, -- MP, as the Digimon have less of them; also 0.8 for skills that are no attack
    costOther = 0.8,
    acc = { 88, 101 },
    crit = { 3, 10 },
    chance = 0.4, -- status by an attack; at most `most` in 1000
    most = 400,
    chanceOther = 950, -- at most, by a skill that does nothing else
    stat = 0.5, -- points there, percent here
    drain = { 10, 15 }, -- percent of the damage: HP and MP. There such a skill has no other damage
    drainPower = 0.9,
    heal = 0.5,
    earth = 0.25, -- a change of the resistance to Earth, as one of all seven here
  },
}
