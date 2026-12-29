-- Speech balloons of Digimon World Dawn and Dusk: fonts of dat/font and menu sprites, places read from the program
-- (Dawn 0x02042F88 to 0x02043850).
return {
  look = "data.ui.balloon_dawn",
  balloon = { w = 170, h = 48 },
  text = { font = "font00", x = 40, y = 16, w = 128, lines = 2 },
  sharp = { right = 4, w = 131 }, -- how much further right our own letters begin, and how wide their lines may be
  next = { x = 166, y = 41 },
  name = { font = "font_dg", x = 16, y = 0, w = 69 },
  portrait = { x = 8, y = 16 },
}
