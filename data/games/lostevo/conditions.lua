-- What a form asks of the Digimon that becomes it: the kinds of src/rom/letrees.lua plus one, as the help texts of the
-- game write them out. The level (1) is known to the engine. Same form as data/games/dwds/conditions.lua. "Revived"
-- (11) means that its plate was put into the tree; here that is to own the plate, so the reader makes it 12.
return {
  [3] = { what = "atk", text = "Attack >= %s" },
  [4] = { what = "def", text = "Defense >= %s" },
  [5] = { what = "spd", text = "Speed >= %s" },
  [6] = { what = "aptitude", text = "Max level >= %s" },
  [7] = { what = "degree", text = "Ability >= %s" },
  [8] = { what = "loyalty", text = "Friendship >= %s%%" },
  [9] = { what = "owned", text = "has a %s", ref = "species" },
  [10] = { what = "known", text = "has befriended %s", ref = "species" },
  [12] = { what = "item", text = "has the DigiPlate of %s", ref = "item" },
}
