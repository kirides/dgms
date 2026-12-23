-- The travel gate of Digimon World DS (0x0208A948): pictures and places in px of its screen, see src/ui/gate.lua. The other parts are in menu.lua (travel.*).
return {
  arrows = { sprite = 495, left = { 56, 72 }, right = { 184, 72 } },       -- animations 0 and 1
  picture = { first = 1019, x = 80, y = 40 },                              -- one sprite for each area
  new = { sprite = 1017, x = 128, y = 120 },                               -- "NEW!!" on areas nobody has been to
  back = { sprite = 1036 },                                                -- begins at the lower left corner of the screen
  name = { font = "font00", y = 16, colours = { { 0.19, 0.443, 0.573 }, { 0.255, 0.73, 0.953 } } },
  words = { font = "font_b00", y = 2 },
  sounds = { open = 42, move = 13, ok = 1, back = 3 },
}
