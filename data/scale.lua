-- How strong wild Digimon are and what they give, by level and stage. The games work none of this out: each enemy has its
-- own numbers in the ROM. These rules are found from those of the random encounters; used to put an enemy on another level
-- or stage (src/grown.lua), always as a ratio, so what is special about one stays.
--   rewards: (level * (a * level ^ p + 1) + e) * (stage + c). World DS is made exactly by that: its bits are
--     level * (0.00275 * level ^ 2 + 2.72) * (13 + stage) / 10 to within one percent. In the others it is the middle of
--     numbers that lie about a quarter around it. bits: Dawn and Dusk, where the place decides what is found, not the stage.
--     money is there only for bosses, whose record names a sum: it rises like the bits of the places.
--   stats: 1 + a * level + b * level ^ 2. What the stage makes of them is in the species.
-- Stages as src/grown.lua counts them.
local dawn = {
  rewards = {
    exp = { a = 0.000217, p = 2.5, e = 12, c = 3 },
    bits = { a = 0.00016, p = 2.5, e = 12 },
    money = { a = 0.00016, p = 2.5, e = 12 },
  },
  stats = {
    hp = { a = 0, b = 0.0033 },
    atk = { a = 0.0081, b = 0.00071 },
    def = { a = 0, b = 0.00071 },
    spirit = { a = 0, b = 0.00071 },
    spd = { a = 0, b = 0.00071 },
  },
}
return {
  dwds = {
    rewards = {
      exp = { a = 0.00091, p = 2, c = 13 },
      money = { a = 0.00101, p = 2, c = 13 },
      food = { a = 0.0011, p = 2, c = 13 },
    },
    stats = {
      hp = { a = 0.38, b = 0.00033 },
      atk = { a = 0.044, b = 0.00071 },
      def = { a = 0.09, b = 0 },
      spirit = { a = 0.056, b = 0.00071 },
      spd = { a = 0.09, b = 0 },
    },
  },
  dawn = dawn,
  dusk = dawn,
  lostevo = {
    rewards = { exp = { a = 0.00138, p = 1.5, e = 1, c = 1 }, money = { a = 0.00188, p = 1.5, e = 6, c = 1 } },
    stats = {
      hp = { a = 0, b = 0.0072 },
      atk = { a = 0, b = 0.00033 },
      def = { a = 0, b = 0.0023 },
      spd = { a = 0.09, b = 0.00071 },
    },
  },
}
