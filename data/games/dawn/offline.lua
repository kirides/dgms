-- What Digimon World Dawn and Dusk give only by trading or matching with the other game, made available alone; read by
-- src/offline.lua. The same changes as the mod "dawn-dusk-offline" of the Digital World Patcher. One list for both:
-- each game has places of its own, and the wild ones that live only in the places of one game appear at the same depth
-- in those of the other.
return {
  gates = true,
  wild = {
    -- for Dawn: from Magnet Mine to Task Canyon, from Shadow Abyss to Highlight Haven
    { species = 87, from = 20, to = 29 }, -- Moonmon
    { species = 123, from = 20, to = 29 }, -- Keramon
    { species = 73, from = 20, to = 29 }, -- Kuramon
    { species = 236, from = 21, to = 30 }, -- Tsuchidarumon
    { species = 81, from = 52, to = 50 }, -- Tsumemon
    { species = 291, from = 54, to = 50 }, -- SkullGreymon
    { species = 407, from = 55, to = 51 }, -- Piedmon
    -- for Dusk: from Task Canyon to Magnet Mine
    { species = 86, from = 29, to = 20 }, -- Sunmon
    { species = 75, from = 29, to = 20 }, -- Chibomon
    { species = 100, from = 29, to = 20 }, -- Guilmon
    { species = 145, from = 30, to = 21 }, -- Kudamon
    { species = 418, from = 32, to = 23 }, -- Imperialdramon Fighter Mode
  },
}
