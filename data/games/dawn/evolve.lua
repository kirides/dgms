-- Digivolving, degenerating and creating Digimon from scan data in Dawn: tables of the program, see data/games/dwds/evolve.lua.
-- Verified in the code: up (0x0203109C), down and aptitude (0x02031DCC), scan (0x02032220), traits.
return {
  up = { address = 0x020EF1B0 },
  down = { address = 0x020EF204 },
  aptitude = { address = 0x020EF194 },
  scan = { address = 0x020EF2B8 },
  traits = { address = 0x020F01F0, count = 177, names = 0x020F4288, text = 9,
    -- kinds that name one element, by their help texts and (reduce) the code at overlay 2, 0x0224BC78
    elements = { count = 8, resist = { [5] = 2, [6] = 1, [7] = 6, [8] = 3, [9] = 8, [0xA] = 7, [0xB] = 5, [0x32] = 4 },
      reduce = { [0x24] = 2, [0x25] = 1, [0x26] = 6, [0x27] = 3, [0x28] = 8, [0x29] = 7, [0x2A] = 5 } } },
  maxTraits = 4,
  sees = { made = { [0] = 1, 2, 3, 4, 4, 4 }, raised = { [0] = 2, 3, 4, 4, 4, 4 } },   -- as in DS (overlay 7, 0x0228B398; 0x02030F78, 0x0203109C)
  oneStep = true,                               -- degenerating: one step at a time, when the conditions are met (overlay 7, 0x0228D45C)
  maxMoves = 4,                                 -- skills it knows besides that of its species; they stay when it changes its form (0x02031B30)
  anywhere = true,
  convertAt = 100, maxScan = 999, maxAll = 99999,
  obeys = { [0] = 1, 2, 3 },                    -- of Digimon World DS, not looked up here
}
