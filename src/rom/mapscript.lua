-- Runs the map scripts of Digimon World DS (overlay 3). Opcode handlers: table at 0x021366CC, one per opcode.
-- Everything here was read from those handlers; opcodes that are not listed are skipped by their argument count.
--
-- A script first sets the place up (pictures, rectangles, objects), may play a scene, then says 0x27 and loops: "if
-- variable 2 is k then ...". Variable 2 (global 0x800B) is the event: the number of the rectangle entered, or 100 +
-- slot of the person spoken to. 0x00 jumps back to the start of the loop and waits one frame.
--
-- Numbers in arguments: 0x8001..0x8008 read local variable 0..7, 0x8009..0x8049 a global one, others are themselves.
--
-- run:resume(answer) continues the script and returns the next request, a table with .type:
--   idle    the player walks; answer with the event number (or nil: nothing happened)
--   say     .text (one box, "\n" inside), .name or nil, .slot = who speaks. Answer: anything
--   choice  .options = { text, ... }, answer with the 0-based index
--   wait    .ticks sixtieths of a second
--   arrive  .slot: (.top = of the upper screen) wait until that object has finished its walk ("camera": the view);
--           .route = true: its whole route
--   battle  .members, .places (1..5), .background, .music, .noReward, .noReserve, .noItems, .mayLose = the story goes
--           on after a defeat; answer "win" or "lose"
--   mode    .mode, .sub: another screen of the game (farm, ...); .shop = number of the shop to open, .farm = true for
--           the farms; .name = "digimon" or "password": let the player enter one
--   map     .map, .trigger: the script is over, go to that place
-- What needs no answer goes straight to `host`; every method is optional:
--   picture(n) trigger(k, rect) spot(k, rect: only to arrive in) zone(z, group) place(slot, object) remove(slot)
--   sprite(slot, n) face(slot, dir)
--   move(slot, x, y, speed or nil = at once, straight) shift(slot, dx, dy, speed, straight) follow(slot, to, speed)
--   show(slot, on) turning(slot, on: does it look where it goes) enter(slot, k, speed, straight: to the middle of
--     rectangle k)
--   route(slot, forever, steps) with steps { type = "walk", x, y, speed, straight }, { type = "wait", ticks }, { type =
--     "face", dir }
--   depth(slot, n: more is in front) backdrop(r, g, b)
--   camera(x, y, speed, relative) glide(slot, speed) center(slot) unfollow(slot) emote(slot, 0 "!", 1 "..." or 2 a drop) fade(out)
--     sound(n, nil = stop the last one) music(n or nil) item(id, name) heal() armed() join(species)
--   panel(n): a picture of a whole DS screen on the upper one; blacken("back" or "people", step, ticks): the colours of
--     the place or of the sprites go down to black, by `step` of 32 every so many ticks
--   stage(picture) top(name, ...): a scene on the upper screen, see dwscript.lua; hero() -> true when slot 0 is the
--     player
--   rookies(): all but the first partner turn back into rookies
--   lose(item) carries(item) -> how many, room(item) -> false when full
--   befriend(points) followers() farm(type) farmDay() points(n) money(n) scan(species, percent)
-- and those that answer: promote() -> new rank, goods(kind, level) -> name, at(slot) -> x, y,
--   count("farm", "tier", "points", "all", "goodsRoom", "stage" or "scan", stage or species) -> number
--
-- A script can start others that run beside it (0x93). The host sets run.parallel and calls run:tick(arrived) every
-- sixtieth of a second; arrived(request) tells whether an "arrive" is over, and answers run:parked() with resume(). A
-- side script that wants more than time (say, battle, ...) is parked until the script it belongs to waits for it or has
-- nothing to do, which then asks for it.
local bit = require("bit")
local band, rshift = bit.band, bit.rshift
local M = {}
local NONE = 0xFFFF
local EVENT, ARRIVAL, MODE, CHOICE, WON, MENU, SUB = 0x02, 0x04, 0x09, 0x0A, 0x16, 0x1A, 0x1B -- global variables
M.TALK = 100

local function signed(v) return v >= 0x8000 and v - 0x10000 or v end
local COMPARE = {
  [0] = function(a, b) return a == b end,
  function(a, b) return a < b end,
  function(a, b) return a > b end,
  function(a, b) return a <= b end,
  function(a, b) return a >= b end,
  function(a, b) return a ~= b end,
}

local OPS = {}

-- How many words of arguments the instruction at p has; nil for an unknown one.
function M.size(r, p, ops)
  local o = r:u16(p)
  if o == 0xB5 or o == 0xB6 then return 2 + r:u16(p + 4) end
  if o == 0x162 then return r:u16(p + 2) == 3 and 3 or 2 end
  return ops[o]
end

-- env: code (Bytes of the overlay), ops (argument counts), start (offset), mapOf(offset) -> map index,
-- flags { [n] = true }, vars { [0..] = number }, items { [id] = count }, party() -> set of species ids, rank,
-- names(id), itemName(id), text(file, id, inserts), menu(style, id), host,
-- gates (0x110: { flags, seen, count, last, names, new, back }; the choice has `areas` = { { k, name, new }, ... },
-- too)
function M.new(env)
  local vm = setmetatable(
    { env = env, pc = env.start, stack = {}, locals = {}, inserts = {}, steps = 0, kids = {}, slots = {} },
    { __index = M }
  )
  for i = 0, 7 do
    vm.locals[i] = 0
  end
  vm.co = coroutine.create(function()
    while true do
      vm:step()
    end
  end)
  return vm
end

-- Is there a side script that directs a scene on the upper screen?
function M:directs()
  for _, kid in ipairs(self.kids) do
    if kid.above and not kid.dead then return true end
  end
  return false
end

-- The script of a new place goes on in the same thread (0x38 and 0x39 only move its program counter): the eight local
-- variables stay. Places ask with them how the player came in; one side entrance starts a scene that way.
-- above: a scene plays on the upper screen; the side script that directs it goes on as well.
function M:follow(before, above)
  for i = 0, 7 do
    self.locals[i] = before.locals[i]
  end
  if not above then return end
  for _, kid in ipairs(before.kids) do
    if kid.above and not kid.dead then
      kid.env.host = self.env.host
      self.kids[#self.kids + 1] = kid
      for n, k in pairs(before.slots) do
        if k == kid then self.slots[n] = kid end
      end
    end
  end
end

function M:resume(answer)
  if coroutine.status(self.co) == "dead" then return { type = "stop" } end
  self.steps = 0
  local ok, req = coroutine.resume(self.co, answer)
  if not ok then error("map script at " .. tostring(self.at) .. ": " .. tostring(req), 0) end
  return req
end

local ask = coroutine.yield

-- Side scripts ----------------------------------------------------------------
function M:child(start, slot)
  local kid = M.new(setmetatable({ start = start }, { __index = self.env }))
  kid.side, kid.parallel, kid.file, kid.speaker = true, self.parallel, self.file, self.speaker
  kid.shown = self.shown -- it can play the picture on the upper screen (0xBD)
  self.kids[#self.kids + 1], self.slots[slot] = kid, kid
end

function M:advance(answer)
  local q = self:resume(answer)
  self.q, self.left = q, q.ticks
  self.dead = q.type == "stop"
  self.wants = not self.dead and q.type ~= "wait" and q.type ~= "arrive"
end

function M:tick(arrived)
  for i = #self.kids, 1, -1 do
    if self.kids[i].dead then table.remove(self.kids, i) end
  end
  for i = 1, #self.kids do
    local kid = self.kids[i]
    kid:tick(arrived)
    if not kid.q then
      kid:advance()
    elseif kid.dead or kid.wants then -- nothing to do here
    elseif kid.q.type == "arrive" then
      if arrived(kid.q) then kid:advance() end
    else
      kid.left = kid.left - 1
      if kid.left <= 0 then kid:advance() end
    end
  end
end

function M:parked()
  for _, kid in ipairs(self.kids) do
    if kid.wants then return true end
  end
  return false
end

-- Ask for what the parked side scripts want.
local function serve(s)
  for _, kid in ipairs(s.kids) do
    while kid.wants do
      kid:advance(ask(kid.q))
    end
  end
end

local function halt(s)
  while true do
    serve(s)
    ask({ type = "stop" })
  end
end

function M:value(v)
  if v >= 0x8001 and v <= 0x8008 then return self.locals[v - 0x8001] end
  if v >= 0x8009 and v <= 0x8049 then return self.env.vars[v - 0x8009] or 0 end
  return signed(v)
end

function M:tell(name, ...)
  local f = self.env.host[name]
  if f then return f(self.env.host, ...) end
end

function M:setVar(i, v) self.env.vars[i] = v end
-- Flag tests carry the wanted state in bit 15.
function M:flag(v) return (self.env.flags[band(v, 0x7FFF)] and 1 or 0) == rshift(v, 15) end
function M:jump(p) self.pc = p end
function M:test(yes, a)
  if not yes then self:jump(self.at + 2 + 2 * a[1]) end
end

function M:step()
  local r, ops = self.env.code, self.env.ops
  self.steps = self.steps + 1
  if self.steps > 20000 then
    self.steps = 0
    ask({ type = "wait", ticks = 1 })
  end -- never hang the game
  local p = self.pc
  local o = r:u16(p)
  local set = self.env.set -- the commands of another game, see dwscript.lua
  local n = (set and set.size or M.size)(r, p, ops)
  if not n then error("unknown opcode " .. o, 0) end
  local a = {}
  for i = 1, n do
    a[i] = r:u16(p + 2 * i)
  end
  self.at, self.pc = p, p + 2 + 2 * n
  local f = (set and set.ops or OPS)[o]
  if f then
    return f(self, a, function(i) return self:value(a[i]) end)
  end
end

local function long(a, i) return a[i] + a[i + 1] * 65536 end
local function on(o, f) OPS[o] = f end
M.OPS, M.ask, M.serve, M.halt, M.signed, M.COMPARE = OPS, ask, serve, halt, signed, COMPARE

-- Flow ------------------------------------------------------------------------
on(0x00, function(s)
  if s.side then return halt(s) end
  serve(s)
  s.pc = s.at + 2 - 2 * s.env.code:u16(s.at + 2)
  if not s.ready or #s.stack > 0 then return ask({ type = "wait", ticks = 1 }) end
  -- One more round after an event, because it may have changed a flag the loop looks at.
  if s.busy then
    s.busy = false
    s:setVar(EVENT, -1)
    return ask({ type = "wait", ticks = 1 })
  end
  local event = ask({ type = "idle" })
  s.busy = event ~= nil
  s:setVar(EVENT, event or -1)
end)
on(0x01, function(s, a)
  s:jump(s.at + 2 + 2 * a[1])
  ask({ type = "wait", ticks = 1 })
end)
on(0x02, function(s, a)
  s.stack[#s.stack + 1] = s.pc
  s:jump(long(a, 1))
end)
on(0x03, function(s)
  local p = table.remove(s.stack)
  if p then
    s:jump(p)
  else
    halt(s)
  end
end)
on(0x93, function(s, a, v) s:child(long(a, 1), v(3)) end)
on(0x94, function(s, _, v)
  local kid = s.slots[v(1)]
  while kid and not kid.dead do
    if kid.wants or not s.parallel then -- a host that does not tick runs it right here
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
on(0x18, halt) -- the end of a talk
on(0x04, function(s, a) s:jump(long(a, 1)) end)
on(0x05, function(s, _, v)
  if s.mode then s:leave() end
  ask({ type = "wait", ticks = v(1) })
end)
on(0x07, function(s, a) s:jump(s.at + 2 + 2 * a[1]) end)
on(0x27, function(s)
  s.ready = true
  if s.env.vars[EVENT] == nil then s:setVar(EVENT, -1) end
end)
local function toMap(s, a, v)
  local map = s.env.mapOf(long(a, 1))
  s:setVar(ARRIVAL, v(3))
  while true do
    ask(map and { type = "map", map = map, trigger = v(3) } or { type = "stop" })
  end
end
on(0x38, toMap)
on(0x39, toMap)

-- Tests: the first argument is how far to jump when they fail -----------------
on(0x06, function(s, a) s:test(s:flag(a[2]), a) end)
on(0xB5, function(s, a)
  local ok = true
  for i = 3, #a do
    ok = ok and s:flag(a[i])
  end
  s:test(ok, a)
end)
on(0xB6, function(s, a)
  local ok = false
  for i = 3, #a do
    ok = ok or s:flag(a[i])
  end
  s:test(ok, a)
end)
on(0x154, function(s, a, v) s:test(not s.env.flags[v(2)], a) end)
on(0x105, function(s, a)
  if s:flag(a[3]) then s:jump(long(a, 1)) end
end)
on(0x32, function(s, a, v) s:test(COMPARE[rshift(a[2], 12)](s.env.vars[band(a[2], 0xFFF)] or 0, v(3)), a) end)
on(0x16, function(s, a) s:test(COMPARE[rshift(a[2], 8)](s.locals[band(a[2], 0xFF)] or 0, signed(a[3])), a) end)
on(0xC0, function(s, a, v) s:test(s.locals[v(2)] == v(3), a) end)
on(0xC4, function(s, a, v) s:test((s.env.items[v(2)] or 0) > 0, a) end)
on(0x107, function(s, a, v) s:test((s.env.rank or 0) >= v(2), a) end) -- tamer rank
on(0x158, function(s, a, v) s:test(s.env.party()[v(2)] == true, a) end) -- species in the party
on(0xE4, function(s, a) s:test((s.env.vars[WON] or 0) == 0, a) end)
on(0xE5, function(s, a) s:test(s.env.vars[WON] == 1, a) end)

-- Flags and variables ---------------------------------------------------------
on(0x09, function(s, _, v) s.env.flags[v(1)] = true end)
on(0x0A, function(s, _, v) s.env.flags[v(1)] = nil end)
on(0xFB, function(s, _, v) s.env.flags[v(1)] = v(2) == 1 or nil end) -- waits for it; nothing else sets it here
on(0x15, function(s, _, v) s.locals[v(1)] = v(2) end)
on(0x10, function(s, _, v) s.locals[v(1)] = s.locals[v(1)] + 1 end)
on(0x11, function(s, _, v) s.locals[v(1)] = s.locals[v(1)] - 1 end)
on(0x12, function(s, _, v) s.locals[v(1)] = s.locals[v(1)] + v(2) end)
on(0x14, function(s, _, v) s.locals[v(1)] = s.locals[v(1)] - v(2) end)
on(0x2E, function(s, a, v)
  local i = a[1] - 0x8009
  s:setVar(i, v(2))
  if i == MODE then s.mode = true end -- the game switches screens
end)
on(0x30, function(s, a, v)
  local i = a[1] - 0x8009
  s:setVar(i, (s.env.vars[i] or 0) + v(2))
end)
on(0x31, function(s, a, v)
  local i = a[1] - 0x8009
  s:setVar(i, (s.env.vars[i] or 0) - v(2))
end)
on(0x2F, function(s, a, v)
  if s.mode then s:leave() end
  s:setVar(a[1] - 0x8009, v(2))
end) -- waits for it
function M:leave()
  self.mode = nil
  ask({ type = "mode", mode = self.env.vars[MODE], sub = self.env.vars[SUB] })
end

-- The place -------------------------------------------------------------------
on(0x1D, function(s, _, v) s:tell("picture", v(1)) end)
on(0x21, function(s, _, v)
  local f = v(6)
  s:tell("trigger", v(1), {
    x1 = v(2),
    y1 = v(3),
    x2 = v(4),
    y2 = v(5),
    always = f == 0,
    button = band(f, 0x10) ~= 0,
    dirs = { up = band(f, 1) ~= 0, left = band(f, 2) ~= 0, down = band(f, 4) ~= 0, right = band(f, 8) ~= 0 },
    bits = f,
  })
end)
on(0xA3, function(s, a, v) s:tell("zone", v(1), a[2] ~= NONE and v(2) or nil) end)
on(0x25, function(s, a, v)
  if v(1) < 10000 then
    s:tell(
      "place",
      v(7),
      { sprite = v(1), x = v(2), y = v(3), slot = v(7), dir = 7, palette = v(4), bits = long(a, 5) }
    )
  end
end)
-- The upper screen, in World DS used by the opening (script 0) ----------------
-- A picture of dat/bg fills it (0x020898C0); 0x11A only says how it comes in, 0x11C takes it away again.
on(0x11E, function(s, _, v) s:tell("panel", v(1)) end)
on(0x11C, function(s) s:tell("top", "fade", true) end)
-- One sprite over it: number, place of its origin on the screen (0x0208DA14), its animation from now on (0x0208D660)
on(0xB7, function(s, _, v)
  if s.shown then s:tell("top", "effectGone", s.shown) end
  s.shown = {}
  s:tell("top", "effect", s.shown, v(1), v(2), v(3), false)
end)
on(0xBD, function(s, _, v)
  if s.shown then s:tell("top", "effectAnim", s.shown, v(1)) end
end)
on(0xBB, function(s)
  if s.shown then s:tell("top", "effectGone", s.shown) end
  s.shown = nil
end)
-- The farm on the upper screen: open it (0x0208D2A8), or put it away, which stops its clock (0x0208D258)
on(0xD6, function(s) s:tell("farmView", true) end)
on(0xD7, function(s) s:tell("farmView", false) end)
-- Colours of the lower (0x153, 0x02087FD4) or upper screen (0x152, 0x0208808C) go to black: which ones (0xA00 = those
-- of the sprites, below those of the backgrounds, which come in two halves), how many, to what (only 0, black, is
-- used), ticks per step, steps of 32 at a time, where to keep the number of the fade: only then the script waits for
-- it.
local function shade(top)
  return function(s, a, v)
    local part, ticks, step = v(1) >= 0xA00 and "people" or "back", math.max(1, v(4)), math.max(1, v(5))
    if part == "people" or v(1) == 0 then
      if top then
        s:tell("top", "blacken", part, step, ticks)
      else
        s:tell("blacken", part, step, ticks)
      end
    end
    if a[6] ~= NONE then ask({ type = "wait", ticks = math.floor(32 * ticks / step) + 1 }) end
  end
end
on(0x153, shade(false))
on(0x152, shade(true))
on(0x24, function(s, _, v)
  if v(1) < 10000 then s:tell("sprite", v(7), v(1)) end
end)
on(0x85, function(s, _, v) s:tell("remove", v(1)) end)
on(0x6D, function(s, _, v) s:tell("face", v(1), v(2)) end)
on(0x79, function(s, _, v) s:tell("show", v(1), true) end)
on(0x7B, function(s, _, v) s:tell("show", v(1), false) end)
local function pace(a, i) return a[i] ~= NONE and math.max(1, signed(a[i])) or nil end
on(0x45, function(s, a, v) s:tell("move", v(1), v(3), v(4), pace(a, 5), v(2) == 1) end)
on(0x81, function(s, a, v) s:tell("shift", v(1), v(3), v(4), pace(a, 5), v(2) == 1) end)
on(0x83, function(s, a, v) s:tell("follow", v(1), v(3), pace(a, 4)) end)
on(0x47, function(s, _, v) ask({ type = "arrive", slot = v(1) }) end)
on(0x9D, function(s, a, v) s:tell("enter", v(1), v(3), pace(a, 4), v(2) == 1) end)
on(0x69, function(s, _, v) s:tell("turning", v(1), true) end)
on(0x6B, function(s, _, v) s:tell("turning", v(1), false) end)
on(0x8B, function(s, _, v) s:tell("depth", v(1), (64 - v(2)) / 4) end) -- 64 sorts with the others, less is in front
on(0x87, function(s, _, v) -- the colour behind the map, packed as the game does it
  local c = band(bit.bor(v(1), bit.lshift(v(2), 5), bit.lshift(v(3), 10)), 0x7FFF)
  s:tell("backdrop", band(c, 31) / 31, band(rshift(c, 5), 31) / 31, rshift(c, 10) / 31)
end)
on(0xCF, function(s, _, v)
  s:tell("emote", v(2), v(1))
  s:tell("sound", 0x15)
  ask({ type = "wait", ticks = 70 })
end)
-- A route: what stands between 0x4D and 0x51 is done one after the other by that person, once or for ever.
on(0x4D, function(s, _, v) s.route = { slot = v(1), forever = v(2) < 0, steps = {} } end)
local function onRoute(o, f)
  on(o, function(s, a, v)
    if s.route then table.insert(s.route.steps, f(s, a, v)) end
  end)
end
onRoute(
  0x53,
  function(_, a, v) return { type = "walk", x = v(2), y = v(3), speed = pace(a, 4), straight = v(1) == 1 } end
)
onRoute(0x55, function(s, a, v) -- from where the person is now
  local x, y = s:tell("at", s.route.slot)
  return { type = "walk", x = (x or 0) + v(2), y = (y or 0) + v(3), speed = pace(a, 4), straight = v(1) == 1 }
end)
onRoute(0x59, function(_, _, v) return { type = "wait", ticks = v(1) } end)
onRoute(0x5B, function(_, _, v) return { type = "face", dir = v(1) } end)
-- 0x57, "wait until there", needs nothing: a walk does so anyway.
on(0x51, function(s)
  local q = s.route
  s.route = nil
  if q then s:tell("route", q.slot, q.forever, q.steps) end
end)
on(0x4F, function(s, _, v) ask({ type = "arrive", slot = v(1), route = true }) end)
on(0xD1, function(s, a, v) s:tell("camera", v(1) + 128, v(2) + 96, pace(a, 3)) end) -- given is the corner of the view
on(0xD3, function(s, a, v) s:tell("camera", v(1), v(2), pace(a, 3), true) end)
on(0xD5, function() ask({ type = "arrive", slot = "camera" }) end)
-- The view follows someone, at once or gliding there; 0x4B: no longer, it stays where it just is (0x020C2440, 0x020C23C8).
-- 0x48 and 0x4A do the same on the upper screen.
on(0x49, function(s, a, v) s:tell("glide", v(1), pace(a, 2)) end)
on(0x4B, function(s, _, v) s:tell("unfollow", v(1)) end)
on(0xF2, function(s, _, v) -- where someone stands
  local x, y = s:tell("at", v(1))
  if x then
    s.locals[v(2)], s.locals[v(3)] = math.floor(x), math.floor(y)
  end
end)

-- Words -----------------------------------------------------------------------
on(0xA9, function(s, _, v)
  s.file, s.speaker = v(1), v(2)
end)
OPS[0xAA] = OPS[0xA9]
-- face: number of the menu sprite with the portrait; mon: the species whose face it is
local function say(s, id, name, face, mon)
  ask({
    type = "say",
    text = s.env.text(s.file or 0, id, s.inserts, true),
    name = name,
    slot = s.speaker,
    face = face,
    mon = mon,
  })
end
on(0xAD, function(s, a, v) say(s, v(1), a[2] ~= NONE and s.env.names(v(2)) or nil, a[3] ~= NONE and v(3) or nil) end)
-- The player speaks: another text and other faces for the girl, flag 0x68 (0x0208A090)
on(0x119, function(s, _, v)
  local girl = s.env.flags[0x68]
  say(s, girl and v(2) or v(1), s.env.names(1500), v(3) + (girl and 0x373 or 0x36F))
end)
on(
  0xC1,
  function(s, _, v)
    s:setVar(
      CHOICE,
      ask({ type = "choice", options = { s.env.text(v(1), v(2), s.inserts), s.env.text(v(1), v(3), s.inserts) } }) or 0
    )
  end
)
-- Talk about favours (src/quests.lua): a Digimon speaks from the file for its personality. The first argument is the
-- Digimon.
on(0x104, function(s, _, v) s.file = s.env.talkFile(v(3)) end)
on(0x102, function(s, _, v)
  local m = s.env.mon(v(1))
  say(s, v(2), m.name, nil, m.id)
end)
on(0x106, function(s, _, v)
  local file = s.env.talkFile(v(2))
  s:setVar(
    CHOICE,
    ask({ type = "choice", options = { s.env.text(file, v(3), s.inserts), s.env.text(file, v(4), s.inserts) } }) or 0
  )
end)
on(0x108, function(s, a, v) s:test(s.env.meets(v(3)), a) end)
on(0x109, function(s, _, v)
  local id = v(1)
  s.inserts[0] = s.env.itemName(id)
  local left = (s.env.items[id] or 0) - 1
  s.env.items[id] = left > 0 and left or nil
end)
-- The accepted favour, -1 for none. The last one is not asked for on the farm: 0x16A accepts it, 0x16B gives it up.
local function favour(s)
  local q = s.env.quests
  for i = 0, q and q.count - 1 or -1 do
    if s.env.flags[q.flags.accepted + i] then return i end
  end
  return -1
end
on(0x15F, function(s, _, v) s.locals[v(1)] = favour(s) end)
on(0x16A, function(s, _, v)
  s.env.flags[v(1)] = true
  local i = favour(s)
  if i >= 0 then s.env.flags[s.env.quests.flags.known + i] = true end
end)
on(0x16B, function(s)
  local q = s.env.quests
  if q and favour(s) == q.count - 1 then s.env.flags[q.flags.accepted + q.count - 1] = nil end
end)
on(0x125, function(s, _, v) s.style = v(3) end)
-- The third argument is 1 for a page of help: text to read, nothing to choose.
on(0x127, function(s, _, v)
  if v(3) == 1 then
    for _, line in ipairs(s.env.menu(s.style or 0, v(1))) do
      ask({ type = "say", text = line })
    end
    return s:setVar(MENU, 0)
  end
  s:setVar(MENU, ask({ type = "choice", options = s.env.menu(s.style or 0, v(1)) }) or 0)
end)

-- The travel gate: a list of the areas it leads to. Area k is there once flag gates.flags + k is set, flag gates.seen +
-- k remembers that one went there. Answers k + 1, or 9999 for going back (0x0208A8B0, 0x0208A948).
on(0x110, function(s)
  local g, ks, rows, areas = s.env.gates, {}, {}, {}
  for k = 0, g and g.count - 1 or -1 do
    local open = s.env.flags[g.flags + k]
    if g.last and k == g.count - 1 then -- the last one needs one flag more
      local any = false
      for _, f in ipairs(g.last) do
        any = any or s.env.flags[f]
      end
      open = open and any
    end
    if open then
      ks[#ks + 1] = k
      areas[#ks] = { k = k, name = g.names[k], new = not s.env.flags[g.seen + k] }
      rows[#rows + 1] = g.names[k] .. (areas[#ks].new and g.new or "")
    end
  end
  rows[#rows + 1] = g and g.back or "Back"
  local k = ks[(ask({ type = "choice", options = rows, areas = areas }) or #ks) + 1]
  if k then s.env.flags[g.seen + k] = true end
  s:setVar(MENU, k and k + 1 or 9999)
end)

-- Presentation, things and battles --------------------------------------------
on(0x99, function(s)
  s:tell("fade", true)
  ask({ type = "wait", ticks = 12 })
end)
on(0x97, function(s)
  s:tell("fade", false)
  ask({ type = "wait", ticks = 12 })
end)
on(0x0E, function(s, _, v)
  local n = v(1)
  s:tell("music", n ~= 9999 and n or nil)
end)
on(0x0F, function(s, _, v)
  local n = v(1)
  s:tell("sound", n >= 0 and n or nil)
end)
on(0xC3, function(s, _, v)
  local id = v(1)
  s.inserts[0] = s.env.itemName(id)
  s:tell("item", id, s.inserts[0])
end)
-- Shops: 0xCA opens number v(1), see content.shops. Then the script waits until the player leaves.
on(0x142, function() ask({ type = "mode", mode = 0x13, sub = 14, name = "digimon" }) end) -- the one that joined last
-- the one just given (0x02089188)
on(0x13C, function() ask({ type = "mode", mode = 0x13, sub = 14, name = "farm" }) end)
-- a right one sets a story flag
on(0x13D, function() ask({ type = "mode", mode = 0x13, sub = 14, name = "password" }) end)
on(0xE2, function() ask({ type = "mode", mode = 0x13, sub = 3, farm = true }) end) -- the Farm Gate
on(0xCA, function(s, _, v) ask({ type = "mode", mode = 0x13, sub = 2, shop = v(1) }) end)
on(0x10A, function(s, _, v) s:tell("points", v(1)) end)
on(0x10B, function(s) s.env.rank = s:tell("promote") or s.env.rank end)
on(0x156, function(s, _, v) s:tell("scan", v(1), v(2)) end)
-- farm goods: kind and level
on(0x160, function(s, _, v) s.inserts[0] = s:tell("goods", math.floor(v(1) / 3), v(1) % 3 + 1) end)
-- What the player has: Digimon on the farms, the reward the tamer points are good for, Digimon altogether, scan data of
-- a species
local COUNTS = { [0] = "farm", "tier", "all", "scan" }
on(0x162, function(s, a, v)
  if a[1] == 1 then s.inserts[0] = tostring(s:tell("count", "points") or 0) end
  s.locals[v(2)] = s:tell("count", COUNTS[a[1]], a[3] and v(3)) or 0
end)
on(0x157, function(s, a, v) s:test((s:tell("count", "stage", v(2)) or 0) >= v(3), a) end)
on(0x167, function(s, a) s:test((s:tell("count", "goodsRoom") or 1) > 0, a) end)
on(0x10C, function(s, _, v) s:tell("money", v(1)) end)
on(0xEA, function(s) s:tell("heal") end)
on(0x112, function(s) s:tell("armed") end) -- the rectangle one stands in counts again (0x0220150C)
on(0xC2, function(s, _, v) s:tell("join", v(1)) end)
on(0x15E, function(s, _, v) s:tell("befriend", v(1)) end) -- friendship of the one who just joined
on(0x2B, function(s) s:tell("followers") end)
on(0x141, function(s, _, v) s:tell("farm", v(1)) end) -- the player gets a farm of this type
on(0x113, function(s) s:tell("farmDay") end)
on(0xE9, function(s, a, v)
  local f = { members = {}, places = {} }
  for i = 1, 5 do
    if a[i] ~= NONE then
      f.members[#f.members + 1], f.places[#f.places + 1] = v(i), i
    end
  end
  s.fight = f
end)
-- Rules of the next battle: 1 no running (true for all of a story), 2 nothing to win, 8 without the reserve, 0x10
-- without the bag. 0x40 marks a wireless one. The Digi-Arena (script 13) uses 8 and 0x10: three battles in a row
-- without healing.
on(0xE6, function(s, _, v)
  local f, n = s.fight, v(1)
  f.noReward, f.noReserve, f.noItems = band(n, 2) ~= 0, band(n, 8) ~= 0, band(n, 0x10) ~= 0
end)
on(0xE7, function(s, _, v) s.fight.background = v(1) end)
on(0xE8, function(s, _, v) s.fight.music = v(1) end)
on(0xC9, function(s)
  local f = s.fight or { members = {}, places = {} }
  f.type = "battle"
  s:setVar(WON, ask(f) == "win" and 0 or 1)
end)
return M
