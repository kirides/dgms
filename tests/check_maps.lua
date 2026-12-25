-- Checks the field map reader against a real ROM (not part of the normal tests, which need no ROM).
-- ROM path: environment variable DWDS_ROM. Reads every script and loads the five Data Forest maps.
package.path = "./?.lua;" .. package.path
local path = assert(os.getenv("DWDS_ROM"), "set DWDS_ROM to the ROM path")
local f = assert(io.open(path, "rb"))
local rom = f:read("*a")
f:close()
local game = require("data.games.dwds.game")
local content = require(game.reader).load(rom, game)
local maps = content.maps
local exits, bad = 0, 0
for i = 0, maps.count - 1 do
  local info = assert(maps.info(i) or i == 0 and { exits = {} }, "no script for place " .. i) -- place 0 is empty
  for k, e in pairs(info.exits) do
    exits = exits + 1
    if not maps.info(e.map).triggers[e.trigger] then
      bad = bad + 1
      print("bad exit", i, k, e.map, e.trigger)
    end
  end
end
print(("%d scripts, %d exits, %d without a target"):format(maps.count, exits, bad))
assert(bad == 0)
for i = 14, 18 do
  local m = maps.load(i)
  assert(m.info.name == "Data Forest" and m.w == m.layers[1].w and m.h == m.layers[1].h, "map " .. i)
  for k in pairs(m.info.exits) do
    local x, y = maps.arrival(i, k)
    assert(not m.blocked(x, y), ("map %d: arrival %d is blocked"):format(i, k))
  end
  local g = maps.groups(i, { [0x71] = true, [0xA2] = true })
  assert(g[m.zone(m.w / 2, m.h / 2)] and content.groups[g[0]], "map " .. i .. " has no wild group")
  print(i, m.info.picture, m.w .. "x" .. m.h, #m.layers .. " layers", "group " .. g[0])
end
print("map checks passed")
