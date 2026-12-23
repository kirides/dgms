-- Where items and shops are in the ROM of Dawn; Dusk has the same with other addresses (data/games/dusk/game.lua).
local shops = {
  useTable = 0x020EF3A8, useFirst = 0x56, useCount = 0x39,     -- 20 bytes each
  use = { size = 20, tier = 6, price = 4, picture = 8, effect = 0xA, percent = 0xB, value = 0xC, targets = 0x13 },
  gear = {                                       -- dat/eq/<n>: 8 records of 72 bytes behind 8 offsets
    { category = "weapon", from = 0x8F, to = 0xB0 }, { category = "armor", from = 0xB1, to = 0xEA },
    { category = "ring", from = 0xEB, to = 0x120 },
  },
  -- The resistances in the order of the record, as numbers of `elements`: Light, Fire, Water, Wind, Dark, Earth, Steel, Thunder.
  -- Verified by the things that carry them only ("Fire Robe", "Magnet Ring").
  -- The program adds the resistances of a thing slot by slot to those of the Digimon (0x02056894), though both have the elements in another order:
  -- the Fire Robe and its like protect from something else than their names say. Seen in memory in a wild battle; `named` is
  -- the order by the names, which the fix "gear" uses (src/fixes.lua).
  gearRecord = { size = 72, price = 4, longPrice = true, elements = { 1, 2, 3, 4, 5, 6, 7, 8 }, named = { 1, 3, 7, 5, 2, 4, 6, 8 }, status = 0x2E, more = 0x38 },
  keys = { from = 0x121, to = 0x1A3 },
  carry = { gear = 99, together = true },        -- one bag of 99 for everything to wear (0x02139854)
  -- By the number script opcode 0xBB opens them with. Overlay 9 has a table of addresses for each kind; a list of u16 ends with 0xFFFF.
  overlay = 9, tables = { items = 0x02290890, gear = 0x022908B0, goods = 0x022908D0 },
  shops = { [0] = { type = "farm", name = "Farm Shop" }, { type = "farm", name = "Farm Shop" } },
}
for i = 0, 7 do
  shops.shops[2 + i] = { type = "goods", name = "Goods Shop", list = { "goods", i } }
  shops.shops[10 + i] = { type = "gear", name = "Equipment", list = { "gear", i } }        -- 10 and 18: the two clerks of the Shine Market in melonDS
  shops.shops[18 + i] = { type = "items", name = "Items", list = { "items", i } }
end
return shops
