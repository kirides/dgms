-- The scripts of Digimon Story: Lost Evolution, as an object like that of src/rom/mapscript.lua (requests and host
-- calls are described there). Read from the handlers behind the table at 0x02153074; a command that is not listed is
-- skipped by its argument count.
--
-- Words of 32 bits. A script sets its place up, then goes round in its main loop: 0x38 runs what the player set off.
-- Zones (0x34), people (0x35), wild ones (0x63) and the menu (0x45) each have a script of their own; that one runs
-- first and says with 0x37 what the main loop has to do then. Arguments from 0x80000000 on read one of the 8 local
-- variables. Directions count from 0 up clockwise, positions are numbers of the points of the place. Speeds: 4096 is a
-- pixel.
local bit = require("bit")
local mapscript = require("src.rom.mapscript")
local band, rshift = bit.band, bit.rshift
local ask, serve, COMPARE = mapscript.ask, mapscript.serve, mapscript.COMPARE
local M = { WILD = "wild" }

local OPS = {}
-- Arguments of each command from 0 on
-- stylua: ignore
local COUNTS = {
  [0] = 0, 1, 1, 1, 3, 1, 1, 0, 1, 2, 1, 1, 2, 2, 2, 1, 1, 2, 2, 2, 2, 3, 2, 3, 1, 1, 1, 1, 2, 2, 0, 0,
  1, 1, 5, 1, 1, 1, 0, 0, 1, 1, 0, 1, 1, 1, 1, 3, 4, 4, 4, 1, 4, 11, 3, 1, 0, 0, 0, 10, 2, 0, 2, 3,
  5, 0, 1, 1, 4, 1, 3, 2, 4, 1, 5, 6, 6, 5, 2, 4, 2, 3, 2, 2, 0, 5, 3, 1, 2, 10, 3, 1, 0, 3, 0, 1,
  0, 0, 0, 2, 0, 5, 1, 1, 1, 0, 4, 1, 1, 0, 7, 2, 5, 1, 4, 4, 2, 1, 1, 1, 1, 2, 1, 1, 2, 0, 0, 5,
  9, 0, 5, 4, 7, 3, 3, 1, 2, 4, 0, 0, 0, 3, 2, 2, 1, 0, 0, 0, 1, 1, 1, 1, 1, 2, 1, 1, 0, 1, 0, 4,
  1, 1, 0, 0, 0, 0, 0, 5, 0, 1, 0, 2, 1, 0, 0, 1, 0, 3, 5, 2, 0, 1, 2, 0, 0, 0, 2, 3, 3, 1, 0, 1,
  2, 8, 1, 1, 5, 4, 0,
}
local JUMP = { [1] = true, [2] = true, [3] = true, [5] = true, [10] = true }
-- Commands whose first argument is where to go when a test fails, and those that name another script
local ELSE = { [13] = true, [21] = true, [33] = true, [47] = true, [48] = true, [49] = true }
for _, o in ipairs({ 115, 137, 141, 171 }) do
  ELSE[o] = true
end
local OTHER = { [6] = 1, [8] = 1, [22] = 2, [55] = 1 }

local function signed(v) return v >= 0x80000008 and v - 0x100000000 or v end

-- The command at p: its number, the arguments, where the next one begins. dialect: another game with the same machine
-- (src/rom/sxscript.lua), which knows its own commands and the numbers they have here
local function fetch(r, p, dialect)
  local o = r:u32(p)
  if dialect then return dialect.fetch(r, p, o, signed) end
  local n = COUNTS[o]
  if not n then error("unknown opcode " .. o, 0) end
  if o == 48 or o == 49 then n = 2 + 2 * r:u32(p + 8) end
  if o == 90 and r:u32(p + 12) % 2 == 1 then n = 5 end
  if o == 110 and band(r:u32(p + 12), 0x7C0) ~= 0 then n = 9 end
  local a = {}
  for i = 1, n do
    a[i] = signed(r:u32(p + 4 * i))
  end
  return o, a, p + 4 + 4 * n
end

-- Goes through everything that can be reached from `start`: use(command, arguments). Returns whether all of it are
-- commands that exist.
function M.walk(s, start, use)
  local r, seen, open, whole = s.code, {}, { start }, true
  while #open > 0 do
    local p = table.remove(open)
    while p and p > 0 and p + 4 <= r.n and not seen[p] do
      seen[p] = true
      local ok, o, a, nx = pcall(fetch, r, p, s.dialect)
      if not ok then
        whole = false
        break
      end
      use(o, a)
      if ELSE[o] then open[#open + 1] = a[1] end
      if OTHER[o] then open[#open + 1] = a[OTHER[o]] end
      if s.dialect and s.dialect.ENDS[o] then break end
      p = JUMP[o] and a[1] or o ~= 0 and o ~= 7 and nx or nil
    end
  end
  return whole
end

-- The machine -----------------------------------------------------------------
local VM = setmetatable({}, { __index = mapscript })
VM.__index = VM
VM.TALK = 1000 -- zones have numbers up to 800 here

-- env: code, points, zones, zone(corners) -> rectangle, start, place, flags, vars, items, host, text(id, inserts,
-- slot), person(n) -> { sprite, name, face, species } of a character, itemName(id), mapOf(number of a file) -> place
function M.new(env)
  local s = setmetatable(mapscript.new(env), VM)
  s.talks, s.areas = {}, {}
  if not env.sheets then env.sheets = {} end
  return s
end

function VM:child(start, slot, env)
  local kid = M.new(setmetatable({ start = start }, { __index = env or self.env }))
  kid.side, kid.parallel, kid.above, kid.parent = true, self.parallel, false, self
  self.kids[#self.kids + 1] = kid
  if slot then self.slots[slot] = kid end
  return kid
end

local function stopKid(kid)
  M.drop(kid)
  for _, k in ipairs(kid.kids) do
    stopKid(k)
  end
  kid.dead, kid.wants = true, false
end

-- Is there something to do for this event? The number of a zone, TALK + slot of a person, or WILD
function VM:handler(event)
  if event == M.WILD then return self.wild end
  if event >= self.TALK then return self.talks[event - self.TALK] end
  return self.areas[event]
end
function VM:answers(event) return self:handler(event) ~= nil end

function VM:value(v)
  if v >= 0x80000000 then return self.locals[v - 0x80000000] or 0 end
  return v
end

function VM:step()
  self.steps = self.steps + 1
  if self.steps > 20000 then
    self.steps = 0
    ask({ type = "wait", ticks = 1 })
  end
  self.at = self.pc
  local o, a, nx = fetch(self.env.code, self.pc, self.env.dialect)
  self.pc = nx
  local f = OPS[o]
  if f then
    return f(self, function(i) return self:value(a[i]) end, a)
  end
end

local function on(o, f) OPS[o] = f end
local function pause(n) ask({ type = "wait", ticks = n }) end
local function has(s, n) return s.env.flags[n] == true end
local function test(s, a, yes)
  if not yes then s.pc = a[1] end
end

-- Flow ------------------------------------------------------------------------
on(0, function(s)
  local back = s.back
  if back then -- the script of a zone or a person is over
    s.back, s.pc, s.stack = nil, back.pc, back.stack
    return
  end
  serve(s)
  while true do
    if s.side then
      M.drop(s)
      ask({ type = "stop" })
    end
    serve(s)
    ask({ type = "stop" })
  end
end)
for o in pairs(JUMP) do
  on(o, function(s, _, a)
    if a[1] <= s.at then -- a loop: side scripts that wait for something get on
      serve(s)
      if s.side then pause(1) end
    end
    s.pc = a[1]
  end)
end
on(6, function(s, v)
  s.stack[#s.stack + 1] = s.pc
  s.pc = v(1) -- a side script may be told the address
end)
on(7, function(s)
  s.pc = table.remove(s.stack)
  if not s.pc then OPS[0](s) end
end)
on(11, function(s, v)
  local n = v(1)
  serve(s)
  if n > 0 then pause(n) end
end)
on(8, function(s, _, a) s:child(a[1]) end)
on(22, function(s, v, a)
  local old = s.slots[v(1)]
  if old and not old.dead then stopKid(old) end
  s:child(a[2], v(1))
end)
on(23, function(s, v) -- the script of another file beside this one
  local env = s.env.other and s.env.other(v(2))
  if env then s:child(env.start, v(1), setmetatable(env, { __index = s.env })) end
end)
on(26, function(s, v)
  for n, kid in pairs(s.slots) do
    if v(1) == -1 or n == v(1) then stopKid(kid) end
  end
end)
on(27, function(s, v)
  for n, kid in pairs(s.slots) do
    while (v(1) == -1 or n == v(1)) and not kid.dead do
      if kid.wants or not s.parallel then
        if kid.q then
          kid:advance(ask(kid.q))
        else
          kid:advance()
        end
      else
        pause(1)
      end
    end
  end
end)
on(28, function(s, v) -- a script at the side writes into the main one, 29 reads there (0x0209CB08)
  if s.parent then s.parent.locals[v(1)] = v(2) end
end)
on(29, function(s, v)
  if s.parent then s.locals[v(2)] = s.parent.locals[v(1)] or 0 end
end)

-- The main loop: tell the engine that the player may walk, and do what the event asked for
on(55, function(s, _, a) s.main = a[1] ~= 0 and a[1] or nil end)
on(56, function(s)
  serve(s)
  if s.main then
    s.stack[#s.stack + 1], s.pc, s.main = s.at, s.main, nil
    return
  end
  if s.side then return end
  s:tell("ready")
  local event = ask({ type = "idle" })
  local at = event and s:handler(event)
  if at then
    s.back, s.stack, s.pc = { pc = s.at, stack = s.stack }, {}, at
  end
end)

-- Tests: the first argument is where to go when they fail ---------------------
on(13, function(s, _, a) test(s, a, false) end) -- a button is held
on(14, function() pause(30) end) -- wait for a button
on(33, function(s, _, a) test(s, a, false) end)
on(21, function(s, v, a)
  local which = v(2) -- may itself be in a local variable, as before the ending of Super Xros Wars
  test(s, a, COMPARE[band(rshift(which, 12), 0xF)](s.locals[band(which, 0xFF)] or 0, v(3)))
end)
on(47, function(s, v, a) test(s, a, has(s, v(2)) == (v(3) ~= 0)) end)
on(48, function(s, _, a)
  local ok = true
  for i = 3, #a, 2 do
    ok = ok and has(s, a[i]) == (a[i + 1] ~= 0)
  end
  test(s, a, ok)
end)
on(49, function(s, _, a)
  local ok = false
  for i = 3, #a, 2 do
    ok = ok or has(s, a[i]) == (a[i + 1] ~= 0)
  end
  test(s, a, ok)
end)
on(115, function(s, v, a) -- does someone look one of these ways?
  local dir = s:tell("looks", v(2))
  test(s, a, dir ~= nil and band(rshift(v(3), M.compass(dir)), 1) == 1)
end)
on(136, function(s, v, a) s.locals[a[2]] = s:tell("own", "able", v(1)) or -1 end)
on(137, function(s, v, a) test(s, a, (s:tell("count", "points") or 0) >= v(2)) end)
on(141, function(s, v, a) test(s, a, (s:tell("carries", v(2)) or 0) >= v(3)) end)
on(171, function(s, _, a) test(s, a, false) end)
on(192, function(s, v) -- wait for a flag
  for _ = 1, 600 do
    if has(s, v(1)) == (v(2) ~= 0) then return end
    pause(1)
  end
end)

-- Flags and variables ---------------------------------------------------------
on(45, function(s, v) s.env.flags[v(1)] = true end)
on(46, function(s, v) s.env.flags[v(1)] = nil end)
on(12, function(s, _, a) s.locals[a[1]] = math.floor(math.random() * s:value(a[2])) end)
on(15, function(s, _, a) s.locals[a[1]] = s.locals[a[1]] + 1 end)
on(16, function(s, _, a) s.locals[a[1]] = s.locals[a[1]] - 1 end)
on(17, function(s, v, a) s.locals[a[1]] = s.locals[a[1]] + v(2) end)
on(18, function(s, v, a) s.locals[a[1]] = s.locals[a[1]] - v(2) end)
on(19, function(s, v, a) s.locals[a[1]] = v(2) end)

-- The place -------------------------------------------------------------------
-- 0 up, then clockwise -> the numbers of src/rom/fieldsprites.lua, and back
local TURN = { [0] = 0, 1, 2, 3, 7, 6, 5, 4 }
function M.dir(n) return TURN[n % 8] end
function M.compass(dir)
  for n = 0, 7 do
    if TURN[n] == dir % 8 then return n end
  end
end
local function pace(n) return n ~= 0 and math.abs(n) / 4096 or nil end

-- The player is only there in places that say so
on(50, function(s) s:tell("show", 0, false) end)
on(52, function(s, v, a)
  local z = s.env.zones[v(1)]
  if not z then return end
  s.areas[v(1)] = a[2] ~= 0 and a[2] or nil
  s:tell(a[2] ~= 0 and "trigger" or "spot", v(1), s.env.zone(z, v(3) == 3))
end)
-- How far in front of the others: 2 in front, 7 the usual, 12 behind (0x020A6D34)
M.DEPTH = 5
local function person(s, v, a, tell)
  local p, who, slot = s.env.points[v(1)], s.env.person(v(4)), v(3)
  if not p then return end
  s.talks[slot] = a[2] ~= 0 and a[2] or nil
  if who and who.sprite then
    tell("place", slot, {
      sprite = who.sprite,
      x = p[1] + v(10),
      y = p[2] + v(11),
      slot = slot,
      dir = M.dir(v(5)),
      pose = math.floor(v(6) / 2) % 2 == 1 and 100 + v(5) or nil, -- a movement instead of a direction
      depth = 7 - v(7),
      layer = v(8),
      open = v(6) % 2 == 0, -- nobody bumps into it, such as an opened gate (0x0209E34C)
    })
  end
end
on(53, function(s, v, a)
  person(s, v, a, function(...) s:tell(...) end)
end)
on(54, function(s, v)
  s:tell("show", 0, true)
  s:tell("face", 0, M.dir(v(1)))
  s:tell("followers")
end)
on(125, function(s) s:tell("followers") end)
on(126, function(s)
  for i = 1, 3 do
    s:tell("remove", i)
  end
end)
on(129, function(s) s:tell("still") end)
on(83, function(s, v) s:tell("remove", v(1)) end)
local function clear(s)
  s.talks = {}
  s:tell("clear")
end
on(51, clear)
on(84, function(s) -- the player and those who follow go, since others play them now (0x0209F408); 54 brings them back
  s:tell("show", 0, false)
  OPS[126](s)
end)
on(132, function(s, v)
  local who = v(3) >= 0 and s.env.person(v(3)) or nil
  s:tell("look", v(2), who and who.sprite, M.dir(v(4)))
end)
on(70, function(s, v)
  local map, at = s.env.mapOf(v(1)), v(2)
  while true do
    ask(map and { type = "map", map = map, trigger = at } or { type = "stop" })
  end
end)

-- People ----------------------------------------------------------------------
-- A walk with a movement of its own: `anim` as the number in the sprite, -1 for the usual one
local function going(s, slot, anim) s:tell("pose", slot, anim >= 0 and anim or nil) end
on(75, function(s, v)
  going(s, v(1), v(2))
  s:tell("move", v(1), v(3), v(4), pace(v(5)), true)
end)
on(76, function(s, v)
  going(s, v(1), v(2))
  s:tell("shift", v(1), v(3), v(4), pace(v(5)), true)
end)
on(77, function(s, v)
  local p = s.env.points[v(3)]
  going(s, v(1), v(2))
  if p then s:tell("move", v(1), p[1], p[2], pace(v(4)), true) end
end)
on(127, function(s, v)
  going(s, v(1), v(2))
  s:tell("follow", v(1), v(3), pace(v(4)))
end)
on(78, function(_, v) ask({ type = "arrive", slot = v(1) }) end)
on(79, function(s, v) s:tell("pose", v(1), v(2) >= 0 and v(2) or nil, v(3) > 0 and v(3) or nil) end)
on(80, function(_, v) ask({ type = "arrive", pose = v(1) }) end)
-- Ways to stand: 1 as usual, 3, 4 (talking) and 5 have pictures of their own
local STATES = { [3] = 0x11, [4] = 0x19, [5] = 0x21 }
local function stand(s, slot, state, dir, top) -- top: somebody on the upper screen
  local function tell(...)
    if top then return s:tell("top", ...) end
    return s:tell(...)
  end
  if dir >= 0 then tell("face", slot, M.dir(dir)) end
  local at = STATES[state]
  if at and state ~= 5 then
    dir = dir >= 0 and dir or M.compass(tell("looks", slot) or 7)
    at = at + dir
  end
  tell("pose", slot, at)
end
on(114, function(s, v) stand(s, v(1), v(2), v(3)) end)
on(106, function(s, v) -- turns to somebody
  local x, y = s:tell("at", v(1))
  local tx, ty = s:tell("at", v(2))
  if not (x and tx) then return end
  s:tell("toward", v(1), tx - x, ty - y)
  stand(s, v(1), v(3), -1)
end)
on(81, function(s, v) s:tell("emote", v(1), v(2)) end)
on(82, function(_, v) ask({ type = "arrive", bubble = v(1) }) end) -- until the bubble over somebody is gone

-- The view --------------------------------------------------------------------
on(71, function(s, v) s:tell("center", v(1)) end)
on(72, function(s, v) s:tell("camera", v(1) + 128, v(2) + 96, pace(v(3))) end)
on(74, function(s, v)
  local x, y = s:tell("at", v(1))
  if v(2) == 0 and v(3) == 0 then
    s:tell("glide", v(1), pace(v(4)))
  elseif x then
    s:tell("camera", x - v(2), y - v(3), pace(v(4)))
  end
end)
on(73, function() ask({ type = "arrive", slot = "camera" }) end)
on(86, function(s, v)
  local out, white = v(1) % 2 == 1, v(1) >= 2 and { 1, 1, 1 } or nil
  s.fading = v(3)
  if v(2) ~= 0 then s:tell("top", "dim", out, white, v(3)) end
  if v(2) == 1 then return end
  s:tell("fade", out, white, v(3))
end)
on(87, function(s)
  if s.fading and s.fading > 0 then pause(s.fading) end
  s.fading = nil
end)
on(88, function(s, v)
  if v(1) ~= 1 then s:tell("fade", v(2) ~= 0, nil, 0) end
  if v(1) ~= 0 then s:tell("top", "dim", v(2) ~= 0, nil, 0) end
end)

-- Pictures of the size of a screen, one behind the other: layer 0 is in front. Those of a lost battle are left out.
local SKIP = { [16] = true, [18] = true }
local function sheet(s, screen, layer, n, row)
  if screen == 0 then
    s.env.row = row
    return s:tell("sheet", layer, n >= 0 and n or nil)
  end
  local sheets, list, slots = s.env.sheets, {}, {}
  local before = next(sheets)
  sheets[layer] = n >= 0 and n or nil
  for i = 3, 0, -1 do
    if sheets[i] then
      list[#list + 1], slots[#slots + 1] = sheets[i], i
    end
  end
  if #list > 0 then
    s:tell("stage", list, slots)
  elseif before then
    s:tell("top", "fade", true)
  end
end
on(68, function(s, v)
  if not SKIP[v(3)] then sheet(s, v(1), v(2), v(3), v(4)) end
end)

-- Where such a picture stands, at once (131) or on its way there (130), and how much of a layer is mixed with what lies
-- behind it: in percent, the layer as a bit (34)
local function slide(s, screen, ...)
  if screen ~= 0 then return s:tell("top", "slide", ...) end
  return s:tell("slide", ...)
end
on(131, function(s, v) slide(s, v(1), v(2), v(3), v(4)) end)
on(130, function(s, v) slide(s, v(1), v(2), v(3), v(4), v(5) / 4096) end)
on(34, function(s, v)
  for layer = 0, 3 do
    if v(1) == 0 and v(2) == 2 ^ layer then
      s:tell("mix", layer, math.floor(v(4) * 0.16) / 16, math.floor(v(5) * 0.16) / 16)
    end
  end
end)
-- Moving colours of such a picture, as in src/rom/maps.lua: v(4) of all colours, those of the picture begin at its row
on(193, function(s, v)
  if v(2) ~= 0 then return end
  local from = v(4) - 16 * (s.env.row or 0)
  s:tell("cycle", v(1), { from = from, count = v(5), step = v(6), wait = math.max(1, math.floor(v(7) / 4096)) })
end)
on(194, function(s, v) s:tell("cycle", v(1)) end)
-- A part of such a picture on the map, all numbers in tiles: from where in it, how large, and to where
on(89, function(s, v)
  if v(1) ~= 0 then return end
  local n = v(3)
  s:tell("patch", v(2), n >= 0 and n or nil, v(5) * 8, v(6) * 8, v(7) * 8, v(8) * 8, v(9) * 8, v(10) * 8)
end)

-- A picture for each script ----------------------------------------------------
local function show(s, ...)
  if s.fx.top then return s:tell("top", ...) end
  return s:tell(...)
end
local function drop(s)
  if s.fx then show(s, "effectGone", s.fx) end
  s.fx = nil
end
M.drop = drop
-- row: the row of the console's colours it uses
local function picture(s, screen, id, anim, x, y, row)
  drop(s)
  s.fx = { x = x, y = y, top = screen ~= 0, row = row }
  show(s, "effect", s.fx, id, x, y, true)
  show(s, "effectAnim", s.fx, math.max(0, anim))
end
on(59, function(s, v) picture(s, v(1), v(2), v(3), v(4), v(5), v(6)) end)
-- Colours of the row v(2) move on by v(5) in a ring: v(4) of them from v(3) on. Fireworks get other colours by that.
on(85, function(s, v)
  if v(1) ~= 0 then return s:tell("top", "hue", v(2), v(3), v(4), v(5)) end
  s:tell("hue", v(2), v(3), v(4), v(5))
end)
on(128, function(s, v)
  local p = s.env.points[v(4)]
  if p then picture(s, v(1), v(2), v(3), p[1], p[2]) end
end)
on(60, function(s, v)
  if s.fx then show(s, "effectAnim", s.fx, v(1), v(2) > 0 and v(2) or nil) end
end)
on(61, function(s)
  if s.fx then ask({ type = "arrive", effect = s.fx, top = s.fx.top }) end
end)
on(62, function(s, v)
  local p = s.fx
  if not p then return end
  p.x, p.y = v(1), v(2)
  show(s, "effectMove", p, 0, p.x, p.y, p.x, p.y)
end)
on(63, function(s, v)
  local p = s.fx
  if not p then return end
  local x, y, speed = v(1), v(2), pace(v(3)) or 1000
  local far = math.sqrt((x - p.x) ^ 2 + (y - p.y) ^ 2)
  p.left = math.ceil(far / speed)
  show(s, "effectMove", p, p.left, (x + p.x) / 2, (y + p.y) / 2, x, y)
  p.x, p.y = x, y
end)
on(65, function(s)
  if s.fx and (s.fx.left or 0) > 0 then pause(s.fx.left) end
end)
on(66, function(s)
  if s.fx then show(s, "effectHide", s.fx, false) end
end)
on(67, function(s)
  if s.fx then show(s, "effectHide", s.fx, true) end
end)
on(100, drop)

-- Words -----------------------------------------------------------------------
local function say(s, slot, who, id)
  local p = who and s.env.person(who)
  ask({
    type = "say",
    text = s.env.text(id, s.inserts),
    name = p and p.name,
    slot = slot,
    face = p and p.face,
    strip = s.strip,
    mon = p and p.species,
  })
end
-- The box of the words that follow: screen, kind and, with 1, the column and the row where it stands (0x0209F604)
on(90, function(s, v) s.strip = { v(2), band(v(3), 1) == 1 and v(5) or nil } end)
on(93, function(s, v) say(s, v(1), v(2) > 0 and v(2) or nil, v(3)) end)
-- One of the player's Digimon that he talks to, not on the map: who it is knows the one that runs the script. With 1
-- there are eight texts in a row, one for each personality.
on(159, function(s, v) say(s, v(2), nil, v(3) + (v(1) == 1 and s:tell("own", "voice") or 0)) end)
on(110, function(s, v, a)
  local kind, rows = band(v(3), 15), {}
  for i = 1, kind == 8 and 4 or kind == 4 and 3 or 2 do
    rows[i] = s.env.text(v(3 + i), s.inserts)
  end
  local question = kind == 1 and s.env.text(v(7), s.inserts) or nil
  s.locals[a[2]] = ask({ type = "choice", options = rows, question = question }) or 0
end)
-- A name is typed; the texts that follow say it (0x020A330C, for a farm 0x020A3528)
local function named(what)
  return function(s, v)
    ask({ type = "mode", mode = 0, name = what })
    s.inserts[v(1)] = s:tell("own", "called", what) or ""
  end
end
on(144, named("digimon"))

-- Sound -----------------------------------------------------------------------
on(41, function(s, v)
  local n = v(1)
  if n == -2 then n = s.env.stage and s.env.stage[6] or -1 end
  s.env.vars.tune = n >= 0 and n or nil
  s:tell("music", n >= 0 and n or nil)
end)
on(97, function(s) s.kept = s.env.vars.tune end)
on(98, function(s)
  if s.kept then OPS[41](s, function() return s.kept end) end
end)
on(43, function(s, v) -- from 10000 on: that sound stops
  local n = v(1)
  if n >= 10000 then
    s:tell("hush", n - 10000)
  elseif n >= 0 then
    s:tell("sound", n)
  end
end)
on(189, function(s) s:tell("cleared") end) -- the save after the ending (0x020A45C4)
on(44, function(s, v) -- until that sound is over
  local left, unknown = s:tell("soundLeft", v(1))
  while unknown do -- it is still being made
    pause(1)
    left, unknown = s:tell("soundLeft", v(1))
  end
  left = left or 0
  if left > 0 then pause(math.ceil(left * 60)) end
end)

-- Battles ---------------------------------------------------------------------
local WON, LOST = 100, 101 -- these flags say so
on(99, function(s, v, a)
  s.wild = a[2] ~= 0 and a[2] or nil
  s:tell("zone", 0, s.wild and (v(1) >= 0 and v(1) or s.env.place) or nil)
end)
-- 0x69 begins to tell who fights, 0x65 the enemies by place, 0x67 music, 0x68 background; 0x60 fights, without them
-- against the wild ones of the place
on(105, function(s) s.fight = { members = {}, places = {}, mayLose = true } end)
on(101, function(s, v)
  for i = 1, 5 do
    if s.fight and v(i) >= 0 then
      table.insert(s.fight.members, s.env.enemy(v(i)))
      table.insert(s.fight.places, i)
    end
  end
end)
on(103, function(s, v)
  if s.fight then s.fight.music = v(1) end
end)
on(104, function(s, v)
  if s.fight then s.fight.background = v(1) end
end)
on(96, function(s)
  local f = s.fight or { wild = true, mayLose = true, members = {}, places = {} }
  s.fight, f.type = nil, "battle"
  local won = ask(f) == "win"
  s.env.flags[WON], s.env.flags[LOST] = won or nil, not won or nil
end)
on(109, function(s)
  s:tell("heal")
  s:tell("fade", false, nil, 0)
end)
on(138, function(s) s:tell("heal") end)

-- What the player gets --------------------------------------------------------
on(121, function(s, v)
  s.inserts.item = s.env.itemName(v(1))
  s:tell("item", v(1), s.inserts.item, v(2))
end)
on(122, function(s, v) s:tell("money", v(1)) end)
on(123, function(s, v) s:tell("money", -v(1)) end)
on(142, function(s, v) s:tell("scan", v(1), v(2)) end)
on(143, function(s, v) s:tell("own", "fresh", v(1), v(2)) end)
on(145, function(s) s:tell("own", "join") end)
on(147, function(s) s:tell("alone") end)
on(148, function(s) s:tell("own", "join") end)
on(120, function(_, v) ask({ type = "mode", mode = 0, shop = v(1) }) end)
on(181, function(s, _, a) -- a password: which one it was, -1 for a wrong one (0x020AF8D4), 0 when nobody typed
  ask({ type = "mode", mode = 0, name = "password" })
  s.locals[a[1]] = s.env.vars.password or 0
  s.env.vars.password = nil
end)
on(140, function() ask({ type = "mode", mode = 0, union = 0 }) end)
on(151, function() ask({ type = "mode", mode = 0, lab = true }) end)
on(152, function() ask({ type = "mode", mode = 0, farm = true }) end)
on(154, function(s, v) s:tell("farm", v(1)) end)
on(155, named("farm"))
on(156, function(s) s:tell("own", "settle") end)
on(157, function(s, v) s:tell("own", "friendship", v(1)) end)

on(133, function(s, v, a) s.locals[a[2]] = s:tell("own", "query", v(1), v(3)) or 0 end)
on(141, function(s, v, a) test(s, a, (s:tell("own", "carries", v(2)) or 0) >= v(3)) end)
on(139, function(s) s:tell("own", "give") end)
on(137, function(s, v, a) -- how many plates were given away, and how many are missing to v(2)
  local n = s:tell("own", "given") or 0
  s.inserts[v(3)], s.inserts[v(4)] = tostring(n), tostring(v(2) - n)
  test(s, a, n < v(2))
end)
on(182, function(s, _, a)
  local x, y = s:tell("at", 0)
  s.locals[a[1]], s.locals[a[2]] = x or 0, y or 0
end)

-- Quests ----------------------------------------------------------------------
local PART = { [0] = "talk", "work", "report" }
on(171, function(s, v, a) test(s, a, s:tell("own", "quest") == PART[v(2)]) end)
on(174, function(s) s:tell("own", "told") end)
on(173, function(s) s:tell("own", "finish") end)
local GOT = { -- what is said about it, for one and for more
  use = { 2296, 2297 },
  weapon = { 2298, 2299 },
  armor = { 2298, 2299 },
  goods = { 2302, 2303 },
  plate = { 2304, 2304 },
  bug = { 2300, 2301 },
  key = { 2305, 2305 },
  money = { 2306, 2306 },
  points = { 2307, 2307 },
}
on(172, function(s, v)
  local kind, name, n = s:tell("own", "reward", v(1))
  if not kind then return end
  s.inserts[0], s.inserts[1] = name, tostring(n)
  local got = s.env.dialect and s.env.dialect.GOT or GOT
  say(s, 0, nil, got[kind][n > 1 and 2 or 1])
end)

-- The ports -------------------------------------------------------------------
-- Flags: from 300 on that a port is known, from 330 on that it is new; 360 to 362 the three parts of the world: the base
-- and the two continents (0x020ADCD0). The names of the ports are the texts from 53 on of the places; the first twelve
-- lie on the first continent.
local PORT = { known = 300, new = 330, part = 360, old = 363, count = 26, names = 53, split = 12 }
on(118, function(s, v)
  local f, n = s.env.flags, v(1)
  for i = 0, PORT.count - 1 do
    f[PORT.new + i] = nil
  end
  if n >= 0 and n < PORT.count and not f[PORT.known + n] then
    f[PORT.known + n], f[PORT.new + n] = true, true
  end
end)
on(117, function(s, v) s.env.flags[PORT.part + v(1)] = true end)
local function choose(s, rows, areas)
  rows[#rows + 1] = require("src.lang").text("gate.back")
  return ask({ type = "choice", options = rows, areas = areas, question = s.env.portName(0) }) or #rows - 1
end
on(119, function(s, _, a)
  local ids, rows, areas = {}, {}, { question = s.env.portName(0) }
  for i = 0, 2 do
    if s.env.flags[PORT.part + i] then
      ids[#ids + 1], rows[#rows + 1] = i, i == 0 and require("src.lang").text("gate.base") or s.env.portName(i)
      areas[#areas + 1] = { part = i, name = rows[#rows] }
    end
  end
  s.locals[a[1]] = ids[choose(s, rows, areas) + 1] or -1
end)
on(116, function(s, v, a)
  local f, ports, second = s.env.flags, s.env.ports, v(2) == 1
  local ids, rows, areas = {}, {}, ports and { ports = ports, second = second, unknown = {} }
  for i = second and PORT.split or 0, second and PORT.count - 1 or PORT.split - 1 do
    local known, p = f[PORT.known + i], ports and ports.ports[i]
    if known then
      ids[#ids + 1], rows[#rows + 1] = i, s.env.portName(PORT.names + i)
    end
    if p and known then
      areas[#areas + 1] = {
        k = i,
        name = p.name,
        about = p.about,
        x = p.x,
        y = p.y,
        picture = p.picture,
        species = p.species,
        new = f[PORT.new + i] and not f[PORT.old],
      }
    elseif p then
      areas.unknown[#areas.unknown + 1] = p
    end
  end
  local goal = ports and ports.goals[s:tell("own", "questPort") or -1]
  if goal and goal.second == second then areas.goal = goal end
  local n = ids[choose(s, rows, areas) + 1]
  if n then f[PORT.new + n] = nil end
  s.locals[a[1]] = n or -1
end)

-- For the commands of another game: to add some, and what those here are made of
M.on, M.tools =
  on, {
    stand = stand,
    person = person,
    sheet = sheet,
    slide = slide,
    pace = pace,
    pause = pause,
    test = test,
    has = has,
    named = named,
    say = say,
    clear = clear,
    run = function(n, s, ...) return OPS[n](s, ...) end,
  }

return M
