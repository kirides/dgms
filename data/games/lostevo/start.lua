-- The beginning of a new game and the keyboard for names in Digimon Story: Lost Evolution, for the Classic theme
-- (src/scenes/newgame.lua, src/ui/keyboard.lua). Numbers of screens and sprites; places in pixels of the DS.
return {
  ground = 107,
  logo = { panel = 105, box = { 36, 28, 184, 124 } },
  strip = { panel = 106, box = { 0, 11, 256, 43 }, edges = { 10, 10, 10, 10 } }, -- behind the question
  heroes = { 2337, 2338 }, -- boy and girl; the first picture is dark, the others are chosen
  keyboard = {
    capitals = 70,
    small = 71,
    digits = 74, -- the letters are dark
    title = { 64, 8, 128, 16 },
    text = { 80, 32, 96, 16 },
    from = { 64, 72 }, -- the first key; each has 16 x 16 pixels
    rows = { "1234567890", "ABCDEFGHIJ", "KLMNOPQRST", "UVWXYZ", "!?~、。·♥♪★-" },
    delete = { 224, 120, 16, 16 },
    space = { 224, 136, 16, 16 },
    letters = { 16, 112, 24, 40 }, -- a sign only, there is no other set of letters
    toCapitals = { 40, 120, 24, 16 },
    toSmall = { 40, 136, 24, 16 },
    buttons = { 159, 18, { 16, 65 }, { 80, 65 }, { 144, 96 } }, -- y, height, then x and width of each
  },
}
