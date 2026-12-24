-- Parts of the menus of Digimon World Dawn and Dusk, as data/games/dwds/menu.lua. Dusk has the same screens with
-- colours and tiles of its own. new(m) for a table of the names that differ: colours and tiles by the name of the
-- screen.
local S = require("data.games.dawn.sprites").menu
local GREEN = { ["292984"] = "green.fill", ["217b9c"] = "green.fill" }
local TITLED =
  { ["0031ce"] = "green.fill", ["086b63"] = "green.fill", ["002173"] = "green.title", ["00524a"] = "green.title" }
local BLUE = {
  ["ffad19"] = "blue.fill",
  ["ff8410"] = "blue.grid",
  ["7b2108"] = "blue.title",
  ["4a10d6"] = "blue.fill",
  ["4a42ef"] = "blue.grid",
  ["31089c"] = "blue.title",
}
local GRID = { ["002173"] = "grid.fill", ["0031ce"] = "grid.grid", ["00524a"] = "grid.fill", ["086b63"] = "grid.grid" }
local NAME = { ["e69c10"] = "marked", ["7b31ff"] = "marked" }
local PLATE = { { "wipe", 27, 0, 28, 16, 25 }, { "wipe", 9, 14, 46, 16, 7 } }

return function(names)
  local function screen(name, part)
    part.panel = name
    local n = names[name] or {}
    part.colours, part.tiles = n[1], n[2]
    return part
  end
  local parts = {
    ["ground"] = screen("m_bg02", { box = { 0, 0, 128, 192 } }),
    ["header"] = screen("mu_fl_en", { box = { 0, 3, 256, 51 }, edges = { 72, 51, 61, 0 } }),
    ["back"] = screen("md_flame00", {
      box = { 0, 164, 146, 26 },
      steps = { { "columns", 14, 46 }, { "wipe", 0, 6, 3, 12, 4 } },
      edges = { 76, 26, 0, 0 },
    }),
    -- the map with the areas: the frame of their picture, the band below
    ["map.card"] = screen("fmap_bg", { box = { 133, 53, 103, 74 } }),
    ["map.band"] = screen("fmap_bg", { box = { 0, 131, 256, 44 }, edges = { 0, 4, 0, 4 } }),
    ["place"] = screen("md_flame00", { box = { 146, 164, 110, 26 }, edges = { 60, 26, 20, 0 } }),

    ["card.blue.title"] = screen(
      "m_win",
      { box = { 0, 0, 120, 126 }, steps = { { "rows", 12, 3 } }, edges = { 20, 24, 9, 6 }, out = 3, fills = BLUE }
    ),
    ["card.blue"] = screen("m_win", { box = { 128, 0, 120, 126 }, edges = { 20, 12, 9, 6 }, out = 2, fills = BLUE }),
    ["card.green.title"] = screen(
      "m_win03",
      { box = { 1, 0, 118, 126 }, steps = { { "rows", 10, 3 } }, edges = { 6, 24, 20, 7 }, out = 3, fills = TITLED }
    ),
    ["card.green"] = screen("m_win02", { box = { 1, 0, 253, 46 }, edges = { 6, 9, 16, 4 }, out = 2, fills = GREEN }),
    ["card.list"] = screen(
      "m_listbg00",
      { box = { 1, 0, 134, 143 }, steps = { { "columns", 117, 17 } }, edges = { 6, 12, 27, 8 }, out = 4 }
    ),
    ["card.grid"] = screen("m_win_hc", { box = { 64, 91, 128, 60 }, edges = { 5, 5, 11, 7 }, out = 1, fills = GRID }),

    ["key"] = screen("m_win02", { box = { 4, 100, 184, 24 }, edges = { 6, 24, 6, 0 } }),
    ["key-on"] = screen("m_listbg00", {
      box = { 140, 228, 88, 24 },
      steps = { { "wipe", 34, 5, 20, 14, 10 } },
      edges = { 6, 24, 6, 0 },
      fills = { ["ff9c10"] = "marked", ["e673ff"] = "marked" },
    }),
    ["name"] = screen("mtm_st00", {
      box = { 64, 53, 192, 22 },
      steps = { { "clear", 0, 0, 4, 15 }, { "columns", 14, 58 }, { "drop", "944a00", "8419ad" } },
      edges = { 14, 22, 20, 0 },
      fills = NAME,
    }),

    ["sign"] = { sprite = S.save, box = { 0, 19, 64, 38 }, steps = PLATE, edges = { 24, 38, 14, 0 } },
    ["sign.on"] = {
      sprite = S.save,
      frame = 1,
      box = { 0, 19, 64, 38 },
      steps = PLATE,
      edges = { 24, 38, 14, 0 },
      fills = { ["107b7b"] = "marked" },
    },
    ["hint"] = {
      sprite = S.hint,
      box = { 16, 12, 224, 20 },
      edges = { 16, 20, 18, 0 },
      fills = { ["009c21"] = "hint" },
    },
    ["heart"] = { sprite = S.heart, frame = 4, box = { 8, 8, 16, 16 } },
    ["heart.none"] = { sprite = S.heart, frame = 0, box = { 8, 8, 16, 16 } },
    ["stand"] = { sprite = S.stand, box = { 16, 7, 40, 21 } },
    ["stand.ok"] = {
      sprite = S.stand,
      box = { 16, 7, 40, 21 },
      fills = { ["21ff8c"] = "title", ["00943a"] = "marked" },
    },
    ["stand.now"] = { sprite = S.standNow, box = { 15, 9, 42, 18 } },
  }
  for _, n in ipairs({ "digimon", "digifarm", "items", "save", "quests" }) do
    local sprite = S[n]
    parts["sign." .. n] = { sprite = sprite, box = { 27, 19, 29, 16 }, without = "sign", dx = 27 }
    parts["sign." .. n .. ".on"] = {
      sprite = sprite,
      frame = 1,
      box = { 27, 19, 29, 16 },
      without = "sign.on",
      dx = 27,
      fills = { ["107b7b"] = "marked" },
    }
  end
  return parts
end
