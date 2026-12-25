-- Sunburst and Moonlight, the Japanese Dawn and Dusk: another font, and dat/MSG.PAK is divided in another way. Its
-- texts get the file and number they have in the USA versions, so that every language fits (src/rom/dwtexts.lua).
-- Found by laying the scripts of both side by side: 497 of 501 have the same commands, and only the texts below have
-- other numbers.
local files = {}
for i = 9, 33 do
  files[i] = i + (i < 22 and 4 or 5)
end
return function(game)
  local credits, pages = {}, { 0 }
  for k, v in pairs(game.credits) do
    credits[k] = v
  end
  for i = 2, 34 do
    pages[#pages + 1] = i
  end
  pages[#pages + 1], pages[#pages + 2] = 43, 44
  credits.pages = pages
  return {
    title = game.id == "dusk" and "Digimon Story Moonlight" or "Digimon Story Sunburst",
    starters = { "アグモン", "ガブモン", "パタモン" },
    credits = credits,
    more = { 467, 10 }, -- the USA versions have ten menu sprites more, from here on
    moved = { ["2"] = { { 37, 1 } }, ["4"] = { { 56, 1 }, { 60, 2 }, { 64, 3 } } }, -- see src/rom/words.lua
    charset = require("data.games.japan"),
    layout = {
      count = 138, -- files here
      -- { [number here] = number there }; the others have the same number
      files = files,
      -- From `first` on the texts of the scripts are in one row, `per` in each file
      first = 34,
      per = 100,
      -- { number here, how many, file there, number there, how many in each of its files }. script: scripts name them by
      -- the number there.
      rows = {
        { 0, 5026, 39, 0, 200, script = true },
        { 5026, 3991, 39, 5088, 200, script = true },
        { 9017, 62, 39, 5026, 200, script = true }, -- the teams to choose from
        { 9079, 96, 39, 9079, 200, script = true },
        { 9175, 515, 26, 0, 1000, steps = true }, -- steps of the quests; there they count from 0
        { 9700, 516, 12, 1, 1000 }, -- skills
        { 10217, 111, 39, 9175, 200, script = true },
      },
    },
  }
end
