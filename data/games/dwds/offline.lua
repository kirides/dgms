-- What Digimon World DS gives only over wireless (Digimon Matching), made available alone; read by src/offline.lua.
-- The same changes as the mod "ds-offline" of the Digital World Patcher (mods/ds-offline/mod.json). Values as in the
-- ROM: EXP is stored divided by 10.
return {
  routes = { -- from, to, level, condition (conditions.lua), its value
    { 144, 242, 62, 17, 90 }, -- MetalGreymon to Omnimon; asked to have befriended Omnimon itself
    { 175, 287, 62, 8, 2000 }, -- Antylamon to ChaosGallantmon; the same
    { 173, 245, 70, 9, 4000, back = true }, -- Paildramon to Imperialdramon Paladin Mode
    { 178, 253, 70, 2, 4000, back = true }, -- WarGrowlmon to Gallantmon Crimson Mode
    { 78, 71, 15, back = true }, -- Sukamon to Numemon
    { 71, 152, 30, back = true }, -- Numemon to Digitamamon
  },
  -- Everything else of the Veemon line digivolves from these two. rate: out of 10000.
  -- The mod leaves out groups 54 and 55 (area 15), as a ROM has no room for a ninth formation; here Veemon lives there,
  -- too.
  wild = {
    { species = 9, rate = 1500, step = 400, areas = { 1, 2 } }, -- Chibomon in Data Forest
    { species = 13, rate = 1200, step = 400, areas = { 13, 14, 15, 16, 17, 18 } }, -- Veemon in Sheer Valley
  },
}
