-- Which places tools/seamless.lua joins to one world, for each game. Everything else is found in the ROM: where the
-- places lie beside each other, where one picture ends and the next begins, and what fills the gaps.
--   places   numbers of the places; those that an exit leads to from another one of the list are joined
--   at       only where the tool can't see how two places lie: { [place] = { x, y } }, px from the first place
--   arrows   sprites of the arrows at the exits, which are left out where places are joined
return {
  dwds = {
    { id = "data_forest", places = { 14, 15, 16, 17, 18 }, arrows = { 459 } },
  },
  dawn = {
    { id = "chip_forest", places = { 70, 71, 72, 73 }, arrows = {} },
  },
}
