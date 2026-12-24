-- Talk box at the bottom of the screen; choices appear above its right end.
return {
  width = 460,
  height = 92,
  margin = 8,
  pad = 14, -- four lines: the longest texts of the original
  speed = 0.5, -- characters per sixtieth of a second, times the setting (normal = 2)
  row = 22,
  rows = 9, -- height of a choice, and how many fit before the list scrolls
  touch = { row = 32, rows = 6 }, -- the same on a phone
  -- Lost Evolution: talk in thin grey letters on a strip, a box for each choice (gap between them, height at least)
  strip = { ink = { 0.27, 0.27, 0.29 }, gap = 8, least = 30, arrow = { 0.06, 0.55, 0.6 } },
  choiceWidth = 120, -- at least; long choices make the list wider
  -- the balloon of the game (src/ui/balloon.lua): px of the view for each of its pixels; the sharp letters in it and
  -- how many lines of them, the first of these fonts that has room for the whole text, else the last
  balloon = { zoom = 2, fonts = { { "big", 2 }, { "talk", 3 } }, nameFont = "normal" },
  marks = { { 1, 0.55, 0.55 }, { 0.5, 1, 0.72 }, { 0.6, 0.88, 1 } }, -- words in another colour, in a box of our own
  nameColor = { 1, 0.9, 0.5 },
  cursorColor = { 0.2, 0.45, 0.75, 0.9 },
}
