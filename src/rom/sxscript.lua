-- The scripts of Digimon Story: Super Xros Wars. The machine is that of Lost Evolution (src/rom/lescript.lua, where the
-- commands are described), but the commands have other numbers, and some are new. Read from the handlers behind the table
-- at 0x021126D4. Most are translated into the number they have there; the new ones, and those for people on the upper
-- screen, get numbers from 1000 on and follow below. What is not listed is skipped by its argument count.
local bit = require("bit")
local lescript = require("src.rom.lescript")
local mapscript = require("src.rom.mapscript")
local band = bit.band
local ask, serve = mapscript.ask, mapscript.serve
local T = lescript.tools
local pace, pause, has = T.pace, T.pause, T.has
local OWN = 1000
-- What src/rom/lemaps.lua looks for: the command that leads to another place; and those after which nothing follows
local M = { LEAVE = OWN + 51, ENDS = { [OWN + 11] = true } }

-- Arguments of each command from 0 on
-- stylua: ignore
local COUNTS = {
  [0] = 0, 1, 1, 1, 3, 1, 1, 0, 1, 2, 1, 0, 1, 1, 2, 2, 2, 1, 1, 2, 2, 2, 2, 3, 2, 3, 1, 1, 1, 1, 2, 2,
  0, 0, 3, 3, 3, 1, 0, 0, 0, 1, 1, 0, 1, 1, 3, 4, 4, 4, 1, 3, 4, 11, 3, 1, 0, 0, 0, 3, 1, 2, 1, 6,
  6, 5, 2, 4, 2, 3, 2, 3, 5, 4, 4, 3, 4, 7, 3, 5, 2, 0, 0, 0, 2, 0, 2, 4, 1, 5, 5, 4, 10, 11, 5, 4,
  0, 10, 2, 0, 2, 3, 5, 0, 0, 9, 1, 5, 2, 1, 1, 2, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3, 0, 3, 1, 0, 3,
  0, 0, 3, 1, 1, 1, 0, 2, 0, 0, 1, 1, 1, 7, 2, 2, 2, 5, 1, 1, 1, 1, 1, 2, 3, 2, 4, 6, 0, 4, 3, 4,
  0, 2, 3, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 2, 3, 3, 2, 5, 4, 4, 1, 0, 2, 1, 0, 1, 1, 1, 2, 8, 1, 1,
  5, 5, 1, 1, 1, 0, 0, 1, 1, 1, 1, 0, 0, 1, 0, 1, 1, 0, 1, 4, 1, 2, 3, 3, 2, 2, 2, 1, 1, 0, 1, 0,
  1, 0,
}
-- The same command in Lost Evolution
-- stylua: ignore
local SAME = {
  [0] = 0, 1, 2, 3, 4, 5, 6, 7, 8, 9,
  [12] = 10, [13] = 11, [14] = 12, [15] = 13, [16] = 14, [17] = 15, [18] = 16, [19] = 17, [20] = 18, [21] = 19,
  [22] = 20, [23] = 21, [24] = 22, [25] = 23, [26] = 24, [27] = 25, [28] = 26, [29] = 27, [30] = 28, [31] = 29,
  [37] = 41, [41] = 43, [42] = 44, [44] = 45, [45] = 46, [46] = 47, [47] = 48, [48] = 49, [49] = 50, [52] = 52,
  [55] = 55, [56] = 56, [57] = 57, [59] = 86, [60] = 87, [61] = 88, [81] = 125, [85] = 84, [97] = 59, [98] = 60,
  [99] = 61, [100] = 62, [101] = 63, [103] = 65, [104] = 100, [105] = 128, [109] = 67, [110] = 66, [111] = 121,
  [112] = 122, [124] = 90, [127] = 93, [132] = 103, [133] = 104, [141] = 110, [142] = 124, [143] = 192,
  [158] = 141, [159] = 159, [160] = 140, [163] = 151, [164] = 152, [165] = 172, [166] = 173, [176] = 136,
  [177] = 130, [178] = 131, [182] = 143, [184] = 145, [188] = 182, [189] = 193, [190] = 194, [192] = 34,
  [202] = 155, [210] = 189,
}
-- What is said about a reward, for one and for more (0x0210A02C)
M.GOT = {
  use = { 5252, 5253 },
  weapon = { 5254, 5255 },
  armor = { 5254, 5255 },
  goods = { 5256, 5257 },
  score = { 5262, 5263 },
  key = { 5258, 5258 },
  money = { 5259, 5259 },
  points = { 5260, 5260 },
  melody = { 5264, 5265 },
}
-- Tests that never hold here: the first argument is where to go then
for _, o in ipairs({ 144, 145, 146, 170, 175, 179, 199, 205 }) do
  SAME[o] = 13
end

-- As fetch in src/rom/lescript.lua, which calls it with the number it has read
function M.fetch(r, p, o, signed)
  local n = COUNTS[o]
  if not n then error("unknown opcode " .. o, 0) end
  if o == 47 or o == 48 then n = 2 + 2 * r:u32(p + 8) end
  if o == 124 and r:u32(p + 12) % 2 == 1 then n = 5 end
  if o == 141 and band(r:u32(p + 12), 0x7C0) ~= 0 then n = 9 end
  local a = {}
  for i = 1, n do
    a[i] = signed(r:u32(p + 4 * i))
  end
  return SAME[o] or OWN + o, a, p + 4 + 4 * n
end

local function on(o, f) lescript.on(OWN + o, f) end

-- Tells it to the scene on the upper screen when that is meant
local function at(s, screen, name, ...)
  if screen ~= 0 then return s:tell("top", name, ...) end
  return s:tell(name, ...)
end
-- Into local variable i; some commands get -1 for what nobody wants to know
local function put(s, i, v)
  if i >= 0 and i < 8 then s.locals[i] = v end
end

-- Flow ------------------------------------------------------------------------
-- The script of another file takes the place of this one until 11 comes
on(10, function(s, v)
  local f = s.env.file(v(1))
  if not f then return end
  s.stack[#s.stack + 1] = { pc = s.pc, env = s.env }
  s.env = setmetatable({ code = f.code, points = f.points, zones = f.zones }, { __index = s.env })
  s.pc = f.start
end)
on(11, function(s)
  while #s.stack > 0 do
    local back = table.remove(s.stack)
    if type(back) == "table" then
      s.pc, s.env = back.pc, back.env
      return
    end
  end
  T.run(0, s)
end)
-- The variables of a side script: write, read, wait for a value
on(34, function(s, v)
  local kid = s.slots[v(1)]
  if kid then kid.locals[v(2)] = v(3) end
end)
on(35, function(s, v)
  local kid = s.slots[v(1)]
  if kid then put(s, v(3), kid.locals[v(2)] or 0) end
end)
on(36, function(s, v)
  local kid = s.slots[v(1)]
  for _ = 1, 3600 do
    if not kid or kid.dead or kid.locals[v(2)] == v(3) then return end
    if s.parallel then
      serve(s)
      pause(1)
    else -- nobody else moves it on
      kid:advance(kid.q and kid.wants and ask(kid.q) or nil)
    end
  end
end)

-- The place -------------------------------------------------------------------
on(50, function(s, v)
  s:tell("show", 0, false)
  if v(1) == 0 then T.run(126, s) end
end)
-- To a place; flags: 1 keeps where the player stands now, 2 goes back there
local BACK = 0x71
on(51, function(s, v)
  local vars, map, flags = s.env.vars, s.env.mapOf(v(1)), v(3)
  if band(flags, 1) ~= 0 then
    local x, y = s:tell("at", 0)
    vars.kept = { map = s.env.place, x = x, y = y }
  end
  if band(flags, 2) ~= 0 and vars.kept then
    map = vars.kept.map
    s.env.flags[BACK] = true
  end
  for i = 1000, 1031 do -- these last as long as one stays in a place (0x020541F8)
    s.env.flags[i] = nil
  end
  while true do
    ask(map and { type = "map", map = map, trigger = v(2) } or { type = "stop" })
  end
end)
on(54, function(s, v)
  local kept = s.env.vars.kept
  if s.env.flags[BACK] then
    s.env.flags[BACK] = nil
    if kept and kept.x then
      s:tell("move", 0, kept.x, kept.y)
      s:tell("rest")
    end
  end
  T.run(54, s, v)
end)
on(53, function(s, v, a)
  T.person(s, v, a, function(...) at(s, v(9), ...) end)
end)

-- People: the last argument is the screen in most of these --------------------
local function going(s, screen, slot, anim) at(s, screen, "pose", slot, anim >= 0 and anim or nil) end
on(63, function(s, v)
  going(s, v(6), v(1), v(2))
  at(s, v(6), "move", v(1), v(3), v(4), pace(v(5)), true)
end)
on(64, function(s, v)
  going(s, v(6), v(1), v(2))
  at(s, v(6), "shift", v(1), v(3), v(4), pace(v(5)), true)
end)
on(65, function(s, v)
  local p = s.env.points[v(3)]
  going(s, v(5), v(1), v(2))
  if p then at(s, v(5), "move", v(1), p[1], p[2], pace(v(4)), true) end
end)
on(66, function(_, v) ask({ type = "arrive", slot = v(1), top = v(2) ~= 0 }) end)
on(67, function(s, v) at(s, v(4), "pose", v(1), v(2) >= 0 and v(2) or nil, v(3) > 0 and v(3) or nil) end)
on(68, function(_, v) ask({ type = "arrive", pose = v(1), top = v(2) ~= 0 }) end)
on(69, function(s, v) at(s, v(3), "emote", v(1), v(2)) end)
on(70, function(_, v) ask({ type = "arrive", bubble = v(1), top = v(2) ~= 0 }) end)
on(71, function(s, v) at(s, v(1), "shadow", v(2), v(3) ~= 0) end)
on(72, function(s, v)
  going(s, v(5), v(1), v(2))
  at(s, v(5), "follow", v(1), v(3), pace(v(4)))
end)
on(73, function(s, v)
  local x, y = at(s, v(4), "at", v(1))
  local tx, ty = at(s, v(4), "at", v(2))
  if not (x and tx) then return end
  at(s, v(4), "toward", v(1), tx - x, ty - y)
  T.stand(s, v(1), v(3), -1, v(4) ~= 0)
end)
on(74, function(s, v) T.stand(s, v(1), v(2), v(3), v(4) ~= 0) end)
on(75, function(s, v)
  local dir = at(s, v(1), "looks", v(2))
  put(s, v(3), dir and lescript.compass(dir) or -1)
end)
on(76, function(s, v)
  local x, y = at(s, v(1), "at", v(2))
  put(s, v(3), math.floor(x or 0))
  put(s, v(4), math.floor(y or 0))
end)
-- Somebody looks like somebody else, with -1 like himself again
on(77, function(s, v)
  local who = v(3) >= 0 and s.env.person(v(3)) or nil
  at(s, v(1), "look", v(2), who and who.sprite, lescript.dir(v(4)))
end)
on(78, function(s, v) at(s, v(1), "show", v(2), v(3) ~= 0) end)
-- Somebody turns into one colour and back; 80 waits until that is over
local GLOW = 32 -- ticks, see G.lifted
on(79, function(s, v)
  local c, by = v(3), {}
  for i = 1, 3 do
    by[i] = c % 32 / 31 / 16
    c = math.floor(c / 32)
  end
  at(s, v(1), "glow", v(2), by)
end)
on(80, function(s, v)
  pause(GLOW)
  at(s, v(1), "glow", v(2), nil)
end)
on(82, function(s) s:tell("followers") end)
on(83, function(s) s:tell("followers") end)
on(84, function(s, v) at(s, v(2), "remove", v(1)) end)

-- The view --------------------------------------------------------------------
on(86, function(s, v)
  if v(1) < 0 then return at(s, v(2), "hold") end
  at(s, v(2), "center", v(1))
end)
on(87, function(s, v) at(s, v(4), "camera", v(1) + 128, v(2) + 96, pace(v(3))) end)
on(88, function(_, v) ask({ type = "arrive", slot = "camera", top = v(1) ~= 0 }) end)
on(89, function(s, v)
  local x, y = at(s, v(5), "at", v(1))
  if v(2) == 0 and v(3) == 0 then
    at(s, v(5), "glide", v(1), pace(v(4)))
  elseif x then
    at(s, v(5), "camera", x - v(2), y - v(3), pace(v(4)))
  end
end)
on(90, function(s, v)
  local p = s.env.points[v(2)]
  if p then at(s, v(1), "camera", p[1] - v(3), p[2] - v(4), pace(v(5))) end
end)

-- Pictures of the size of a screen --------------------------------------------
-- What the upper screen shows at rest: here nothing is there then
local REST = 51
on(91, function(s, v) T.sheet(s, v(1), v(2), v(1) == 1 and v(3) == REST and -1 or v(3), v(4)) end)
on(92, function(s, v, a) T.run(89, s, v, a) end)
-- Where one stands: from its corner, or so that a point lies in the middle
local function scrolled(s, screen, layer, x, y)
  s.env.rolled = s.env.rolled or {}
  s.env.rolled[4 * screen + layer] = { x, y }
  T.slide(s, screen, layer, -x, -y)
end
on(94, function(s, v)
  local x, y, p = v(4), v(5), v(3) >= 0 and s.env.points[v(3)]
  if p then
    x, y = p[1] - x - 128, p[2] - y - 96
  end
  scrolled(s, v(1), v(2), x, y)
end)
on(95, function(s, v)
  local old = (s.env.rolled or {})[4 * v(1) + v(2)] or { 0, 0 }
  scrolled(s, v(1), v(2), old[1] + v(3), old[2] + v(4))
end)
on(96, function(s) -- the team is well again, and it gets light
  s:tell("heal")
  s:tell("fade", false, nil, 30)
  pause(30)
end)

-- A picture for each script ---------------------------------------------------
-- It flies a curve: 0x40000000 from the corner of the map, else from where it is; the ticks are in the lower half
on(102, function(s, v)
  local p, flags = s.fx, v(1)
  if not p then return end
  local x0, y0, x1, y1 = v(2), v(3), v(4), v(5)
  if band(flags, 0x40000000) == 0 then
    x0, y0, x1, y1 = x0 + p.x, y0 + p.y, x1 + p.x, y1 + p.y
  end
  at(s, p.top and 1 or 0, "effectMove", p, band(flags, 0xFFFF), x0, y0, x1, y1)
  p.x, p.y = x1, y1
  pause(band(flags, 0xFFFF))
end)
on(106, function(s, v) -- a side script has it from now on
  local kid = s.slots[v(1)]
  if kid and s.fx then
    lescript.drop(kid)
    kid.fx, s.fx = s.fx, nil
  end
end)
on(157, function(s, v)
  local p = s.env.points[v(1)]
  local to = p and { p[1] + v(2), p[2] + v(3), v(4) }
  if to then T.run(63, s, function(i) return to[i] end) end
end)

-- Sound -----------------------------------------------------------------------
on(39, function(s) s.env.vars.before = s.env.vars.tune or -1 end)
on(40, function(s)
  local n = s.env.vars.before
  if n then T.run(41, s, function() return n end) end
end)
on(43, function(s) s:tell("sound", nil) end) -- the last one stops
on(149, function(s)
  s.env.vars.tune = nil
  s:tell("music", nil)
end)
on(222, function(s, v) T.run(43, s, v) end)

-- Battles ---------------------------------------------------------------------
local ENDS = { win = 101, lose = 102, run = 104 } -- these flags say so (0x021FB9F0)
local CALM = { 156, 994, 2614, 4997 } -- while one of them is set, no wild ones come (0x0205426C)
on(135, function(s, v, a)
  local calm = false
  for _, n in ipairs(CALM) do
    calm = calm or has(s, n)
  end
  T.run(99, s, v, calm and { a[1], 0 } or a)
end)
-- 134 begins to tell who fights, 130 the enemies from left to right, 131 a few rules; 132 and 133 are music and
-- background. 129 fights, without 134 against the wild ones of the place.
on(134, function(s) s.fight = { members = {}, places = {}, mayLose = true, mayRun = true } end)
on(130, function(s, v)
  if not s.fight then return end
  s.fight.members, s.fight.places = {}, {}
  for i = 1, 3 do
    if v(i) >= 0 then
      table.insert(s.fight.members, s.env.enemy(v(i)))
      table.insert(s.fight.places, i)
    end
  end
end)
on(131, function(s, v)
  if not s.fight then return end
  if band(v(1), 1) ~= 0 then s.fight.mayRun = nil end
  if band(v(1), 32) ~= 0 then s.fight.noMelody = true end
end)
on(129, function(s)
  lescript.drop(s)
  local f = s.fight or { wild = true, mayLose = true, members = {}, places = {} }
  s.fight, f.type = nil, "battle"
  local how = ask(f)
  for name, flag in pairs(ENDS) do
    s.env.flags[flag] = how == name or nil
  end
end)

-- Questions -------------------------------------------------------------------
on(153, function(s, v) put(s, v(2), s:tell("own", "kind", v(1)) or 0) end)
on(162, function(s, v) put(s, v(2), s:tell("own", "query", v(1)) or 0) end)
on(161, function(s, v) -- where to fly: the parts of the digital world that one has been to
  local list, rows = s:tell("own", "areas") or {}, {}
  for i, p in ipairs(list) do
    rows[i] = p.name
  end
  rows[#rows + 1] = require("src.lang").text("gate.back")
  local n = ask({ type = "choice", options = rows })
  put(s, v(1), n and list[n + 1] and list[n + 1].id or -1)
end)
on(200, function(_, v) ask({ type = "mode", mode = 0, shop = v(1) }) end)
-- One of several names, or nil; the last row goes back
local function pick(rows, question)
  local options = {}
  for i, row in ipairs(rows) do
    options[i] = row
  end
  options[#rows + 1] = require("src.lang").text("gate.back")
  local n = ask({ type = "choice", options = options, question = question })
  return n and n < #rows and n + 1 or nil
end
on(185, function(s) -- another name for a Digimon (0x020A2824)
  local i = pick(s:tell("own", "names"))
  if i and s:tell("own", "rename", i) then ask({ type = "mode", mode = 0, name = "digimon" }) end
end)
on(212, function(s, v) -- a ticket that calls a Digimon to the service counter, -1 without one (0x020B2308)
  local list, rows, words = s:tell("own", "tickets")
  if not list[1] then ask({ type = "say", text = words.none }) end
  local i = list[1] and pick(rows, words.which)
  put(s, v(1), i and list[i] or -1)
end)
on(220, function(s) -- where one saves (0x020B35B4)
  local question, yes, no, saved, failed = s:tell("own", "saving")
  if ask({ type = "choice", options = { yes, no }, question = question }) == 0 then
    ask({ type = "say", text = s:tell("save") and saved or failed })
  end
end)
on(225, function() ask({ type = "mode", mode = 0, staff = true }) end)
on(150, function(s) -- the title is over when a script runs here, and a game goes on without one: it is a new one
  if s.parent then s.parent.locals[1] = 0 end
end)

-- The team --------------------------------------------------------------------
on(181, function(s) s:tell("heal") end)
on(186, function(s, v) s:tell("own", "leave", v(1)) end)
on(187, function(s, v) s:tell("own", "back", v(1)) end)
on(203, function(s) s:tell("own", "settle") end)
on(201, function(s, v) s:tell("farm", v(1)) end)
-- The day on the farm is over; 1: the player wants to read the report, which has a lottery at its end (0x0209007C)
on(167, function(s, v)
  s:tell("farmDay", v(1) ~= 0)
  if v(1) == 0 then return end
  for _, text in ipairs(s:tell("own", "lottery") or {}) do
    ask({ type = "say", text = text })
  end
end)

-- Key items that stand for a melody: what they are about, a part each, and that it is over (0x020DF830)
on(211, function(s, v)
  local who = v(1)
  if who < 0 then return end
  s:tell("own", "melody", who, v(2))
  if v(3) >= 0 then s.inserts[v(3)] = s:tell("own", "nameOf", who) or "" end
  if v(4) >= 0 then s.inserts[v(4)] = tostring(v(2)) end
end)
local function part(o, ...)
  local fields = { ... }
  on(o, function(s, v)
    local r = s:tell("own", "challenge", v(1))
    for i, k in ipairs(fields) do
      if r then put(s, v(i + 1), r[k]) end
    end
  end)
end
part(213, 1)
part(214, 4, 5)
part(215, 6, 7)
part(216, 8)
part(217, 2)
part(218, 3)
on(219, function(s, v) s:tell("own", "challenged", v(1)) end)

return M
