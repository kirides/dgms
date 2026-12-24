-- Calumon's report about the farms, src/scenes/report.lua. Colours after the original: green boards before a blue map.
return {
  ground = { 0.13, 0.71, 1 },
  lines = { 0.32, 0.86, 1 },
  every = 8, -- behind everything, where the game has no picture for it
  strip = 24,
  titleAt = { 12, 6 }, -- of a title that is a picture
  foot = 48,
  margin = 8,
  gap = 8,
  board = { 0.73, 1, 0.55 }, -- what the words stand on
  plate = { 0.73, 1, 0.55 }, -- behind the name of the farm
  ink = { 0.03, 0.3, 0.46 },
  name = { 0.02, 0.2, 0.5 },
  good = { 0, 0.34, 0.1 },
  bad = { 0.66, 0.06, 0.04 },
  line = { 0.25, 0.78, 0.45 },
  chosen = { 0.96, 1, 0.88 },
  band = { 0, 0.34, 0.24 }, -- the chosen row, the strip with the title
  -- the words that are in the pictures of the original
  titles = {
    growth = "Digimon Growth",
    events = "Live Event Results",
    goods = "Goods Report",
    food = "Food Status",
    work = "Work Report",
    search = "Investigation Report",
    today = "Today's Digifarm",
    good = "GOOD!",
    bad = "BAD...",
  },
  gold = { { 1, 0.95, 0.62 }, { 1, 0.7, 0.5 }, { 0, 0.36, 0.26 } }, -- titles: upper half, lower half, outline
  wood = { 0.42, 0.2, 0.16 },
  flag = { 1, 1, 0.82 },
  daysAt = 70, -- where the count of days stands
  days = { 0.45, 0.22, 0.05 },
  today = { { 1, 0.95, 0.6 }, { 1, 0.78, 0.3 }, { 0.3, 0.13, 0.02 } },
  next = { { 1, 0.95, 0.85 }, { 1, 0.9, 0.75 }, { 0.75, 0.16, 0 } },
  back = { { 0.9, 1, 1 }, { 0.75, 0.95, 1 }, { 0.05, 0.1, 0.6 } },
}
