-- Finds the tables of a ROM with the signatures alone, also when it is the known one (needs ROMs, so not part of the
-- normal tests):
--   luajit tests/check_locate.lua ROM [id of the game whose signatures are used]
-- With the id of the sister game (dawn for Dusk, dusk for Dawn) what is found is compared with the addresses that stand
-- in data/games: two programs in which nearly everything lies elsewhere.
package.path = "./?.lua;" .. package.path
local Locate, nds, Games = require("src.rom.locate"), require("src.rom.nds"), require("src.games")
local r = require("src.rom.romfile").file(assert(io.open(assert(arg[1], "give the path of a ROM"), "rb")))
local real = Games.find(r)
local game = arg[2] and require("data.games." .. arg[2] .. ".game") or real
local sig = require("data.games." .. game.id .. ".signature")
local clock = os.clock()
local id = Locate.identity(r, sig.overlays)
print(("identity %s: %s, %.0f ms"):format(id, sig.known[id] or "unknown", (os.clock() - clock) * 1000))
clock = os.clock()
local moves, missing = Locate.search(Locate.regions(r, sig.overlays), sig.addresses)
print(("search: %.0f ms"):format((os.clock() - clock) * 1000))
local all, moved, wrong = 0, 0, #missing
for a, to in pairs(moves) do
  all, moved = all + 1, moved + (a ~= to and 1 or 0)
end
for _, a in ipairs(missing) do
  print(("%08X not found"):format(a))
end

-- Both games side by side: whatever is an address in one has to be found where the other says it is
local seen = {}
local function compare(a, b, path)
  if seen[a] then return end
  seen[a] = true
  for k, v in pairs(a) do
    local w = b[k]
    if type(v) == "table" and type(w) == "table" then
      compare(v, w, path .. "." .. tostring(k))
    elseif sig.addresses[v] and moves[v] ~= w then
      wrong = wrong + 1
      print(("%s.%s: %08X found at %08X, but it is %s"):format(path, tostring(k), v, moves[v] or 0, tostring(w)))
    end
  end
end
compare(game, real, game.id)
print(("%d tables, %d elsewhere, %d wrong"):format(all, moved, wrong))
os.exit(wrong == 0 and 0 or 1)
