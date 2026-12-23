-- Speech balloons of Digimon World DS: fonts of dat/font and menu sprites, places read from the program (0x0208E524 to 0x0208EA60).
return {
  balloon = { w = 168, h = 46 },                                                    -- begins 8 pixels in and down; its look: data/ui/balloon.lua
  text = { font = "font00", x = 40, y = 16, w = 120, lines = 2 },
  sharp = { right = 4 },                                             -- how much further right our own letters begin
  next = { x = 152, y = 48 },                                        -- the arrow when a page is full
  name = { font = "font_dg", x = 16, y = 0, w = 60 },
  portrait = { x = 8, y = 16 },
  player = { boy = 0x36F, girl = 0x373, flag = 0x68 },               -- the player's own face, for what the engine lets him say
}
