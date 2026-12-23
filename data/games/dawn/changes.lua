-- The large bosses of Dawn and Dusk that change during the battle, by the species with the HP: below so many percent of its HP, and what changes
-- (overlay 2, 0x02248638, the same in Dusk at 0x02248838; read by running the routine for every boss and HP). See Combat.change.
local all = { "resist", "atk", "def" }
local grim = { { 50, { "resist" } } }
local gaio = { { 80, { "resist" } }, { 50, { "resist", "atk", "spirit" } }, { 30, { "resist", "def" } } }
local dracmon = { { 90, { "resist", "spirit" } }, { 70, { "resist", "spirit" } }, { 50, all } }
local last = { { 80, { "resist" } }, { 60, { "resist", "atk" } }, { 40, { "resist", "def" } } }
local sea = { { 70, { "resist" } }, { 40, { "resist", "def" } } }
local steel = { { 70, { "resist" } }, { 40, { "resist", "atk" } } }
return {
  [502] = grim, [555] = grim, [558] = grim,                   -- Grimmon
  [505] = { { 60, all } },                                   -- Ophanimon Chaos Mode
  [508] = { { 60, all } },                                   -- ChaosGallantmon, Chaos Mode
  [511] = { { 80, { "resist", "def" } }, { 40, all } },      -- ChaosGrimmon
  [514] = { { 80, { "resist", "spirit" } }, { 60, { "resist", "def", "spirit" } }, { 40, { "resist", "atk", "spirit" } } }, -- ExoGrimmon
  [518] = sea, [521] = sea,                                  -- WaruSeadramon, SkullBaluchimon
  [524] = steel, [527] = steel,                              -- Spinomon, Mercurimon
  [530] = gaio, [691] = gaio,                                -- Gaiomon
  [533] = dracmon, [697] = dracmon,                          -- GranDracmon
  [536] = last, [538] = last,
}
