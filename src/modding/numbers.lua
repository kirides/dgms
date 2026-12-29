-- What a mod adds, one of the engine or of others, is called "<id of the mod>:<name>", in the mod, in other mods and in saves. While the game
-- runs each has a number like everything of the game itself: from FIRST on, given when a name is first heard of, and the
-- same until the program ends, whether its mod is on or not. So numbers from FIRST on must never be written anywhere.
-- (From 100000 on come guests, see src/mods.lua.)
local N = { FIRST = 50000, LAST = 99999 }
local numbers, names, last = {}, {}, N.FIRST - 1

function N.isName(s) return type(s) == "string" and s:match("^[a-z][a-z_]*:[a-z0-9_]+$") ~= nil end

-- kind: "species", "skills", "items" or "traits", the tables of the content; more for what has no number in saves
function N.of(kind, name)
  local key = kind .. "/" .. name
  if not numbers[key] then
    if last >= N.LAST then error("too much was added by mods", 0) end
    last = last + 1
    numbers[key], names[last] = last, name
  end
  return numbers[key]
end

function N.isOurs(n) return type(n) == "number" and n >= N.FIRST and n <= N.LAST end
function N.name(n) return names[n] end
-- What to write down or to sort by instead of n, the same in every run: the name, or n itself if it is of the game
function N.key(n) return names[n] or n end
-- ... and back
function N.number(kind, key) return N.isName(key) and N.of(kind, key) or key end
-- Order of such numbers that is the same in every run: those of the game first, then by name
function N.before(a, b)
  local x, y = N.key(a), N.key(b)
  if type(x) == type(y) then return x < y end
  return type(x) == "number"
end
function N.mod(name) return name:match("^(.-):") end

return N
