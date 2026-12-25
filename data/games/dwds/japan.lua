-- Digimon Story, the Japanese Digimon World DS: another font, and a few files of texts have some more or less. Found by
-- laying the texts of both side by side.
return function(game)
  local credits, pages = {}, { 44 }
  for k, v in pairs(game.credits) do
    credits[k] = v
  end
  for i = 0, 34 do
    pages[#pages + 1] = i
  end
  pages[#pages + 1], pages[#pages + 2] = 43, 45
  credits.pages = pages
  return {
    title = "Digimon Story",
    charset = require("data.games.japan"),
    starters = { "アグモン", "ガブモン", "パタモン" },
    credits = credits,
    -- see src/rom/words.lua
    moved = {
      t1_gen = { { 37, 1 } },
      staff = { { 35, 100 }, { 43, -8 }, { 44, -7 } }, -- without those who brought it to the USA
    },
  }
end
