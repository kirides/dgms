-- Which picture of a sheet shows what, by the kind of sheet; the same in all three games. The numbers of the sheets
-- themselves: data/games/<id>/sprites.lua.
return {
  -- the round signs of the races: 0 to 7 in the order of `races` in game.lua, behind them what takes turns with them
  race = { poison = 9, confusion = 10, paralysis = 12, sleep = 13 },
  -- digits of damage, healing, points and scan data: 0 to 9 are themselves
  digits = { plus = 10, minus = 11, unknown = 13 },
  -- bubbles over a head
  emotes = { exclamation = 0, dots = 1, drop = 2 },
  -- the bars of one line of INFORMATION: { x, y, w, h } of the "Lv" in it
  bars = { level = { 88, 15, 8, 9 } },
  -- the screen that scans: both plates in turn, each plate alone, small and at its place, and what always turns
  scan = { rolling = 0, lowGrows = 1, low = 2, fineGrows = 3, fine = 4, sweep = 5, pulse = 6 },
  -- headings of the pages after a battle
  titles = { exp = 0, money = 1, food = 2, drops = 3 },
  -- animations of the small figures on the field
  walker = { stand = 7, cheer = 17 },
}
