-- Where items and shops are in the ROM and how a shop picks its stock.
return {
  useTable = 0x0210BC6C,
  useCount = 0x32, -- 24 bytes each
  gear = { -- dat/eq/<n>: 8 records of 82 bytes behind 8 offsets
    { category = "weapon", from = 0x32, to = 0xBA },
    { category = "armor", from = 0xBB, to = 0x162 },
    { category = "ring", from = 0x163, to = 0x1AC },
  },
  keys = { from = 0x1AD, to = 0x1F2 },
  sets = { 0x02116998, 36 },
  -- By the number script opcode 0xCA opens them with: { address, count } of u16 item ids.
  shops = {
    [0] = {
      type = "gear",
      name = "Equipment",
      weapons = { 0x02138328, 3 },
      armor = { 0x02138350, 7 },
      rings = { 0x02138494, 21 },
    },
    [1] = {
      type = "gear",
      name = "Rare equipment",
      rare = true,
      weapons = { 0x02138330, 3 },
      armor = { 0x02138340, 7 },
      rings = { 0x021385B0, 33 },
    },
    [2] = { type = "items", name = "Items", items = { 0x0213857C, 25 } },
    [3] = { type = "items", name = "Rare items", rare = true, items = { 0x021384C0, 22 } },
    [4] = { type = "farm", name = "Farm service" }, -- 0x020D0E60; rules: offers, buy, sell, renovate in src/farm.lua
    [5] = { type = "goods", name = "Farm goods" }, -- 0x020CF04C; rules: buyGood, sellGood
  },
  -- Weapons and armour change (0x020D3428): for every race two different tiers are drawn, so 16 of each are on sale
  -- next to the fixed ones. A number below `roll[rank]` picks the first band it is under.
  stock = {
    flag = 0x3F0, -- cleared by the story: draw again at the next visit
    [false] = {
      roll = { [0] = 110, 150, 180, 200, 215, 215 },
      bands = { { 60, 0 }, { 110, 1 }, { 150, 2 }, { 180, 3 }, { 200, 23 }, { 215, 4 } },
    },
    [true] = {
      roll = { [0] = 110, 110, 110, 150, 200, 215 },
      bands = { { 60, 23 }, { 110, 4 }, { 150, 24 }, { 180, 5 }, { 200, 6 }, { 215, 7 } },
    },
  },
}
