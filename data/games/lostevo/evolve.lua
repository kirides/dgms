-- Rules of digivolution in Lost Evolution for src/evolve.lua. `up` and `down` (percent of each stat that is left) come
-- from the program, see src/rom/lostevo.lua.
return {
  maxMoves = 4,
  maxTraits = 4,
  maxAll = 999999,
  keepExp = true,
  maxScan = 255,
  convertAt = 100,
  toBank = true, -- where one goes that is made from scan data
  over = 155, -- so much more than that counts in full (0x020B0100)
  -- Scan data for one defeated by its stage (0x02252820): at least, and by chance up to so much more; first while there
  -- is less than 100 %, then after that. What the team wears comes on top.
  scanned = {
    { 20, 5, 2, 2 },
    { 15, 5, 1, 1 },
    { 15, 5, 1, 1 },
    { 5, 5, 1, 0 },
    { 4, 4, 1, 0 },
    { 20, 0, 1, 0 },
  },
  oneStep = true, -- back to the form before
  -- The page of the forms (0x0210C354, 0x0210C5F4, 0x020F4DD0): only those one step back and one step on. One is a mere
  -- shape without a name, and out of reach, while a plate of the present form, one of its own or a thing on the way to
  -- it is missing. Back to any form that becomes this one, which asks what it asks on the way up (0x0210C764).
  near = true,
  keepsGear = true, -- what it wears stays on (0x020B0680 leaves it alone)
  floor = true, -- no stat falls below what is usual for the new form
  -- "Ability" counts the stages it went up and down, at most this many; one made from more scan data than needed can have
  -- as many as that was (0x020B01F4), `degreeMost`
  degrees = 100,
  -- Digimon Load: so much more of it for the same stage, race and family, up to `most`
  load = { alike = 5, most = 255 },
  obeys = {},
  isSet = function(...) return require("src.leworld").isSet(...) end, -- is a plate in its tree
  -- What stops it: "plates" while one of the species is not in its tree (0x020AD5A4)
  refuses = function(state, content, id)
    for _, plate in ipairs((content.plates or {})[id] or {}) do
      if not require("src.leworld").isSet(state, plate) then return "plates" end
    end
  end,
  bring = function(...) return require("src.leworld").bring(...) end, -- a new form comes with its plates
  percent = function(...) return require("src.leworld").percent(...) end, -- how well the plates of a species are repaired
}
