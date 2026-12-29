-- Can one walk through the whole world that the mod "seamless" makes, and does it look like its places? With real ROMs:
--   DWDS_ROM=... DAWN_ROM=... luajit tests/check_seamless.lua
package.path = "./?.lua;" .. package.path
local Walk = require("src.walk")
local body = require("data.ui.field").body
local NEAR = 12 -- px: some entrances lie half in a wall, the scripts lead out of there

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
    -- Everything that can be reached from (x, y) in steps of 2 px. Ladders are up to the scripts, so a place may have
    -- several parts that are not joined on foot.
    local function reach(x0, y0)
      local seen, queue, h = { [y0 * r.w + x0] = true }, { { x0, y0 } }, 1
      while queue[h] do
        local x, y = queue[h][1], queue[h][2]
        h = h + 1
        for dy = -2, 2, 2 do
          for dx = -2, 2, 2 do
            local key = (y + dy) * r.w + x + dx
            if not seen[key] and Walk.corners(blocked, x + dx, y + dy, body) == 0 then
              seen[key] = true
              queue[#queue + 1] = { x + dx, y + dy }
            end
          end
        end
      end
      return seen, h - 1
    end
    local at = {}
    for _, p in ipairs(places) do
      at[p.p.place] = p
    end
    -- where one comes out of exit k of p, in the world: the next spot there that is free
    local function arrival(p, k)
      local e = p.info.exits[k]
      local x, y = maps.arrival(e.map, e.trigger)
      x, y = x + at[e.map].p.x, y + at[e.map].p.y
      local best, bx, by = math.huge, x, y
      for dy = -NEAR, NEAR do
        for dx = -NEAR, NEAR do
          if dx * dx + dy * dy < best and Walk.corners(blocked, x + dx, y + dy, body) == 0 then
            best, bx, by = dx * dx + dy * dy, x + dx, y + dy
          end
        end
      end
      return bx, by
    end
    -- the exit of `to` that lies closest to where exit k of p comes out: there may be several ways between two places
    local function back(p, k, to)
      local e, best, nearest = p.info.exits[k], math.huge, nil
      local x, y = maps.arrival(e.map, e.trigger)
      for k2, from in pairs(to.p.joins) do
        local t = to.info.triggers[k2]
        if from == p.p.place then
          local d = math.abs((t.x1 + t.x2 + 1) * 4 - x) + math.abs((t.y1 + t.y2 + 1) * 4 - y)
          if d < best then
            best, nearest = d, k2
          end
        end
      end
      return nearest
    end
    local done = {}
    for _, p in ipairs(places) do
      for k, to in pairs(p.p.joins) do
        local home = back(p, k, at[to])
        assert(home, ("%s: no way back from %d to %d"):format(r.id, to, p.p.place))
        local x, y = arrival(p, k)
        local way = ("%d-%d %d,%d"):format(p.p.place, to, x, y)
        if p.p.place < to and not done[way] then
          done[way] = true
          local gx, gy = arrival(at[to], home)
          local seen, n = reach(x, y)
          local there = false
          for dy = -2, 2 do
            for dx = -2, 2 do
              there = there or seen[(gy + dy) * r.w + gx + dx]
            end
          end
          assert(there, ("%s: no way on foot between %d and %d"):format(r.id, p.p.place, to))
          print(("%s: %d - %d, %d spots in reach"):format(r.id, p.p.place, to, n))
        end
      end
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
