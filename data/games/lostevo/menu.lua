-- Parts of the menus of Digimon Story: Lost Evolution, as data/games/dwds/menu.lua. `panel`: number of a screen.
local Sprites = require("data.games.lostevo.sprites")
local S, P = Sprites.menu, Sprites.sheets
local BLUE = { ["0073ff"] = "blue.fill", ["299cff"] = "blue.grid", ["004ad6"] = "blue.title" }
local TEAL = { ["009484"] = "green.fill", ["007b6b"] = "green.title" }
local PLATES = { ["21a594"] = "plate" }
local PURPLE = { ["8400ff"] = "route.fill", ["8c29ff"] = "route.grid", ["7b00bd"] = "route.title" }
local HINT = { ["007b9c"] = "plate" }
-- a plate without its word and picture
local PLATE = { { "wipe", 28, 0, 28, 16, 24 }, { "wipe", 6, 14, 54, 16, 5 } }

local function teal(...)
  return { panel = P.info, box = { 259, 3, 200, 162 }, steps = { { "columns", 160, 16 }, ... }, fills = TEAL }
end
local function edges(part, ...)
  part.edges = { ... }
  return part
end

local parts = {
  ["ground"] = { panel = P.ground, box = { 0, 0, 256, 192 }, fills = { ["3a84de"] = "light", ["2152bd"] = "line" } },
  ["header"] = { panel = P.buttons, box = { 0, 255, 256, 37 }, edges = { 8, 10, 8, 10 }, fills = HINT },
  -- behind the title: the plate with the Digivice at its right end
  ["title"] = { sprite = S.title, box = { 66, 2, 52, 26 }, edges = { 1, 26, 48, 0 } },
  ["back"] = {
    sprite = S.back,
    box = { 0, 1, 60, 26 },
    steps = { { "wipe", 4, 5, 51, 18, 55 } },
    edges = { 20, 26, 8, 0 },
  },
  ["place"] = {
    panel = P.main,
    box = { 350, 560, 156, 17 },
    steps = { { "clear", 17, 0, 50, 11 } },
    edges = { 22, 20, 14, 0 },
  },

  ["card.blue.title"] = { panel = P.window, box = { 8, 175, 240, 137 }, edges = { 24, 24, 24, 9 }, fills = BLUE },
  ["card.blue"] = { panel = P.window, box = { 8, 319, 240, 47 }, edges = { 9, 9, 9, 9 }, fills = BLUE },
  ["card.green.title"] = edges(teal({ "rows", 50, 105 }), 10, 26, 10, 8),
  ["card.green"] = edges(teal({ "rows", 50, 105 }, { "rows", 5, 18 }), 10, 9, 10, 8),
  ["card.grid"] = { panel = P.dark, box = { 0, 0, 64, 64 }, edges = { 0, 0, 0, 0 } },
  -- techniques and traits: bars in a tray
  ["card.tray"] = {
    panel = P.main,
    box = { 0, 474, 240, 124 },
    steps = { { "rows", 8, 63 }, { "rows", 14, 42 } },
    edges = { 8, 8, 8, 5 },
  },
  ["bar.1"] = { panel = P.main, box = { 6, 551, 228, 18 }, edges = { 4, 3, 4, 3 }, fills = BLUE },
  ["bar.2"] = { panel = P.main, box = { 6, 575, 228, 18 }, edges = { 4, 3, 4, 3 }, fills = BLUE },
  -- the tree of a Digimon: what a form takes, and what the forms stand on
  ["card.route.title"] = { panel = P.route, box = { 8, 140, 240, 156 }, edges = { 9, 26, 9, 9 }, fills = PURPLE },
  ["stand"] = { sprite = S.stand, box = { 2, 10, 44, 21 } },
  ["stand.ok"] = { sprite = S.stand, frame = 2, box = { 1, 11, 46, 21 } },
  ["stand.now"] = { sprite = S.stand, frame = 1, box = { 1, 11, 46, 20 } },

  -- what turns the group of a list
  ["select"] = { panel = P.select, box = { 72, 1, 96, 30 }, edges = { 8, 8, 8, 8 } },
  ["select.left"] = { panel = P.select, box = { 8, 8, 48, 16 } },
  ["select.right"] = { panel = P.select, box = { 184, 8, 48, 16 } },

  -- the gallery of the DigiEggs: number and name, how many and how big, parents and forms; then its places
  ["gallery.card"] = { panel = P.eggs, box = { 259, 0, 250, 152 } },
  ["gallery.places"] = { panel = P.eggs, box = { 257, 152, 222, 128 } },

  ["key"] = { panel = P.buttons, box = { 4, 4, 168, 23 }, edges = { 14, 23, 14, 0 }, fills = { ["00ad5a"] = "button" } },
  ["key-on"] = {
    panel = P.buttons,
    box = { 4, 4, 168, 23 },
    edges = { 14, 23, 14, 0 },
    fills = { ["00ad5a"] = "button", ["00cece"] = "chosenEdge", ["5affe6"] = "chosenEdge" },
  },

  -- a Digimon of the team on the main page
  ["member"] = { panel = P.main, box = { 260, 420, 154, 40 }, edges = { 46, 40, 14, 0 } },

  -- the strips of a talk (src/ui/strip.lua) and a choice
  ["talk.right"] = { panel = P.talk, box = { 0, 0, 256, 68 }, edges = { 100, 48, 104, 20 }, fills = PLATES },
  ["talk.left"] = { panel = P.talk, box = { 0, 72, 256, 68 }, edges = { 104, 48, 100, 20 }, fills = PLATES },
  ["talk.name"] = { panel = P.talk, box = { 0, 144, 256, 68 }, edges = { 104, 20, 20, 48 }, fills = PLATES },
  ["talk.left.over"] = { panel = P.talk, box = { 0, 216, 256, 68 }, edges = { 104, 20, 100, 48 }, fills = PLATES },
  ["talk.right.over"] = { panel = P.talk, box = { 0, 288, 256, 68 }, edges = { 100, 20, 104, 48 }, fills = PLATES },
  ["talk.plain"] = { panel = P.talk, box = { 0, 368, 256, 48 }, edges = { 12, 12, 12, 12 } },
  ["choice"] = { panel = P.choice, box = { 1, 56, 254, 31 }, edges = { 8, 14, 8, 16 } },
  ["choice.tall"] = { panel = P.choice, box = { 1, 1, 254, 45 }, edges = { 8, 10, 8, 10 } }, -- for two lines
  ["choice.tall.on"] = { panel = P.choice, box = { 1, 137, 254, 45 }, edges = { 8, 10, 8, 10 } },
  ["choice.on"] = { panel = P.choice, box = { 1, 95, 254, 31 }, edges = { 8, 14, 8, 16 } },

  -- the report of the farm (src/scenes/report.lua)
  ["calumon.ground"] = { panel = P.report, box = { 0, 0, 256, 192 } },
  ["calumon.growth.title"] = { sprite = Sprites.farm.growth },
  ["calumon.events.title"] = { sprite = Sprites.farm.events },
  ["calumon.work.title"] = { sprite = Sprites.farm.work },
  ["calumon.search.title"] = { sprite = Sprites.farm.search },

  ["sign"] = { sprite = S.save, box = { 0, 18, 64, 38 }, steps = PLATE, edges = { 24, 38, 14, 0 } },
  ["sign.on"] = { sprite = S.save, frame = 1, box = { 0, 18, 64, 38 }, steps = PLATE, edges = { 24, 38, 14, 0 } },
}
parts["calumon.board"], parts["calumon.list"] = parts["card.blue"], parts["card.blue"]
parts["card.list"], parts["card.list.title"] = parts["card.blue"], parts["card.blue.title"]
for _, n in ipairs({ "digimon", "digifarm", "items", "save", "quests" }) do
  for frame, on in pairs({ [0] = "", [1] = ".on" }) do
    parts["sign." .. n .. on] =
      { sprite = S[n], frame = frame, box = { 27, 18, 31, 15 }, without = "sign" .. on, dx = 27 }
  end
end
return parts
