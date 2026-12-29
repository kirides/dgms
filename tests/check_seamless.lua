-- Can one walk through the whole world that the mod "seamless" makes, and does it look like its places? With real ROMs:
--   DWDS_ROM=... DAWN_ROM=... luajit tests/check_seamless.lua
package.path = "./?.lua;" .. package.path
local Walk = require("src.walk")
local body = require("data.ui.field").body

local function check(id, path)
  local f = assert(io.open(path, "rb"))
  local rom = f:read("*a")
  f:close()
  local game = require("data.games." .. id .. ".game")
  local maps = require(game.reader).load(rom, game).maps
  for _, r in ipairs(require("data.mods.seamless." .. id)) do
    local places, open = {}, {}
    for i, p in ipairs(r.places) do
      places[i] = { p = p, map = maps.load(p.place), info = maps.info(p.place) }
      for k, to in pairs(p.joins) do
        assert(places[i].info.exits[k].map == to, ("%s: exit %d of %d leads elsewhere"):format(r.id, k, p.place))
      end
    end
    for i = 1, #r.open, 4 do
      for y = r.open[i + 1], r.open[i + 1] + r.open[i + 3] - 1 do
        for x = r.open[i], r.open[i] + r.open[i + 2] - 1 do
          open[y * r.w + x] = true
        end
      end
    end
    local function blocked(x, y)
      for _, p in ipairs(places) do
        if not p.map.blocked(x - p.p.x, y - p.p.y) then return false end
      end
      return not open[math.floor(y / 8) * r.w + math.floor(x / 8)]
    end
    -- from an entrance of the first place, in steps of 2 px
    local first, start = places[1], nil
    for k in pairs(first.info.triggers) do
      local x, y = maps.arrival(first.p.place, k)
      if x and not start and Walk.corners(blocked, x + first.p.x, y + first.p.y, body) == 0 then
        start = { x + first.p.x, y + first.p.y }
      end
    end
    assert(start, "no entrance of the first place is free")
    local seen, queue, h, ways = { [start[2] * r.w + start[1]] = true }, { start }, 1, {}
    while queue[h] do
      local x, y = queue[h][1], queue[h][2]
      h = h + 1
      for i, p in ipairs(places) do
        if not p.map.blocked(x - p.p.x, y - p.p.y) then ways[i] = (ways[i] or 0) + 1 end
      end
      for dy = -2, 2, 2 do
        for dx = -2, 2, 2 do
          local key = (y + dy) * r.w + x + dx
          if not seen[key] then
            seen[key] = true
            if Walk.corners(blocked, x + dx, y + dy, body) == 0 then queue[#queue + 1] = { x + dx, y + dy } end
          end
        end
      end
    end
    for i, p in ipairs(places) do
      assert((ways[i] or 0) > 500, ("%s: %d is out of reach"):format(r.id, p.p.place))
      print(("%s: %d, %d spots in reach"):format(r.id, p.p.place, ways[i]))
    end
  end
end

for id, name in pairs({ dwds = "DWDS_ROM", dawn = "DAWN_ROM" }) do
  local path = os.getenv(name)
  if path then
    check(id, path)
  else
    print(name .. " is not set, " .. id .. " is left out")
  end
end
