-- Digivolving, degenerating and creating Digimon from scan data: tables of the program (verified in the ROM's code).
return {
  -- What a stat becomes, in percent of the full value before; one row for each type of the NEW form (game.statTypes)
  up = { address = 0x0210AE20 },                -- 0x020A23E4
  down = { address = 0x0210AE74 },              -- 0x020A1F30; 10 less for each further step down
  aptitude = { address = 0x0210AE04 },          -- added when degenerating: [step before][step after]
  -- A created one gets this many thousandths of a percent more of each stat for each percent of scan data (0x020A1C70)
  scan = { address = 0x0210AEC8 },
  traits = { address = 0x0210C11C, count = 177, names = 0x02110974, text = 20 },   -- message file of their help
  maxTraits = 4,
  downFlag = 0x84,                              -- story flag that allows degenerating
  downItem = 430,                               -- the Return Chip, which the story gives at that point; only for the text that says why
  convertAt = 100, maxScan = 999, maxAll = 99999,   -- percent needed; limits of scan data and of the EXP of one race
  -- The page of its forms shows later ones only up to a stage of each Digimon's own: one further than it ever was (0x02295378; written by
  -- 0x020A2894 and 0x020A23E4). By stage, 5 = Armor: the stage shown for a new one, and after digivolving, by the highest it had before.
  -- Digivolving itself does not ask for it.
  sees = { made = { [0] = 1, 2, 3, 4, 4, 4 }, raised = { [0] = 2, 3, 4, 4, 4, 4 } },
  -- Highest stage that listens to a tamer of rank 0, 1, ...; above it a Digimon disobeys one time in three (0x0224F570)
  obeys = { [0] = 1, 2, 3 },
}
