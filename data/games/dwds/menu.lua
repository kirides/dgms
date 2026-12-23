-- Parts of the menus of Digimon World DS: where they are in its pictures (panels of dat/bg, menu sprites). See src/rom/menuparts.lua.
-- box { x, y, w, h }; edges { left, top, right, bottom } keep their size; out: px it stands out over the place it is drawn for;
-- fills: colours that become those of data/ui/skin.lua ("card.colour").
local LIST = { ["00943a"] = "list.fill" }
local GREEN = { ["00ce63"] = "green.fill", ["00943a"] = "green.title" }
local BLUE = { ["4284ff"] = "blue.fill", ["21b5ff"] = "blue.grid", ["213ab5"] = "blue.title" }

return {
  ["ground"] = { panel = "m_bg02", box = { 0, 0, 8, 192 }, fills = { ["00cee6"] = "bright", ["0884bd"] = "pale" } },
  ["header"] = { panel = "mu_fl_en", colours = "md_flame00", box = { 0, 4, 256, 52 }, edges = { 112, 52, 54, 0 } },
  ["back"] = { panel = "md_flame00", box = { 0, 166, 124, 26 }, edges = { 76, 26, 0, 0 } },
  ["place"] = { panel = "md_flame00", box = { 124, 166, 132, 26 }, edges = { 34, 26, 26, 0 } },

  ["card.blue.title"] = { panel = "m_win", box = { 1, 4, 118, 121 }, edges = { 7, 20, 7, 5 }, out = 1, fills = BLUE },
  ["card.blue"] = { panel = "m_win", box = { 129, 4, 118, 121 }, edges = { 7, 4, 7, 5 }, out = 1, fills = BLUE },
  ["card.green.title"] = { panel = "m_win_2", box = { 1, 4, 142, 121 }, edges = { 6, 22, 8, 5 }, out = 1, fills = GREEN },
  ["card.green"] = { panel = "m_win_2", box = { 1, 4, 142, 121 }, steps = { { "rows", 2, 20 } }, edges = { 6, 4, 8, 5 }, out = 1, fills = GREEN },
  ["card.list"] = { panel = "m_listbg00", box = { 1, 1, 141, 143 }, steps = { { "columns", 117, 18 } }, edges = { 8, 8, 13, 8 }, out = 4, fills = LIST },
  ["card.grid"] = { panel = "m_win_hc", colours = "m_win", box = { 48, 91, 160, 60 }, edges = { 8, 5, 8, 7 }, out = 1, fills = { ["004a21"] = "grid.fill", ["00943a"] = "grid.grid" } },

  -- between their ends all columns are alike: nothing of the words may stay
  ["key"] = { panel = "m_win_2", box = { 13, 165, 94, 23 }, steps = { { "wipe", 11, 0, 75, 23, 10 } }, edges = { 8, 23, 8, 0 } },
  ["key-on"] = { panel = "m_win_2", box = { 8, 129, 104, 31 }, steps = { { "wipe", 13, 0, 79, 31, 12 } }, edges = { 12, 31, 12, 0 }, out = 4,
    fills = { ["00ce63"] = "green.fill", ["31ff52"] = "green.title" } },

  -- the plates of the main menu; the pictures on them are taken from the signs, without the plate
  ["sign"] = { sprite = 535, box = { 0, 19, 64, 38 }, steps = { { "wipe", 27, 0, 28, 16, 25 }, { "wipe", 9, 14, 46, 16, 7 } }, edges = { 24, 38, 14, 0 } },
  ["sign.on"] = { sprite = 535, frame = 1, box = { 0, 19, 64, 38 }, steps = { { "wipe", 27, 0, 28, 16, 25 }, { "wipe", 9, 14, 46, 16, 7 } }, edges = { 24, 38, 14, 0 }, fills = { ["107b7b"] = "marked" } },
  ["hint"] = { sprite = 999, box = { 16, 12, 224, 20 }, edges = { 16, 20, 18, 0 }, fills = { ["009c21"] = "hint" } },
  ["name"] = { panel = "mtm_st00", colours = "mtm_st", box = { 64, 53, 192, 22 }, steps = { { "columns", 20, 64 }, { "drop", "10ad19", "3ac563" } }, edges = { 14, 22, 20, 0 }, fills = { ["ff9400"] = "marked" } },

  -- the travel gate: name, frame and places of the arrows in one; the bar with the words; the sign for going back without its word
  ["travel.group"] = { panel = "fmap_bg00", box = { 32, 13, 192, 128 } },
  ["travel.bar"] = { panel = "fmap_bg00", box = { 32, 166, 224, 20 }, edges = { 16, 20, 16, 0 } },
  ["travel.back"] = { sprite = 1036, steps = { { "wipe", 1, 7, 28, 11, 0 } } },

  -- Calumon's report (src/scenes/report.lua)
  ["calumon.ground"] = { panel = "df_bg01", box = { 0, 0, 128, 128 } },
  ["calumon.list"] = { panel = "df_win02d", box = { 2, 1, 237, 111 }, edges = { 10, 14, 24, 14 } },
  ["calumon.board"] = { panel = "df_win02d", box = { 3, 118, 154, 54 }, edges = { 6, 6, 6, 6 } },
  ["calumon.strip"] = { panel = "df_win02d", box = { 0, 178, 256, 24 }, edges = { 20, 0, 156, 0 } },
  ["calumon.foot"] = { panel = "dfke_bg", box = { 0, 0, 256, 48 }, steps = { { "wipe", 95, 11, 19, 12, 90 }, { "columns", 126, 123 } }, edges = { 126, 0, 0, 0 } },      -- without its words
  ["calumon.today"] = { panel = "dfke_bg", box = { 127, 25, 122, 22 } },          -- these two only in English
  ["calumon.growth.title"] = { sprite = 497, frame = 0, box = { 0, 16, 96, 16 } },
  ["calumon.goods.title"] = { sprite = 497, frame = 1, box = { 0, 16, 94, 16 } },
  ["calumon.food.title"] = { sprite = 497, frame = 2, box = { 0, 16, 89, 15 } },
  ["calumon.events.title"] = { sprite = 497, frame = 4, box = { 0, 16, 103, 15 } },
  ["calumon.left"] = { sprite = 489, box = { 11, 2, 17, 11 } }, ["calumon.right"] = { sprite = 489, frame = 1, box = { 11, 2, 17, 11 } },
  ["calumon.good"] = { sprite = 499, box = { 3, 1, 43, 13 } }, ["calumon.bad"] = { sprite = 499, frame = 1, box = { 3, 1, 43, 13 } }, ["calumon.so"] = { sprite = 499, frame = 2, box = { 3, 1, 43, 13 } },
  ["heart"] = { sprite = 962, frame = 4 }, ["heart.none"] = { sprite = 962, frame = 0 },
  ["stand"] = { sprite = 505, box = { 16, 7, 40, 21 } }, ["stand.ok"] = { sprite = 505, box = { 16, 7, 40, 21 }, fills = { ["21ff8c"] = "title", ["00943a"] = "marked" } }, ["stand.now"] = { sprite = 506, box = { 15, 9, 42, 18 } }, ["way"] = { sprite = 510, box = { 25, 23, 39, 6 }, edges = { 3, 6, 4, 0 } },
  ["sign.digimon"] = { sprite = 532, frame = 0, box = { 27, 19, 29, 16 }, without = "sign", dx = 27 },
  ["sign.digimon.on"] = { sprite = 532, frame = 1, box = { 27, 19, 29, 16 }, without = "sign.on", dx = 27, fills = { ["107b7b"] = "marked" } },
  ["sign.digifarm"] = { sprite = 533, frame = 0, box = { 27, 19, 29, 16 }, without = "sign", dx = 27 },
  ["sign.digifarm.on"] = { sprite = 533, frame = 1, box = { 27, 19, 29, 16 }, without = "sign.on", dx = 27, fills = { ["107b7b"] = "marked" } },
  ["sign.items"] = { sprite = 534, frame = 0, box = { 27, 19, 29, 16 }, without = "sign", dx = 27 },
  ["sign.items.on"] = { sprite = 534, frame = 1, box = { 27, 19, 29, 16 }, without = "sign.on", dx = 27, fills = { ["107b7b"] = "marked" } },
  ["sign.save"] = { sprite = 535, frame = 0, box = { 27, 19, 29, 16 }, without = "sign", dx = 27 },
  ["sign.save.on"] = { sprite = 535, frame = 1, box = { 27, 19, 29, 16 }, without = "sign.on", dx = 27, fills = { ["107b7b"] = "marked" } },
  ["sign.quests"] = { sprite = 536, frame = 0, box = { 27, 19, 29, 16 }, without = "sign", dx = 27 },
  ["sign.quests.on"] = { sprite = 536, frame = 1, box = { 27, 19, 29, 16 }, without = "sign.on", dx = 27, fills = { ["107b7b"] = "marked" } },
}
