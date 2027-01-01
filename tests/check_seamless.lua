-- Can one walk through the whole world that the mod "seamless" makes, and does it look like its places? With real ROMs:
--   DWDS_ROM=... luajit tests/check_seamless.lua
package.path = "./?.lua;" .. package.path
local Walk = require("src.walk")
local body = require("data.ui.field").body
local NEAR = 12 -- px: some entrances lie half in a wall, the scripts lead out of there

local SMALL = 40 -- spots: what is no larger is a gap between two walls and no ground of its own

-- The spots (every 2 px) where a body fits, in parts that hang together: { [spot] = part }, { [part] = spots }.
-- wall(x, y) for w x h px; the number of a spot counts in the world, where it lies at ox, oy
local function parts(wall, w, h, ox, oy, W)
  local sum = {} -- walls to the upper left of each px
  for x = 0, w do
    sum[x] = 0
  end
  for y = 1, h do
    local row, at = 0, y * (w + 1)
    sum[at] = 0
    for x = 1, w do
      if wall(x - 1, y - 1) then row = row + 1 end
      sum[at + x] = sum[at - w - 1 + x] + row
    end
  end
  local part, size, n = {}, {}, 0
  for y = 2 * body.h, h, 2 do
    for x = body.w, w - body.w, 2 do
      local a, b = (y - 2 * body.h) * (w + 1) + x, y * (w + 1) + x
      if sum[b + body.w] - sum[a + body.w] - sum[b - body.w] + sum[a - body.w] == 0 then
        part[(y + oy) * W + x + ox] = 0
      end
    end
  end
  for y = 2 * body.h, h, 2 do
    for x = body.w, w - body.w, 2 do
      local key = (y + oy) * W + x + ox
      if part[key] == 0 then
        n = n + 1
        part[key] = n
        local queue, k = { key }, 1
        while queue[k] do
          for dy = -2, 2, 2 do
            for dx = -2, 2, 2 do
              local to = queue[k] + dy * W + dx
              if part[to] == 0 then
                part[to] = n
                queue[#queue + 1] = to
              end
            end
          end
          k = k + 1
        end
        size[n] = #queue
      end
    end
  end
  return part, size
end

-- Places that no exit joins must not touch: one could walk over from one to the other. The same goes for two parts of a
-- place that only a script leads between, like the platform of a boss behind a teleporter.
-- places: { { p = data, map, info } }, blocked(x, y) of the world. Returns what is wrong, one line each
local function shortcuts(maps, r, places, blocked)
  local W, all, at = r.w, {}, {}
  local same = {} -- parts that belong together: { [name] = name }
  local function root(a)
    while same[a] do
      a = same[a]
    end
    return a
  end
  for _, p in ipairs(places) do
    local d, map = p.p, p.map
    local part, size = parts(map.blocked, map.w, map.h, d.x, d.y, W)
    all[#all + 1] = { place = d.place, part = part, size = size, d = d, info = p.info }
    at[d.place] = all[#all]
  end
  local function on(a, x, y) -- the part at px x, y of the place, or the next one
    x, y = math.floor((x + a.d.x) / 2) * 2, math.floor((y + a.d.y) / 2) * 2
    for far = 0, 48, 2 do
      for dy = -far, far, 2 do
        for dx = -far, far, 2 do
          local n = a.part[(y + dy) * W + x + dx]
          if n and a.size[n] > SMALL and math.max(math.abs(dx), math.abs(dy)) == far then return a.place .. "/" .. n end
        end
      end
    end
  end
  for _, a in ipairs(all) do
    for k, to in pairs(a.d.joins) do
      local t, e = a.info.triggers[k], a.info.exits[k]
      local one = on(a, (t.x1 + t.x2 + 1) * 4, (t.y1 + t.y2 + 1) * 4)
      local other = on(at[to], maps.arrival(to, e.trigger))
      if one and other and root(one) ~= root(other) then same[root(one)] = root(other) end
    end
  end
  local world = parts(blocked, r.w, r.h, 0, 0, W)
  local first, wrong, seen = {}, {}, {}
  local function tell(a, b, key)
    if seen[a .. b] then return end
    seen[a .. b] = true
    wrong[#wrong + 1] = ("%s: one can walk from %s to %s, at %d,%d"):format(r.id, a, b, key % W, math.floor(key / W))
  end
  for y = 0, r.h, 2 do
    for x = 0, W - 1, 2 do
      local key = y * W + x
      local n = world[key]
      for i = 1, n and #all or 0 do
        local a = all[i]
        local m = a.part[key]
        if m and a.size[m] > SMALL then
          local name = a.place .. "/" .. m
          first[n] = first[n] or name
          if root(first[n]) ~= root(name) then tell(first[n], name, key) end
          for j = 1, #all do
            local b, joined = all[j], j == i
            for _, to in pairs(a.d.joins) do
              joined = joined or to == all[j].place
            end
            for _, d in ipairs(joined and {} or { 0, 2, 2 * W }) do
              local o = b.part[key + d]
              if o and b.size[o] > SMALL then tell(name, b.place .. "/" .. o, key) end
            end
          end
        end
      end
    end
  end
  return wrong
end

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
    local wrong = shortcuts(maps, r, places, blocked)
    assert(#wrong == 0, table.concat(wrong, "\n"))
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

for id, name in pairs({ dwds = "DWDS_ROM" }) do
  local path = os.getenv(name)
  if path then
    check(id, path)
  else
    print(name .. " is not set, " .. id .. " is left out")
  end
end
