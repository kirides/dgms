-- Writes the table of the bosses for the mod "Boss Rematch" (data/mods/rematch/<game>.lua) out of a ROM: goes through
-- the scripts of all places of the areas behind the travel gate, takes every fixed battle whose first enemy stands on
-- the map, and plays the script on from there to see which flag says that it is won.
--   luajit tools/bosses.lua ROM > data/mods/rematch/dawn.lua
-- Left out: LEAVE, groups of one species, a second fight against the same one in a place, and rows of battles, which
-- have no flag of their own for the first one.
package.path = "./?.lua;" .. package.path
local Ghost = require("src.ghost")
local Plan = require("tests.storyplan")

-- The end of the stories, the rows of battles after it, and those who are no bosses
local LEAVE = {
  dwds = { map = { [14] = true, [151] = true, [152] = true, [168] = true } },
  dawn = { map = { [231] = true, [247] = true }, species = { [679] = true, [680] = true } },
  dusk = { map = { [231] = true, [247] = true }, species = { [679] = true, [680] = true } },
}
local WDS = { formation = 0xE9, place = { [0x25] = 4 }, call = 0x02 }
local DAWN = { formation = 0xDA, place = { [0x14F] = true, [0x150] = true }, call = 0x02 }
WDS.branch = "06 16 32 33 34 35 B5 B6 C0 C4 C5 107 108 154 155 157 158 167"
DAWN.branch = "06 A6 A7 16 B1 2A D5 D6 B5 B6 164 139 174 175 176 178"
WDS.stop, DAWN.stop = "00 03 38 39", "00 03 18 30 14E"

local f = assert(io.open(arg[1], "rb"))
local content = require("src.games").load(f:read("*a"))
f:close()
local id = content.game.id
local maps, ops, leave = content.maps, id == "dwds" and WDS or DAWN, LEAVE[id]
local mapscript = require("src.rom.mapscript")
local function numbers(text)
  local out = {}
  for h in text:gmatch("%x+") do
    out[tonumber(h, 16)] = true
  end
  return out
end
local branch, stop = numbers(ops.branch), numbers(ops.stop)

-- All commands of a script: visit(at, op, args, the way back out of the parts it is in)
local function walk(index, visit)
  local code, start, size = maps.code(index)
  if not start then return end
  local seen, todo = {}, { { start, {} } }
  local function add(at, back)
    if at ~= 0 then todo[#todo + 1] = { at, back } end
  end
  while #todo > 0 do
    local p, back = unpack(table.remove(todo))
    while p and not seen[p] do
      seen[p] = true
      local o = code:u16(p)
      local n = id == "dwds" and mapscript.size(code, p, size) or id ~= "dwds" and size(code, p)
      if not n then break end
      local a = {}
      for k = 1, n do
        a[k] = code:u16(p + 2 * k)
      end
      visit(p, o, a, back)
      local function far(k) return a[k] + a[k + 1] * 65536 end
      local after = p + 2 + 2 * n
      if branch[o] then add(after + 2 * a[1] - 2 * n, back) end
      if o == ops.call then
        local deeper = { unpack(back) }
        deeper[#deeper + 1] = after
        add(far(1), deeper)
      end
      if id == "dwds" then
        if o == 0x93 then add(far(1), {}) end
      elseif o == 0x1B then
        add(far(7), {})
      elseif o == 0x14F or o == 0x150 then
        add(far(8), {})
      elseif o == 0xEE or o == 0x8A then
        add(far(1), {})
      elseif o == 0x14D or o == 0x14E then
        add(far(3), {})
        for k = 0, a[1] - 1 do
          add(far(6 + 3 * k), {})
        end
      end
      if stop[o] then
        p = nil
      elseif o == 0x01 or o == 0x07 then
        p = p + 2 + 2 * a[1]
      elseif o == 0x04 then
        p = far(1)
      else
        p = after
      end
    end
  end
end

-- Plays on from the command at p: the first battle there, and the first flag of its own that is set after the victory
local general = { [0x3ED] = id == "dwds", [0xC38] = id ~= "dwds" }
local function fight(index, p, back)
  local state = Ghost.world({ rank = 5, party = {}, reserve = {}, farm = {} })
  local script = Ghost.begin(content, state, index, -1)
  script.pc = p
  for i, at in ipairs(back) do
    script.stack[i] = at
  end
  local battle, flag
  local known, before, answer = state.flags, {}, nil
  for _ = 1, 3000 do
    local ok, q = pcall(script.resume, script, answer)
    answer = nil
    if battle then
      local new = {}
      for n, on in pairs(known) do
        if on and not before[n] and not general[n] then new[#new + 1] = n end
      end
      table.sort(new)
      flag = flag or new[1]
    end
    if not ok or q.type == "map" or q.type == "stop" or q.type == "idle" then break end
    if q.type == "choice" then answer = 0 end
    if q.type == "battle" then
      if battle then break end
      battle, answer = q, "win"
      for n, on in pairs(known) do
        before[n] = on
      end
    end
  end
  return battle, flag
end

local plan = Plan.new(content, {})
-- Where the player can come near x, y, for somebody this large: there, or the nearest place for which it holds
local function spot(index, sprite, x, y)
  local g, parts = plan:ground(index), {}
  for k in pairs(maps.info(index).triggers) do
    local ax, ay = maps.arrival(index, k)
    local part = ax and Plan.on(g, ax, ay)
    if part then parts[part] = true end
  end
  local function near(px, py)
    local x1, y1, x2, y2 = plan:box({ sprite = sprite, x = px, y = py })
    for cy = math.max(0, math.ceil(y1 / g.cell)), math.min(g.h - 1, math.floor(y2 / g.cell)) do
      for cx = math.max(0, math.ceil(x1 / g.cell)), math.min(g.w - 1, math.floor(x2 / g.cell)) do
        if parts[g.part[cy * g.w + cx]] then return true end
      end
    end
  end
  for r = 0, 160, 8 do
    for _, d in ipairs({ { 0, 1 }, { 1, 1 }, { -1, 1 }, { 1, 0 }, { -1, 0 }, { 0, -1 } }) do
      if near(x + d[1] * r, y + d[2] * r) then return x + d[1] * r, y + d[2] * r, r end
    end
  end
end

-- Another place near x, y with room around it, away from the ways out and from everybody the scripts put there: for the
-- time after the story, when a machine often stands where the boss was
local function beside(index, x, y, people)
  local g, parts, rects = plan:ground(index), {}, {}
  for k, t in pairs(maps.info(index).triggers) do
    local ax, ay = maps.arrival(index, k)
    local part = ax and Plan.on(g, ax, ay)
    if part then parts[part] = true end
    rects[#rects + 1] = t
  end
  local function good(cx, cy, tight)
    for dy = tight and -2 or -4, tight and 1 or 2 do
      for dx = tight and -3 or -5, tight and 3 or 5 do
        local px, py = cx + dx, cy + dy
        if px < 0 or py < 0 or px >= g.w or py >= g.h or not parts[g.part[py * g.w + px]] then return false end
      end
    end
    local qx, qy = cx * g.cell, cy * g.cell
    for _, t in ipairs(rects) do
      local m = tight and 8 or 24
      if qx > t.x1 * 8 - m and qx < t.x2 * 8 + 8 + m and qy > t.y1 * 8 - m and qy < t.y2 * 8 + 8 + m then
        return false
      end
    end
    for _, p in ipairs(people) do
      if math.abs(p[1] - qx) < 36 and math.abs(p[2] - qy) < 28 then return false end
    end
    return true
  end
  for _, tight in ipairs({ false, true }) do
    local bx, by, least
    for cy = 0, g.h - 1 do
      for cx = 0, g.w - 1 do
        local dx, dy = cx * g.cell - x, cy * g.cell - y
        local d = dx * dx + 2 * dy * dy
        if d < (least or 200 ^ 2) and good(cx, cy, tight) then
          bx, by, least = cx * g.cell, cy * g.cell, d
        end
      end
    end
    if bx then return bx, by end
  end
  return x, y
end

local areas = {}
for index = 0, maps.count - 1 do
  local script = maps.info(index) and Ghost.begin(content, Ghost.world({ rank = 5 }), index, -1)
  local env = script and script.env
  if env and env.gates then
    for k = 0, env.gates.count - 1 do
      areas[env.gates.names[k]] = { k = k, flag = env.gates.flags + k }
    end
  elseif env and env.areas then
    for k, l in ipairs(env.areas) do
      areas[l.name] = areas[l.name] or { k = k - 1, flag = l.flag }
    end
  end
  if next(areas) then break end
end

local list, have = {}, {}
for index = 0, maps.count - 1 do
  local info = maps.info(index)
  local area = info and areas[info.name]
  if area and not leave.map[index] then
    local fights, people, everybody = {}, {}, {}
    walk(index, function(p, o, a, back)
      if ops.place[o] and a[2] < 0xFFF0 and a[2] > 8 and a[3] < 0xFFF0 then
        people[a[1]] = people[a[1]] or { a[2], a[3] }
        everybody[#everybody + 1] = { a[2], a[3] }
      end
      if o == ops.formation then fights[#fights + 1] = { p, back, a } end
    end)
    for _, l in ipairs(fights) do
      local main
      for k = 1, 5 do -- the first one that is no part of another
        local sp = content.species[l[3][k]]
        if sp and not sp.partOf and (not main or people[sp.walker] and not people[content.species[main].walker]) then
          main = l[3][k]
        end
      end
      local walker = main and content.species[main].walker
      local at = walker and people[walker]
      local same = 0
      for k = 1, 5 do
        if l[3][k] == main then same = same + 1 end
      end
      local key = index .. ":" .. tostring(walker)
      if at and same == 1 and not have[key] and not have[main] and not (leave.species or {})[main] then
        local q, flag = fight(index, l[1], l[2])
        local x, y, off = spot(index, walker, at[1], at[2])
        if q and flag and x then
          have[key], have[main] = true, true
          list[#list + 1] = {
            id = main,
            area = area,
            map = index,
            x = x,
            y = y,
            beside = { beside(index, x, y, everybody) },
            flag = flag,
            q = q,
          }
          io.stderr:write(
            ("%3d %-16s %-16s lv%-3d flag %X moved %d\n"):format(
              index,
              info.name,
              content.species[main].name,
              content.species[main].wild.level,
              flag,
              off
            )
          )
        else
          io.stderr:write(("%3d left out: %d %s %s %s\n"):format(index, main, tostring(q), tostring(flag), tostring(x)))
        end
      end
    end
  end
end

print(
  "-- Made by tools/bosses.lua. Bosses of the story and of quests that stand on a map: { species, area of the travel"
)
print(
  "-- gate, flag of the gate, place, x, y, x and y beside it, flag of the victory, { members }, { their places },\n-- battlefield, tune }"
)
print("-- stylua: ignore")
print("return {")
for _, b in ipairs(list) do
  local members, places = table.concat(b.q.members, ", "), table.concat(b.q.places or {}, ", ")
  print(
    ("  { %d, %d, 0x%X, %d, %d, %d, %d, %d, 0x%X, { %s }, { %s }, %s, %s },"):format(
      b.id,
      b.area.k,
      b.area.flag,
      b.map,
      b.x,
      b.y,
      b.beside[1],
      b.beside[2],
      b.flag,
      members,
      places,
      tostring(b.q.background),
      tostring(b.q.music)
    )
  )
end
print("}")
