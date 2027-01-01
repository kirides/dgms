-- The script commands of Digimon World Dawn and Dusk, for the machine in mapscript.lua (requests and host calls are
-- described there). Read from the handlers behind the arm9 table at 0x0211DAE4 (Dawn); a command that is not listed is
-- skipped by its argument count.
--
-- The scripts are those of Digimon World DS grown up, but a place no longer asks "if the event is k": every rectangle
-- (0x1B) and every person (0x150) comes with a script of its own. The main loop is command 0x21, which runs the one
-- that was touched. Most commands about people and pictures come in pairs, the first for the upper screen and the
-- second for the lower one, where the player walks. What belongs to the upper screen is told to the host as top(name,
-- ...).
local bit = require("bit")
local mapscript = require("src.rom.mapscript")
local band, rshift = bit.band, bit.rshift
local ask, serve, halt, signed, COMPARE =
  mapscript.ask, mapscript.serve, mapscript.halt, mapscript.signed, mapscript.COMPARE

local M = {}
local NONE = 0xFFFF
-- Global variables; an argument 0x8009 + n reads number n
local EVENT, ARRIVAL, MODE, CHOICE, LOST, MENU, SUB, AREA, COUNTER =
  0x02, 0x04, 0x09, 0x0A, 0x12, 0x16, 0x17, 0x1B, 0x1E
local SCREENS = {} -- by the number a script puts into SUB: what the player does there
local OPS = {}

-- counts: arguments of every command, -1 for unknown ones. Returns the function that tells the words after the one at
-- p.
function M.sizes(counts)
  return function(r, p)
    local o = r:u16(p)
    if o == 0xA6 or o == 0xA7 then return 2 + r:u16(p + 4) end -- jump, number of flags, flags
    -- number of cases, value, else, then {value, script}
    if o == 0x14D or o == 0x14E then return 4 + 3 * r:u16(p + 2) end
    if o == 0x144 then return r:u16(p + 2) == 3 and 3 or 2 end
    local n = counts[o]
    return n and n >= 0 and n or nil
  end
end

-- Where the script for a rectangle or a person begins, nil when there is none
local function handler(s, event)
  if event >= mapscript.TALK then return s.talks and s.talks[event - mapscript.TALK] end
  return s.rects and s.rects[event]
end

function M.new(env, sizes)
  env.set = { ops = OPS, size = sizes }
  local s = mapscript.new(env)
  s.answers = handler
  return s
end

local function long(a, i) return a[i] + a[i + 1] * 65536 end
local function on(o, f) OPS[o] = f end
-- A pair: the command for the upper screen, and the next one for the lower. f(s, a, v, tell, top)
local function both(o, f)
  on(o, function(s, a, v)
    return f(s, a, v, function(...) return s:tell("top", ...) end, true)
  end)
  on(o + 1, function(s, a, v)
    return f(s, a, v, function(...) return s:tell(...) end, false)
  end)
end

local function pace(a, i) return a[i] ~= NONE and math.max(1, signed(a[i])) or nil end

-- The pictures of a script and its side scripts go when it ends or is stopped (0x0203E7D4)
local function leave(s)
  for _, k in ipairs({ "high", "low" }) do
    if s[k] then s[k].tell("effectGone", s[k]) end
    s[k] = nil
  end
end

local function finish(s)
  leave(s)
  for _, kid in ipairs(s.kids) do
    finish(kid)
    kid.dead, kid.wants = true, false
  end
end

-- Flow ------------------------------------------------------------------------
on(0x00, function(s) -- back by as many words as follow, one frame later
  s.pc = s.at + 2 - 2 * s.env.code:u16(s.at + 2)
  serve(s)
  if s.side or #s.stack > 0 or not s.idle then ask({ type = "wait", ticks = 1 }) end
  s.idle = nil
end)
on(0x01, function(s, a)
  s:jump(s.at + 2 + 2 * a[1])
  ask({ type = "wait", ticks = 1 })
end)
on(0x07, function(s, a) s:jump(s.at + 2 + 2 * a[1]) end)
on(0x04, function(s, a) s:jump(long(a, 1)) end)
local function call(s, p)
  s.stack[#s.stack + 1] = s.pc
  s:jump(p)
end
on(0x02, function(s, a) call(s, long(a, 1)) end)
on(0x03, function(s)
  local p = table.remove(s.stack)
  if p then
    s:jump(p)
  else
    finish(s)
    halt(s)
  end
end)
on(0x18, function(s)
  finish(s)
  halt(s)
end)
on(0x05, function(s, _, v) ask({ type = "wait", ticks = v(1) }) end)
local function choose(s, a, v)
  local x, p = v(2), long(a, 3)
  for i = 0, a[1] - 1 do
    if v(5 + 3 * i) == x then
      p = long(a, 6 + 3 * i)
      break
    end
  end
  return p
end
on(0x14D, function(s, a, v) call(s, choose(s, a, v)) end)
on(0x14E, function(s, a, v) s:jump(choose(s, a, v)) end)
-- Side scripts: start one in a slot, wait for it, stop it
on(0x8A, function(s, a, v) s:child(long(a, 1), v(3)) end)
on(0x8B, function(s, _, v)
  local kid = s.slots[v(1)]
  while kid and not kid.dead do
    if kid.wants or not s.parallel then
      if not kid.q then
        kid:advance()
      else
        kid:advance(ask(kid.q))
      end
    else
      ask({ type = "wait", ticks = 1 })
    end
  end
end)
on(0xD1, function(s, _, v)
  local kid = s.slots[v(1)]
  if kid then
    finish(kid)
    kid.dead, kid.wants = true, false
  end
end)
on(0x168, function(s, _, v)
  local kid = s.slots[v(1)]
  if kid then kid.locals[v(2)] = v(3) end
end)
on(0x16A, function(s, _, v)
  local kid = s.slots[v(1)]
  if kid then kid.locals[v(2)] = (kid.locals[v(2)] or 0) + v(3) end
end)

on(0x16E, function(s, _, v)
  while s.locals[v(1)] ~= v(2) do
    ask({ type = "wait", ticks = 1 })
  end
end) -- until another script says so

-- The main loop: wait for the player, then run the script of the rectangle or person
on(0x21, function(s)
  if s.env.vars[EVENT] == nil then s:setVar(EVENT, -1) end
  serve(s)
  local event = ask({ type = "idle" })
  s.idle = true
  local p = event and handler(s, event)
  s:setVar(EVENT, p and event or -1)
  if p then call(s, p) end
end)
on(0x30, function(s, a, v)
  local map, k = s.env.mapOf(long(a, 1)), v(3)
  s:setVar(ARRIVAL, k)
  while true do
    ask(map and { type = "map", map = map, trigger = k } or { type = "stop" })
  end
end)

-- Tests: the first argument is how far to jump when they fail -----------------
on(0x06, function(s, a) s:test(s:flag(a[2]), a) end)
on(0xA6, function(s, a)
  local ok = true
  for i = 3, #a do
    ok = ok and s:flag(a[i])
  end
  s:test(ok, a)
end)
on(0xA7, function(s, a)
  local ok = false
  for i = 3, #a do
    ok = ok or s:flag(a[i])
  end
  s:test(ok, a)
end)
on(0xEE, function(s, a)
  if s:flag(a[3]) then s:jump(long(a, 1)) end
end)
on(0xE6, function(s, _, v) -- wait for a flag
  for _ = 1, 600 do
    if (s.env.flags[v(1)] and 1 or 0) == v(2) then return end
    ask({ type = "wait", ticks = 1 })
  end
end)
on(0x16, function(s, a) s:test(COMPARE[rshift(a[2], 8)](s.locals[band(a[2], 0xFF)] or 0, signed(a[3])), a) end)
on(0xB1, function(s, a, v)
  if s.locals[v(2)] == v(3) then s:jump(s.at + 2 + 2 * a[1]) end
end)
on(0x2A, function(s, a, v) s:test(COMPARE[rshift(a[2], 12)](s.env.vars[band(a[2], 0xFFF)] or 0, v(3)), a) end)
on(0xD5, function(s, a) s:test((s.env.vars[LOST] or 0) == 0, a) end)
on(0xD6, function(s, a) s:test(s.env.vars[LOST] == 1, a) end)
on(0xB5, function(s, a, v) s:test(s:tell("room", v(2)) ~= false, a) end) -- room for a thing
on(0xB6, function(s, a, v) s:test(((s:tell("carries", v(2)) or 0) > 0) == (v(3) ~= 0), a) end)
on(0x164, function(s, a) s:test((s:tell("count", "money") or 0) >= long(a, 2), a) end)
on(0x139, function(s, a, v) s:test(not s.env.flags[v(2)], a) end)
-- What to say about the quest that is on: 0x174 for the first time, 0x175 as long as it is not solved, 0x176 when it
-- is; else skip (0x02046B2C)
local function stage(from, till, sets)
  return function(s, a)
    local q, f = s.env.union and s.env.union[s.env.vars.quest or -1], s.env.flags
    local fl = q and q.flags or {}
    local yes = fl[from] and f[fl[from]] and not (fl[till] and f[fl[till]]) and (s.env.vars[0x14] or 0) == 0
    if yes and sets and fl[sets] then f[fl[sets]] = true end
    s:test(yes, a)
  end
end
on(0x174, stage("started", "met", "met"))
on(0x175, stage("met", "got"))
on(0x176, stage("got", "done", "ready"))
on(0x171, function(s, _, v) s:tell("quest", v(1)) end)
on(0x179, function(s) s:tell("quest", nil) end)
on(0x178, function(s, a, v) s:test((s.env.vars.quest or -1) == v(2), a) end) -- the quest that is on

-- Flags and variables ---------------------------------------------------------
on(0x09, function(s, _, v)
  s.env.flags[v(1)] = true
  if v(1) == s.env.quiet then s:tell("zone", 0, nil) end -- nobody attacks here
end)
on(0x0A, function(s, _, v) s.env.flags[v(1)] = nil end)
-- After the end of the story the original saves (0x14A) and starts the console again; ours goes on at home. The flags
-- that a start clears must go, or home would do it at every visit (0xC3C).
on(0x142, function(s)
  if s.env.restart then s.env.restart() end
end)
on(0x15, function(s, _, v) s.locals[v(1)] = v(2) end)
on(0x10, function(s, _, v) s.locals[v(1)] = s.locals[v(1)] + 1 end)
on(0x11, function(s, _, v) s.locals[v(1)] = s.locals[v(1)] - 1 end)
on(0x12, function(s, _, v) s.locals[v(1)] = s.locals[v(1)] + v(2) end)
on(0x13, function(s, _, v) s.locals[v(1)] = -s.locals[v(1)] end)
on(0x14, function(s, _, v) s.locals[v(1)] = s.locals[v(1)] - v(2) end)
on(0x26, function(s, a, v)
  local i = a[1] - 0x8009
  s:setVar(i, v(2))
  -- the main script opens the screen (from 0x9AE in the code of the places)
  local screen = i == SUB and s.env.vars[MODE] == 0x13 and SCREENS[v(2)]
  if screen then
    screen(s)
    s:setVar(MODE, 1)
  end
end)
on(0x08, function(s, _, v) s.locals[0] = math.floor(math.random() * v(1)) end)

-- The place -------------------------------------------------------------------
on(0x14B, function(s, _, v)
  s.above = true
  s:tell("stage", v(1))
end)
-- the usual picture is back on the upper screen: that scene is over
on(0x17A, function(s) s:tell("top", "fade", true) end)
on(0x14C, function(s, _, v)
  s:tell("picture", v(1))
  if not s.env.flags[s.env.quiet] then s:tell("zone", 0, s.env.group) end
end)
function M.rectangle(a)
  local f = a[6]
  return {
    x1 = a[2],
    y1 = a[3],
    x2 = a[4],
    y2 = a[5],
    always = f == 0,
    button = band(f, 0x10) ~= 0,
    dirs = { up = band(f, 1) ~= 0, left = band(f, 2) ~= 0, down = band(f, 4) ~= 0, right = band(f, 8) ~= 0 },
    bits = f,
  }
end
on(0x1B, function(s, a, v)
  local p = long(a, 7)
  s.rects = s.rects or {}
  s.rects[v(1)] = p ~= 0 and p or nil
  s:tell(p ~= 0 and "trigger" or "spot", v(1), M.rectangle(a)) -- one without a script is only a place to arrive in
end)
local function place(s, a, v, tell, slot, talk)
  local sprite = v(1)
  if sprite == 0 or sprite == 1 then -- the two heroes, by the player's choice (0x020307B4)
    local hero = s.env.hero
    if sprite == 1 then
      sprite = hero.actors
    else
      sprite = hero
    end
    sprite = s.env.flags[hero.girlFlag] and sprite.girl or sprite.boy
  end
  local one = sprite >= 10000 and s.env.member(sprite - 10000) -- one of the player's own Digimon
  if one then sprite = s.env.walker(one.id) end
  if slot == 0 and tell("hero") then -- the player already walks here: only the spot changes
    tell("move", 0, v(2), v(3), nil)
  elseif sprite >= 0 and sprite < 10000 then
    if talk then
      s.talks = s.talks or {}
      s.talks[slot] = talk ~= 0 and talk or nil
    end
    tell(
      "place",
      slot,
      { sprite = sprite, x = v(2), y = v(3), slot = slot, dir = 7, palette = v(4), bits = long(a, 5) }
    )
  end
end
both(0x1E, function(s, a, v, tell) place(s, a, v, tell, v(7)) end)
both(0x14F, function(s, a, v, tell, top) place(s, a, v, tell, v(7), not top and long(a, 8) or nil) end)
both(0x7B, function(_, _, v, tell) tell("remove", v(1)) end)
both(0x63, function(_, _, v, tell) tell("face", v(1), v(2)) end)
both(0x6F, function(_, _, v, tell) tell("show", v(1), true) end)
both(0x71, function(_, _, v, tell) tell("show", v(1), false) end)
both(0x5F, function(_, _, v, tell) tell("turning", v(1), true) end)
both(0x61, function(_, _, v, tell) tell("turning", v(1), false) end)
both(0x81, function(_, _, v, tell) tell("depth", v(1), (64 - v(2)) / 4) end)
both(0x3B, function(_, a, v, tell) tell("move", v(1), v(3), v(4), pace(a, 5), v(2) == 1) end)
both(0x77, function(_, a, v, tell) tell("shift", v(1), v(3), v(4), pace(a, 5), v(2) == 1) end)
both(0x79, function(_, a, v, tell) tell("follow", v(1), v(3), pace(a, 4)) end)
on(0x94, function(s, a, v) s:tell("enter", v(1), v(3), pace(a, 4), v(2) == 1) end)
both(0x3D, function(_, _, v, _, top) ask({ type = "arrive", slot = v(1), top = top }) end)
on(0xB7, function(s, a, v) -- walk to a spot beside someone
  local x, y = s:tell("top", "at", v(3))
  if x then s:tell("top", "move", v(1), x + v(4), y + v(5), pace(a, 6), v(2) == 1) end
end)
on(0xB8, function(s, a, v)
  local x, y = s:tell("at", v(3))
  if x then s:tell("move", v(1), x + v(4), y + v(5), pace(a, 6), v(2) == 1) end
end)
both(0xE0, function(s, _, v, tell)
  local x, y = tell("at", v(1))
  if x then
    s.locals[v(2)], s.locals[v(3)] = math.floor(x), math.floor(y)
  end
end)
-- given is the corner of the view
both(0xC1, function(_, a, v, tell) tell("camera", v(1) + 128, v(2) + 96, pace(a, 3)) end)
both(0xC3, function(_, a, v, tell) tell("camera", v(1), v(2), pace(a, 3), true) end)
both(0xC5, function(_, _, _, _, top) ask({ type = "arrive", slot = "camera", top = top }) end)
both(0x3F, function(_, a, v, tell) tell("glide", v(1), pace(a, 2)) end)
both(0x41, function(_, _, v, tell) tell("unfollow", v(1)) end)
-- The first argument: 0 "!" and so on; 0x100 more = do not wait. Sprite 0xE2 for 70 ticks and sound 21 (0x020422AC).
local function emote(s, _, v, tell)
  local n = v(1)
  tell("emote", v(2), band(n, 0xFF))
  s:tell("sound", 21)
  if band(n, 0x100) == 0 then ask({ type = "wait", ticks = 70 }) end
end
on(0x85, function(s, a, v)
  emote(s, a, v, function(...) return s:tell("top", ...) end)
end)
on(0xC0, function(s, a, v)
  emote(s, a, v, function(...) return s:tell(...) end)
end)
-- Routes: what stands between 0x43 and 0x47 is done one after the other by that person, once or for ever
both(0x43, function(s, _, v, _, top) s.route = { slot = v(1), forever = v(2) < 0, steps = {}, top = top } end)
local function step(o, f)
  both(o, function(s, a, v, tell)
    if s.route then table.insert(s.route.steps, f(s, a, v, tell)) end
  end)
end
step(0x49, function(_, a, v) return { type = "walk", x = v(2), y = v(3), speed = pace(a, 4), straight = v(1) == 1 } end)
step(0x4B, function(s, a, v, tell)
  local x, y = tell("at", s.route.slot)
  return { type = "walk", x = (x or 0) + v(2), y = (y or 0) + v(3), speed = pace(a, 4), straight = v(1) == 1 }
end)
step(0x4F, function(_, _, v) return { type = "wait", ticks = v(1) } end)
step(0x51, function(_, _, v) return { type = "face", dir = v(1) } end)
both(0x47, function(s, _, _, tell)
  local q = s.route
  s.route = nil
  if q then tell("route", q.slot, q.forever, q.steps) end
end)
both(0x45, function(_, _, v, _, top) ask({ type = "arrive", slot = v(1), route = true, top = top }) end)
on(0x25, function(s) s:tell("followers") end)

-- Words -----------------------------------------------------------------------
-- 0x9A / 0x99 open a box over someone, 0x9E / 0xDE show a text by a speaker in it, 0x9C / 0x9B close it.
local function speaker(s, _, v) s.speaker = v(1) end
on(0x9A, speaker)
on(0x99, speaker)
on(0xED, speaker)
on(0xE2, function(s, _, v) s.speaker = v(2) end)
-- face: number of the menu sprite with the portrait; mon: the species whose face it is
local function say(s, id, name, face, mon)
  ask({ type = "say", text = s.env.text(id, s.inserts, true), name = name, slot = s.speaker, face = face, mon = mon })
end
on(0x9E, function(s, a, v)
  local who = a[2] ~= NONE and v(2)
  say(s, v(1), who and s.env.names(who) or nil, who and s.env.face and s.env.face(who) or nil)
end)
on(0xDE, function(s, a, v)
  local m = a[2] ~= NONE and s.env.member(v(2) - 10000)
  say(s, v(1), m and m.name or nil, nil, m and m.id or nil)
end)
on(0xEC, function(s, a, v)
  local m = a[2] ~= NONE and s.env.member(v(2))
  say(s, v(1), m and m.name or nil, nil, m and m.id or nil)
end)
on(0x156, function(s, _, v) say(s, v(1)) end)
on(
  0xB2,
  function(s, _, v)
    s:setVar(
      CHOICE,
      ask({ type = "choice", options = { s.env.text(v(1), s.inserts), s.env.text(v(2), s.inserts) } }) or 0
    )
  end
)
-- The gate to the areas: a map with those whose flag is set. Answers the area, -1 for staying (0x0204954C, 0x020CA5B0).
SCREENS[0x10] = function(s)
  local rows, at, areas, shown = {}, {}, s.env.areas, {}
  local q = s.env.union and s.env.union[s.env.vars.quest or -1]
  -- its place has a sign (0x0204954C), open or not
  local goal = q and q.area and s.env.flags[q.flags and q.flags.met or -1] and q.area
  local there = goal and goal >= 0 and areas[goal + 1]
  if there and there.x then shown.goal = { x = there.x, y = there.y } end
  for k, l in ipairs(areas) do
    if s.env.flags[l.flag] then
      at[#at + 1] = k
      shown[#at] = {
        k = k - 1,
        name = l.name,
        new = not s.env.flags[l.seen],
        x = l.x,
        y = l.y,
        species = l.species,
        picture = l.picture,
      }
      rows[#rows + 1] = l.name .. (s.env.flags[l.seen] and "" or areas.new)
    end
  end
  rows[#rows + 1] = areas.back
  local k = at[(ask({ type = "choice", options = rows, areas = shown }) or #rows - 1) + 1]
  if k then s.env.flags[areas[k].seen] = true end
  s:setVar(AREA, k and k - 1 or -1)
end

-- The DigiLab. 0x159 opens it by itself.
SCREENS[0x11] = function() ask({ type = "mode", mode = 0x13, sub = 0x11, lab = true }) end
on(0x159, SCREENS[0x11])
SCREENS[0x0F] = function() ask({ type = "mode", mode = 0x13, sub = 15 }) end -- the credits
-- The counter of the unions
SCREENS[0x12] = function(s) ask({ type = "mode", mode = 0x13, sub = 0x12, union = s.env.vars[COUNTER] or 0 }) end
on(0x170, function(s, _, v)
  local l = s.env.areas[v(1) + 1]
  local q = s.env.union and s.env.union[s.env.vars.quest or -1]
  if q and l and q.area == v(1) then l = q end -- the quest begins somewhere else in this area
  while l do
    ask({ type = "map", map = l.map, trigger = l.trigger })
  end
end)

-- The island on the upper screen: shown, or put away, which stops its clock (both seen in melonDS)
on(0xC7, function(s) s:tell("farmView", true) end)
on(0xC8, function(s) s:tell("farmView", false) end)
-- The farm islands: the PC that leads there, a new one, its name
on(0xD3, function() ask({ type = "mode", mode = 0x13, sub = 3, farm = true }) end)
on(0x126, function(s) s:tell("farm", 0) end)
on(0x121, function() ask({ type = "mode", mode = 0x13, sub = 0xE, name = "farm" }) end)
-- The lift of the towns: those of its places whose flag is set. Answers their number, 9999 for staying (0x020DFA00,
-- 0x020E0174).
on(0x172, function(s)
  local rows, lift = {}, s.env.lift
  for _, l in ipairs(lift) do
    if s.env.flags[l.flag] then rows[#rows + 1] = l.name end
  end
  rows[#rows + 1] = lift.back
  local n = ask({ type = "choice", options = rows }) or #rows - 1
  s:setVar(MENU, n < #rows - 1 and n or 9999)
end)
on(0x104, function(s, _, v) say(s, v(1)) end)

-- Presentation, things and battles --------------------------------------------
local function dark(name, out)
  return function(s)
    if name == "top" then
      s:tell("top", "fade", out)
    else
      s:tell("fade", out)
    end
  end
end
on(0x8D, dark("top", false))
on(0x145, dark("top", false))
on(0x8F, dark("top", true))
on(0x147, dark("top", true))
on(0x8E, dark("low", false))
on(0x90, dark("low", true))
on(0x146, dark("low", false))
on(0x148, dark("low", true))
-- Both screens turn into one colour; people are often taken away behind it, then the usual fade shows the place again.
on(0x125, function(s, _, v)
  local c = v(1)
  c = { band(c, 31) / 31, band(rshift(c, 5), 31) / 31, band(rshift(c, 10), 31) / 31 }
  s:tell("fade", true, c)
  s:tell("top", "fade", true, c)
end)

-- Pictures: every script can have one on each screen (0x020441C4). Numbers of the menu sprites; 11000 and more: a spot
-- on the map, else on the screen of the DS. They play animation 0 for ever until 0xAE says something else, and stay
-- until 0xAC.
local PLACE = 11000
local function picture(o, name)
  on(o, function(s, _, v)
    local x, y = v(2), v(3)
    local map = x >= 10000 and x <= 12000
    if s[name] then s[name].tell("effectGone", s[name]) end
    s[name] = { top = name == "high" }
    local function tell(...)
      if name == "high" then
        s:tell("top", ...)
      else
        s:tell(...)
      end
    end
    s[name].tell = tell
    local n = s.env.picture and s.env.picture(v(1)) or v(1)
    tell("effect", s[name], n, map and x - PLACE or x, map and y - PLACE or y, map, v(6) == 1)
  end)
end
picture(0xA8, "high")
picture(0xA9, "low")
-- The other commands take the one on the upper screen when there is one
local function shown(s) return s.high or s.low end
local function spot(n) return n >= 10000 and n <= 12000 and n - PLACE or n end
on(0xAA, function(s, _, v)
  local p, x, y = shown(s), spot(v(1)), spot(v(2))
  if p then p.tell("effectMove", p, 0, x, y, x, y) end
end)
on(0xAB, function(s, _, v)
  local p = shown(s)
  if p then p.tell("effectMove", p, 0, v(1), v(2), v(1), v(2), true, true) end
end)
on(0xAC, leave)
on(0x154, function(s)
  local p = shown(s)
  if p then ask({ type = "arrive", effect = p, top = p.top }) end
end) -- until it has played
-- A picture beside a person: where that one stands (said as a spot on the map), stay with him, be seen through
on(0x152, function(s, _, v)
  local x, y = s:tell("at", v(1))
  s.locals[v(2)], s.locals[v(3)] = math.floor(x or 0) + PLACE, math.floor(y or 0) + PLACE
end)
on(0x16F, function(s, _, v)
  local p, n = shown(s), v(1)
  if p then p.tell("effectWith", p, n >= 0 and n or nil) end
end)
on(0x161, function(s, _, v)
  for _, k in ipairs({ "high", "low" }) do
    if s[k] then s[k].tell("effectGhost", s[k], v(1) == 1) end
  end
end)
on(
  0xAD,
  -- past x, y to x, y in so many ticks; 0x100, 0x200 more: the one, the other counted from where it is
  function(s, _, v)
    local p, n = shown(s), v(5)
    if not p then return end
    p.tell("effectMove", p, band(n, 0xFF), v(1), v(2), v(3), v(4), band(n, 0x100) ~= 0, band(n, 0x200) ~= 0)
    ask({ type = "wait", ticks = band(n, 0xFF) })
  end
)
on(0xAE, function(s, _, v)
  local p, n = shown(s), v(2)
  if p then p.tell("effectAnim", p, v(1), n ~= NONE and n >= 0 and n or nil) end
end)
on(0xB0, function(s)
  s.high, s.low = nil, nil
end) -- lets go of them, they stay
-- People who can be seen through (0xFB, 0xFC on; 0xFD, 0xFE off), and how much is left of them and of such pictures:
-- from, change per tick
both(0xFB, function(_, _, v, tell) tell("ghost", v(1), true) end)
both(0xFD, function(_, _, v, tell) tell("ghost", v(1), false) end)
-- the same, with the way the console draws the sprite: 1 see-through
on(0x160, function(s, _, v) s:tell("ghost", v(1), v(2) == 1) end)
-- The colours of someone on the upper screen go up and down until 0xCD
on(0xCF, function(s, _, v)
  local c = v(2)
  s:tell("top", "glow", v(1), { band(c, 31), band(rshift(c, 5), 31), band(rshift(c, 10), 31) })
end)
on(0xCD, function(s, _, v) s:tell("top", "glow", v(1), nil) end)
on(0x15C, function(s, _, v)
  local from, by = v(2) / 100, v(3) / 100
  s:tell("blend", from, by)
  s:tell("top", "blend", from, by)
end)
on(0x15E, function(s)
  local n = s:tell("blending") or 0
  if n > 0 then ask({ type = "wait", ticks = n }) end
end)
on(0x91, function() ask({ type = "wait", ticks = 12 }) end)
on(0x92, function() ask({ type = "wait", ticks = 12 }) end)
-- A few scripts give the number of the tune that plays with a minus; the program has no such tune. Taken as silence.
on(0x0E, function(s, _, v)
  local n = v(1)
  s:tell("music", n >= 0 and n ~= 9999 and n or nil)
end)
on(0x0F, function(s, _, v)
  local n = v(1)
  s:tell("sound", n >= 0 and n or nil)
end)
on(0xB4, function(s, _, v)
  local id = v(1)
  s.inserts[0] = s.env.itemName(id)
  s:tell("item", id, s.inserts[0])
end)
on(0xF1, function(s, _, v)
  s.inserts[0] = s.env.itemName(v(1))
  s:tell("lose", v(1))
end)
on(0xDB, function(s) s:tell("heal") end)
on(0x19, function(s, a)
  if a[1] == 2 then s:tell("rookies") end
end) -- the attack on the city: all but one are rookies again (0x0202E7AC)
on(0xF3, function(s) s:tell("promote") end)
on(0xF4, function(s, a)
  local n = long(a, 1)
  s:tell("money", n >= 0x80000000 and n - 0x100000000 or n)
end)
on(0x13B, function(s, _, v) s:tell("scan", v(1), v(2)) end)
local COUNTS = { [0] = "farm", "points", "all", "scan" }
on(0x144, function(s, a, v) s.locals[v(2)] = s:tell("count", COUNTS[a[1]], a[3] and v(3)) or 0 end)
on(0xBB, function(s, _, v) ask({ type = "mode", mode = 0x13, sub = 2, shop = v(1) }) end)
-- A list of questions (0x10A opens the window, 0x10B closes it): numbers from 10000 on are texts with one choice per
-- line. The last one closes the list, so does going back. Smaller numbers are for texts without a choice (0x022A56DC in
-- overlay 15).
on(0x10C, function(s, _, v)
  local id, rows = v(1), {}
  if id < 10000 then return end
  for l in s.env.text(id - 10000, s.inserts):gmatch("[^\n]+") do
    rows[#rows + 1] = l
  end
  s:setVar(MENU, ask({ type = "choice", options = rows }) or #rows - 1)
end)

-- 0xDA the enemies by place, 0xD7 rules (1 no running, 0x20 a defeat goes on with the story), 0xD8 background, 0xD9
-- music, 0xBA begin
on(0xDA, function(s, a, v)
  local f = { members = {}, places = {} }
  for i = 1, 5 do
    if a[i] ~= NONE then
      f.members[#f.members + 1], f.places[#f.places + 1] = v(i), i
    end
  end
  s.fight = f
end)
on(0xD7, function(s, _, v)
  if s.fight then s.fight.mayLose = band(v(1), 0x20) ~= 0 end
end)
on(0xD8, function(s, _, v)
  if s.fight then s.fight.background = v(1) end
end)
-- Commands of the battle menu that this fight refuses, a bit for each in the order of the menu. Only the fight against
-- a Kokuwamon has it.
local MENU_BITS = { "skill", "move", "item", "guard", "run" }
on(0x158, function(s, _, v)
  if not s.fight then return end
  s.fight.locked = s.fight.locked or {}
  for i, id in ipairs(MENU_BITS) do
    if band(rshift(v(1), i - 1), 1) == 1 then s.fight.locked[id] = true end
  end
end)
on(0xD9, function(s, _, v)
  if s.fight then s.fight.music = v(1) end
end)
on(0xBA, function(s)
  local f = s.fight or { members = {}, places = {} }
  s.fight, f.type = nil, "battle"
  s:setVar(LOST, ask(f) == "win" and 0 or 1)
end)
return M
