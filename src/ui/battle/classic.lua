-- The battle as the originals show it, made of their own parts (game.classic, src/rom/battleparts.lua): the upper
-- screen with the order of turns, INFORMATION and BATTLEFIELD, the lower one with the enemies, the menu and the cards
-- of the five places. "classic" puts the two above each other as on a DS, "horizontal" makes one wide screen of them:
-- the order on the left, the battlefield as wide as its picture, INFORMATION below. All sizes are pixels of the DS; the
-- view is scaled by whole numbers (V.fit in src/core/view.lua). For a finger the wide one is laid out anew, half as large
-- again: the battlefield as high as the lower screen, the team in a strip below it, and what one taps larger still. See
-- src/ui/battle/modern.lua for what a look has to offer.
local Lang = require("src.lang")
local W = Lang.text
local View = require("src.core.view")
local Icons = require("src.ui.icons")
local G = require("src.gfx")
local Sprites = require("src.rom.fieldsprites")
local App = require("src.app")
local Settings = require("src.settings")
local Input = require("src.core.input")
local Combat = require("src.combat")
local Ails = require("src.ails")
local Evolve = require("src.evolve")
local ItemText = require("src.ui.itemtext")
local T = require("src.ui.romtext")
local Scan = require("src.ui.battle.scan")
local Slide = require("src.ui.battle.slide")
local Gauge = require("src.ui.battle.gauge")
local Results = require("src.ui.battle.results")
local ResultPage = require("src.ui.battle.resultpage")
local Sound = require("src.sound")
local Ahead = require("src.rom.battlemap").ahead
local Layout = require("src.ui.layout")
local Frames = require("data.games.frames")
local Typed = require("src.typed")
local M = {}
local lg = love.graphics

local PLACE, ROWS = 48, 3 -- width of a card of a place; rows of the list of skills or items
local C, P -- game.classic and content.battleParts while drawing

local function wide() return Settings.battle == "horizontal" end
local function touch() return wide() and Input.touchMode end

-- For a finger, in px of the view: height of the strip with the team, how much larger the buttons and the lists are, the
-- button A from the lower right corner, B, fast forward and the cross of directions (r: what a finger hits, shown: what
-- is seen), what is free for A and B there and for the cross at the left, and how far a tap reaches beyond the ends of a
-- list (px of the list)
local TOUCH = {
  strip = 40,
  buttons = 1.4,
  list = 1.5, -- of skills
  bag = 1.25,
  thumb = { x = 38, y = 32, r = 26, shown = 20 },
  back = { x = 82, y = 21, r = 20, shown = 16 },
  fast = { x = 84, y = 48, r = 15, shown = 11 }, -- between B and the list of skills
  cross = { x = 52, y = 42, r = 46, shown = 32 },
  corner = 100,
  foot = 84,
  beyond = 20,
}

-- Times in seconds as in the original (melonDS, Dawn): what happened to somebody is shown for `life`, an enemy is there
-- for `ready` before it acts
M.life, M.pause, M.ready, M.plain = 1.15, 1.2, 0.9, true
local NUMBER = 0.5 -- the number comes after the figure was hit
local SEEN, WORD = 0.5, 1 -- how long a number and a word are seen, they rise all the time
M.turns = { NUMBER + SEEN, SEEN, WORD }
local SLIDE = 0.13 -- the cards of a side come and go

function M.landings() return Slide.landings() end -- when the cards of the turn order land after the scan
-- A new turn: they move on, steps since then. linked: one more for the same (Lost Evolution)
function M.turn(self)
  self.turned, self.linked = 0, self.acting.again or false
end

-- Who acts several times in a row (Lost Evolution, measured in melonDS, in steps): the words, then the number of what is
-- left to do on its card; the menu and what a wild one does wait for it so long
local CHAIN = {
  word = 28,
  start = 79,
  shown = 50,
  number = 132,
  wait = 140,
  goes = 24,
  linkedNumber = 11,
  linkedGoes = 26,
  linkedWait = 20,
}
local function chained(self)
  local left = (self.acting and self.acting.ahead or 0) + 1
  return C.chain and (self.linked or left > 1) and left or nil
end
local function held(self) return not chained(self) and 0 or self.linked and CHAIN.linkedWait or CHAIN.wait end
function M.held(self)
  C = App.content.game.classic
  return held(self) / Slide.step
end

-- The menu of Lost Evolution comes later than that of Dawn: when it is there, how fast its signs fly in (px in each
-- step), how long the sign in the middle grows and the one beside the chosen one comes out
local CROSS = { there = 49, by = 16, grows = 15, out = 16 }
local function crossTime(self)
  local going = self.parting
  if going and going.phase == "command" then return -math.floor(going.t) end
  return self.phase == "command" and self.turned and self.turned - held(self) - CROSS.there or math.huge
end

-- What the player looks at in Lost Evolution goes the way it came once something is chosen, and what follows comes:
-- after how many steps that happens, when the new page is there and shows its words, px in each step; the box with what
-- something does comes later and faster (measured in melonDS)
local PAGE = { there = 18, words = 20, by = 16, note = 27, noteBy = 32 }
-- For each page: over = steps until what was chosen happens, there = the page is in its place, menu = the menu is when one
-- comes back from it, card = and the card of who acts
local PAGES = {
  command = { over = 19 },
  skills = { over = 19, there = 18 },
  bag = { over = 19, there = 18 },
  move = { over = 22, there = 33, foes = 20, menu = 24, card = 19 },
  relief = { over = 26, there = 37, menu = 21, card = 16 },
}
-- Cards fly 4 px a step, 48 px out of their row and into the other one; a page and its cards come and go 8 px a step
local FLY = { by = 4, out = 12, up = 4, cards = 8 }
local FLIES = { by = 4, out = 16, up = 3, cards = 8 } -- World DS, Dawn and Dusk
local CROSSES = { by = 4, out = 8, up = 4, cards = 8 } -- there, from the team to those who wait
local PLACES = 12 -- steps from one place to the next

-- World DS, Dawn and Dusk (measured in melonDS): C.pace["page>page"] says what is seen on the way from one to the other, in
-- steps after the choice. over: the new page is there and knows what to do, ready: one can choose again, all: everything is
-- in its place. For title,
-- buttons of the menu (rows, from top to bottom), card of who acts, box of a list, own and enemies' cards, "Okay" (ok) and
-- "Back": { n } = it leaves from step n on, n = it is there in step n, true = it stays; what is not named is not seen.
-- hush: a list loses its words, words, labels: it has them again; peek: the tops of the cards look out so early.
-- under: steps until the enemies one aims at have their bar and the sign beside it, dark: until the red on the ground is
-- darkest for the first time.
local ON = {
  command = { menu = true, card = true },
  skills = { menu = true, card = true, box = true },
  bag = { menu = true, box = true },
  move = { own = true, foe = true, back = true },
  relief = { undo = true },
  target = { own = true, ok = true, back = true },
}
local function passes(self, act, to)
  local pace = C.pace and C.pace[self.phase .. ">" .. to]
  if self.trans and not self.trans.ready and not self.released then return true end
  if not pace or self.released or self.changes then return false end
  local hit = to == "act" and "ok"
    or to == "relief" and "swap"
    or self.phase == "relief" and "undo"
    or (self.phase == "move" or self.phase == "target") and "back"
    or self.phase == "command" and "menu"
  self.trans =
    { pace = pace, t = 0, act = act, phase = self.phase, to = to, who = self.actor, hit = hit, list = self.phase }
  return true
end
local function passing(self, dt)
  local tr = self.trans
  if not tr then return end
  if tr.phase ~= self.phase or tr.who ~= self.actor then -- the time was over before
    self.trans = nil
    return
  end
  tr.t = tr.t + dt * Slide.step
  tr.ready = tr.t >= tr.pace.ready
  if not tr.there and tr.t >= tr.pace.over then
    self.released, tr.there = true, true
    local was = self.choice
    tr.act()
    if tr.to == "command" then self.choice = was end -- the menu is where it was
    self.released, tr.phase = nil, self.phase
    if tr.to ~= "act" and self.phase ~= tr.to then self.trans = nil end -- it was refused
    self.dark = tr.pace.dark and self.t + (tr.pace.dark - tr.t) / Slide.step
  end
  if tr.t >= tr.pace.all then self.trans = nil end
end
-- How far a part of the page still is from its place, or already gone; nil: it is not seen. more: px it goes further
local function put(self, name, row, more)
  local tr = self.trans
  if not tr then return (ON[self.phase] or {})[name] and 0 or nil end
  local v, s = tr.pace[name], math.floor(tr.t)
  if row and type(v) == "table" then v = v[row] end
  if v == true then return 0 end
  if type(v) == "number" and not (row and tr.pace.leaves) then
    local far = math.max(0, (v - s) * FLIES.cards + (more or 0))
    if tr.pace.peek and s >= tr.pace.peek then far = math.min(far, 56) end
    return s >= v + (more or 0) / FLIES.cards and 0 or far
  end
  v = type(v) == "table" and v[1] or v
  return v and math.max(0, (s - v + 1) * FLIES.cards)
end
-- The button that was pressed blinks twice.
local function blinks(self, name)
  local s = self.trans and self.trans.hit == name and math.floor(self.trans.t) or 0
  return s >= 3 and s <= 5 or s >= 9 and s <= 11
end
local BLINK = { at = 16, by = { 15 / 16, 15 / 16, 15 / 16 } }
-- Is it on its way? Else it leaves, and `act` follows. Answers whether the choice has to wait.
function M.parts(self, act, to)
  C = App.content.game.classic
  if not C.menu.cross then return passes(self, act, to) end
  if not C.menu.cross or self.released or self.changes or not PAGES[self.phase] then return false end
  if self.parting or self.phase ~= "command" and (self.came or 0) < PAGES[self.phase].there then return true end
  self.parting = { phase = self.phase, who = self.actor, t = 0, act = act }
  return true
end
local function parting(self, dt)
  local going = self.parting
  if not going then return end
  if going.phase ~= self.phase or going.who ~= self.actor then -- the time was over before
    self.parting = nil
    return
  end
  going.t = going.t + dt * Slide.step
  if going.t < PAGES[going.phase].over then return end
  self.parting, self.released = nil, true
  going.act()
  self.released = nil
end
-- A new page: when it came. The menu begins with what was chosen last.
local function paged(self, dt)
  if not C.menu.cross then return end
  if self.phase == self.page then
    self.came = (self.came or math.huge) + dt * Slide.step
    return
  end
  local from = self.page
  self.page, self.came, self.rest, self.cardAt = self.phase, 0, nil, nil
  if self.phase ~= "command" or not PAGES[from] and from ~= "target" then return end
  local page = PAGES[from] or {}
  self.turned, self.cardAt = held(self) + CROSS.there - (page.menu or PAGE.there), page.card
  if self.did[self.actor] then self.choice = M.rests end
end
-- How far a page still is from its place, or already gone; whether its words are seen
local function slid(self)
  if not C.menu.cross or self.changes then return 0, true end
  if self.parting then return math.floor(self.parting.t) * PAGE.by, false end
  local came = self.came or math.huge
  return math.max(0, PAGE.there - math.floor(math.min(came, 99))) * PAGE.by, came >= PAGE.words
end
-- How far the cards of a page still are from their row, or already gone: the own ones (and those who wait), the enemies
local function rowsAway(self)
  local page, going = PAGES[self.phase], self.parting
  if not C.menu.cross then return 0, 0 end
  if going then
    local t = math.floor(going.t)
    return math.max(0, t - 3) * FLY.cards, math.max(0, t - 16) * FLY.cards
  end
  local came = math.floor(math.min(self.came or 99, 99))
  return math.max(0, page.there - came) * FLY.cards, math.max(0, (page.foes or 0) - came) * FLY.cards
end
function M.reliefs() return App.content.game.classic.relief ~= nil end
-- The page comes by itself, when all in front are down (World DS, Dawn and Dusk)
function M.called(self)
  local pace = App.content.game.classic.pace
  if not pace then return end
  self.trans = { pace = pace.called, t = 0, phase = "relief", to = "relief", who = self.actor, there = true }
end
-- cards: { m, from = { row, place }, to = { row, place } }; `act` follows when they are there
function M.fly(self, cards, act)
  C = App.content.game.classic
  local far, way = math.abs(cards[1].to[2] - cards[1].from[2]), C.pace and FLIES or FLY
  if C.pace and cards[1].from[1] ~= cards[1].to[1] then way = CROSSES end
  self.flight = { cards = cards, act = act, t = 0, phase = self.phase, way = way, over = 2 * way.out + far * PLACES }
  return true
end
local function flying(self, dt)
  local f = self.flight
  if f and f.phase ~= self.phase then
    self.flight, f = nil, nil
  end -- the time was over before
  if f then
    f.t = f.t + dt * Slide.step
    if f.t < f.over then return end
    self.flight, self.rest, self.landed = nil, C.pace and 0 or 1, true
    f.act()
  elseif self.phase == "move" or self.phase == "relief" then
    if self.restOn ~= self.phase then -- from one of the two pages to the other
      self.restOn, self.rest = self.phase, nil
    end
    if self.rest then
      self.rest = self.rest + dt * Slide.step
    elseif not C.menu.cross then
      if not self.trans or self.trans.t >= self.trans.pace.own then
        self.rest, self.landed = 0, false
      end
    elseif (self.came or 99) >= PAGES[self.phase].there then
      self.rest = 0
    end
  elseif not C.menu.cross then
    self.rest, self.restOn = nil, nil
  end
end
-- Where a card is that flies, from its old place: to the right, down
local function flown(self, c)
  local s, far, way = math.floor(self.flight.t), c.to[2] - c.from[2], self.flight.way
  local across = math.abs(far) * PLACES
  local x = Layout.clamp(s - way.out, 0, across) * way.by * (far < 0 and -1 or 1)
  local out = math.min(s, way.out)
  local on = Layout.clamp(s - way.out - across, 0, way.out)
  if c.from[1] == c.to[1] then return x, (on - out) * way.up end -- up and down again
  return x, (out + on) * way.up * (c.to[1] > c.from[1] and 1 or -1)
end
-- Are the signs of the support seen, and what is chosen?
local function rested(self)
  local rest = not self.parting and not self.flight and self.rest or 0
  if C.pace then
    local when, tr = C.pace[self.landed and "landed" or "came"], self.trans
    local leaves = tr and tr.to == "command"
    if tr and tr.to ~= self.phase and (tr.to == "relief" or self.phase == "relief") then return false, false end
    if leaves then return tr.t < tr.pace.own[1], true end
    return self.rest and not self.flight and rest >= when.words, self.rest and rest >= when.mark or self.flight ~= nil
  end
  return rest >= 2, rest >= 3 or self.flight ~= nil
end
function M.screens() return wide() and 1 or 2 end
M.rests = "middle" -- where the menu begins once somebody has done something
function M.view(self)
  if touch() then
    if self.phase == "results" then return 512, 200, true end -- both pages side by side
    return 384, 192 + TOUCH.strip, true
  end
  if wide() then return 480, 360 end
  return 256, 384
end

-- Where things are. low: the battlefield, x, y, w, h; order: the column of turns, with the y of "NEXT DIGIMON"; info:
-- INFORMATION. finger: laid out for one.
function M.layout(W, H, horizontal, finger)
  if not horizontal then
    local x, y = math.floor((W - 256) / 2), math.floor((H - 384) / 2)
    return {
      order = { x = x, y = y + 128, top = y, first = y },
      info = { x = x + 112, y = y, columns = 1 },
      mini = { x = x + 112, y = y },
      low = { x = x, y = y + 192, w = 256, h = 192 },
      screen = { x = x, y = y, w = 256, h = 192 },
    }
  end
  if finger and H < 256 + 192 then
    local w, h = math.min(472, W - 112), math.min(256, H - TOUCH.strip)
    local y = math.min(h, H - TOUCH.foot) - 64
    return {
      order = { x = 0, y = y, top = y % 32 - 32, first = 0 },
      info = { x = W - w, y = h, w = w - TOUCH.corner, columns = 3, strip = true },
      low = { x = W - w, y = 0, w = w, h = h },
      screen = { x = 0, y = 0, w = W, h = H },
    }
  end
  local w = math.min(472, W - 112)
  local x = 112 + math.floor((W - 112 - w) / 2)
  local info, mini = { x = x, y = 256, columns = 3 }, nil
  if H >= 256 + 192 then -- a square window: room for the whole panel of the original, with BATTLEFIELD
    info = { x = x + math.floor((w - 136) / 2), y = 256 + math.floor((H - 256 - 192) / 2), columns = 1 }
    mini = info
  end
  return {
    order = { x = 0, y = H - 64, top = (H - 64) % 32 - 32, first = 0 },
    info = info,
    mini = mini,
    low = { x = x, y = 0, w = w, h = 256 },
    screen = { x = 0, y = 0, w = W, h = H },
  }
end

local function layout() return M.layout(View.w, View.h, wide(), touch()) end

-- Where the button A of a finger is, see Battle:drawThumb
function M.thumb()
  if touch() then
    local at = TOUCH.thumb
    return View.w - at.x, View.h - at.y, at.r, true, at.shown
  end
  local at = require("data.ui.battle").thumb
  return View.w - at.right, View.h - at.bottom, at.r, true
end

-- The button for fast forward, see Battle:drawFast; nil: the usual place
function M.fast() return touch() and TOUCH.fast or nil end

-- Where the sign for fast forward of width w stands at the top: beside the two screens, where there is room
function M.fastSign(w)
  local x = layout().screen.x - w - 4
  return not wide() and x >= 0 and x or nil
end

-- The cross of directions and the button B, nil where they have no room
function M.pads()
  local W, H, t = View.w, View.h, TOUCH
  if layout().info.strip then
    return { x = t.cross.x, y = H - t.cross.y, r = t.cross.r, shown = t.cross.shown }, {
      x = W - t.back.x,
      y = H - t.back.y,
      r = t.back.r,
      shown = t.back.shown,
    }
  end
  local x = wide() and 172 or 76 -- upright below the panel; or beside the two screens
  if wide() and H < 628 or not wide() and W < 560 then return end
  local r = wide() and 44 or 58
  return { x = x, y = H - r - 16, r = r + 8, shown = r }, { x = W - 114, y = H - 40, r = 28, shown = 24 }
end

-- For a finger some parts are k times as large, seen from the point x, y that stays: { x, y, k }. zoomed() draws them
-- so, cut() is View.scissor inside of it, and under() tells which of their px lies under a finger.
local function buttonZoom(at) return { at.low.x + at.low.w, at.low.y, touch() and TOUCH.buttons or 1 } end
local function cardZoom(at)
  return { at.low.x + math.floor(at.low.w / 2), at.low.y, touch() and math.min(TOUCH.buttons, at.low.w / 256) or 1 }
end
-- The list of skills or, over the whole width of the original, the one of items: it leaves the order of turns free
local function listZoom(at, bag)
  local k = bag and TOUCH.bag or TOUCH.list
  return { at.low.x + at.low.w, at.low.y + at.low.h, touch() and math.min(k, at.low.w / (bag and 256 or 176)) or 1 }
end

local zoom
local function zoomed(z, draw, ...)
  zoom = z
  lg.push()
  lg.translate(z[1], z[2])
  lg.scale(z[3])
  lg.translate(-z[1], -z[2])
  draw(...)
  lg.pop()
  zoom = nil
end
local function cut(x, y, w, h)
  local z = zoom or { 0, 0, 1 }
  View.scissor(z[1] + (x - z[1]) * z[3], z[2] + (y - z[2]) * z[3], w * z[3], h * z[3])
end
local function under(z, x, y) return z[1] + (x - z[1]) / z[3], z[2] + (y - z[2]) / z[3] end
-- parts -----------------------------------------------------------------------

local quads = setmetatable({}, { __mode = "k" })
-- The pictures of a menu sprite: { image, [frame] = quad }
local function pictures(id, colours)
  local sp = App.content.menuSprite(id)
  if not sp then return end
  local key = colours or sp -- one of its own for other colours
  local q = quads[key]
  if not q then
    -- an empty row below each picture, so that none shows an edge of the next one in a window of an odd size
    local sheet = Sprites.sheet(sp)
    local other = colours or C.recolour and C.recolour[id] -- { [first two bytes of a colour] = another colour }
    local rgba = other
        and sheet:gsub("....", function(c)
          local o = other[c:byte(1) * 256 + c:byte(2)]
          return o and c:byte(4) > 0 and string.char(o[1], o[2], o[3], 255)
        end)
      or sheet
    local all = love.image.newImageData(sp.w, sp.h * sp.count, "rgba8", rgba)
    local apart = love.image.newImageData(sp.w, (sp.h + 1) * sp.count)
    for i = 0, sp.count - 1 do
      apart:paste(all, 0, i * (sp.h + 1), 0, i * sp.h, sp.w, sp.h)
    end
    q = { image = G.compact(apart) }
    all:release()
    apart:release()
    q.image:setFilter("nearest", "nearest")
    for i = 0, sp.count - 1 do
      q[i] = lg.newQuad(0, i * (sp.h + 1), sp.w, sp.h, sp.w, (sp.h + 1) * sp.count)
    end
    quads[key] = q
  end
  return q
end
-- Picture `frame` of a menu sprite; x, y: where the upper left corner of its whole field goes.
local function part(id, x, y, frame, alpha, colours)
  local q = pictures(id, colours)
  if q and q[frame or 0] then
    lg.setColor(1, 1, 1, alpha or 1)
    lg.draw(q.image, q[frame or 0], x, y)
  end
end

local function panel(name, sx, sy, w, h, x, y, coloured)
  local p = P.panel(name, C.colours and C.colours[name])
  if not p then return end
  if not coloured then lg.setColor(1, 1, 1) end
  local image = G.picture(p)
  image:setFilter("nearest", "nearest")
  lg.draw(image, lg.newQuad(sx, sy, w, h, p.w, p.h), x, y)
end

-- The patterns behind INFORMATION and NEXT DIGIMON, which wander: C.roll says how fast. t: seconds
local function pattern(name, t, sx, sy, w, h, x, y)
  local p = P.panel(name, C.colours and C.colours[name])
  if not p then return end
  local roll = C.roll and C.roll[name] or { 0, 0 }
  local tx, ty = math.floor(t * roll[1]) % 64, math.floor(t * roll[2]) % 64
  local first = (sy + ty) % p.h
  while h > 0 do
    local high, left, from, to = math.min(h, p.h - first), w, (sx + tx) % p.w, x
    while left > 0 do
      local across = math.min(left, p.w - from)
      panel(name, from, first, across, high, to, y)
      left, to, from = left - across, to + across, 0
    end
    h, y, first = h - high, y + high, 0
  end
end

-- A window of the original: one colour, a bright line around it.
local function box(x, y, w, h)
  lg.setColor(C.box.line)
  lg.rectangle("fill", x, y, w, h)
  lg.setColor(0, 0, 0, 0.55)
  lg.rectangle("fill", x + 1, y + 1, w - 2, h - 2)
  lg.setColor(C.box.fill)
  lg.rectangle("fill", x + 2, y + 2, w - 4, h - 4)
end

local function text(s, x, y, style, align, w)
  return T.print(P.font(C.fonts.text), s, x, y, style or C.text.box, align, w)
end

-- World DS writes on its blue panels in the colours of another font than on the cards
local ink
local function light(draw, ...)
  local f = C.fonts.light and P.font(C.fonts.light)
  ink = f and f.palette
  draw(...)
  ink = nil
end

-- room: the most it may be wide, w without it
local function name(s, x, y, align, w, room)
  local f = P.font(C.fonts.name)
  s = tostring(s)
  room = room or w
  while room and #s > 1 and T.width(f, s) > room do
    s = s:sub(1, -2):gsub("[\192-\244]$", "")
  end -- cut as in the original
  return T.print(f, s, x, y, ink or f.palette, align, w)
end

local function number(n, x, y, align, w)
  local f = P.font(C.fonts.number)
  return T.print(f, n, x, y, ink or f.palette or P.font(C.fonts.name).palette, align, w)
end

-- The digits of HP and MP on cards stand closer, one each 4 px; the last one of four ends the field
local DIGIT = 4
local function tight(n, x, y)
  local s = tostring(math.floor(n))
  for i = 1, #s do
    number(s:sub(i, i), x + DIGIT * (4 - #s + i - 1), y)
  end
end

-- "now/most" in such digits, 36 px wide
local function share(now, most, x, y)
  tight(now, x, y)
  number("/", x + 4 * DIGIT, y)
  tight(most, x + 5 * DIGIT, y)
end

-- A level; Lost Evolution has a font for these
-- step: px from digit to digit
local function rank(n, x, y, align, w, step)
  local f, s = P.font(C.fonts.level), tostring(n)
  if align == "right" then x = x + w - 1 - 5 * #s end
  if align == "two" and #s == 1 then x = x + (C.one or 5) end
  for i = 1, #s do -- they share their edges
    T.print(f, s:sub(i, i), x + (step or 5) * (i - 1), y, ink or f.palette or P.font(C.fonts.name).palette)
  end
end

local HP, MP =
  { { 5 / 31, 1, 19 / 31 }, { 1, 30 / 31, 30 / 31 }, { 21 / 31, 1, 26 / 31 }, { 5 / 31, 1, 19 / 31 } },
  { { 14 / 31, 11 / 31, 1 }, { 1, 30 / 31, 30 / 31 }, { 20 / 31, 17 / 31, 1 }, { 14 / 31, 11 / 31, 1 } }
-- C.empty: the colours of what is missing; without them it shows the card behind it
local function bar(x, y, w, frac, colours, empty)
  local n = frac > 0 and math.max(1, math.floor(w * math.min(1, frac))) or 0
  lg.setColor(0, 0, 0)
  lg.rectangle("fill", x, y - 1, empty and w or n, 6)
  if empty then
    lg.setColor(empty)
    lg.rectangle("fill", x + n, y, w - n, 4)
  end
  for i = 1, 4 do
    lg.setColor(colours[i])
    lg.rectangle("fill", x, y + i - 1, n, 1)
  end
end

local function hp(m, x, y, w) bar(x, y, w, Gauge.share(m, "hp"), HP, C.empty and C.empty.hp) end
local function mp(m, x, y, w) bar(x, y, w, (m.sp or 0) < 0 and 1 or Gauge.share(m, "sp"), MP, C.empty and C.empty.mp) end

-- pictures of C.race
local SIGN = {
  [Combat.POISON] = Frames.race.poison,
  [Combat.CONFUSION] = Frames.race.confusion,
  [Combat.PARALYSIS] = Frames.race.paralysis,
  [Combat.SLEEP] = Frames.race.sleep,
}
-- The round sign of its race; a status takes turns with it.
local function sign(m, x, y, t)
  local s = m.status and SIGN[m.status.id]
  local race = App.content.species[m.id].race
  if C.raceSigns then race = C.raceSigns[race] end
  part(C.race, x, y, s and t % 1.6 > 0.8 and s or race)
  local ails = (m.main or m).ails
  if not ails or t % 2.4 < 1.2 then return end
  local font, words = App.fonts.tiny, Ails.names(m)[1] -- what a mod brought has no picture: its name, now and then
  local w = font:getWidth(words) + 4
  lg.setColor(0.25, 0.05, 0.35, 0.85)
  lg.rectangle("fill", x + 8 - w / 2, y + 16, w, font:getHeight(), 2, 2)
  G.text(words, x + 10 - w / 2, y + 16, { 1, 0.9, 1 }, font)
end

-- The small "Lv", cut out of the bars of INFORMATION, and the number.
local function level(m, x, y)
  local sp = App.content.menuSprite(C.bars)
  part(C.bars, 0, -1000)
  lg.setColor(1, 1, 1)
  local at = Frames.bars.level
  lg.draw(quads[sp].image, lg.newQuad(at[1], at[2], at[3], at[4], quads[sp].image:getDimensions()), x, y)
  rank(m.level, x + 8, y + 1 + (C.actor and C.actor.level or 0), "two")
end

-- The head; of a fallen one 11 of 31 darker in every colour (measured in melonDS, World DS and Dawn)
local function face(m, x, y)
  local n, down = App.content.species[m.id].face, m.hp <= 0
  if not n then return end
  if down then G.darker(11 / 31) end
  part(n, x, y)
  if down then G.darker() end
end

-- The five boxes that show which places something reaches, left to right: orange, blue where these places are always the
-- same. Edge and middle of each as in melonDS (World DS, Dawn, Lost Evolution).
local function level31(r, g, b) return { r / 31, g / 31, b / 31 } end
local BOXES = {
  off = { level31(19, 19, 19), level31(7, 7, 7) },
  on = { level31(31, 10, 4), level31(31, 24, 0) },
  all = { level31(0, 8, 31), level31(6, 26, 31) },
}
local function reach(what, x, y)
  local mask = what.targets == 0 and 4 or what.targets or 4
  for i = 1, 5 do
    local lit, bx = math.floor(mask / 2 ^ (5 - i)) % 2 == 1, x + (i - 1) * 6
    local c = BOXES[not lit and "off" or what.all and "all" or "on"]
    lg.setColor(3 / 31, 3 / 31, 3 / 31)
    lg.rectangle("fill", bx, y, 6, 8)
    lg.setColor(c[1])
    lg.rectangle("fill", bx, y, 5, 7)
    lg.setColor(c[2])
    lg.rectangle("fill", bx + 1, y + 1, 3, 5)
  end
end

-- A number of up to three figures from x on. World DS gives each a column of its own, the others a space 4 px wide for
-- one that is missing.
local function figures(n, x, y, style)
  local s = tostring(n)
  if not C.columns then return text(s, x, y, style, "right", 13) end
  for i = 1, #s do
    text(s:sub(i, i), x + (3 - #s + i - 1) * C.columns, y, style)
  end
end

-- What stands behind "Effect": only what does damage has a number there
local function power(skill)
  local e = skill.kind == 0 and skill.effects and skill.effects[1]
  return e and e.value or C.none or ""
end

-- The arrows at a list sway: a period of 32 ticks, 4 px (melonDS)
local function sway(t) return math.floor(math.abs(16 - math.floor(t * 60) % 32) / 4) end

local function shadow(m, x, y, alpha)
  local fig = App.content.sprite and App.content.sprite(m.id)
  local own = fig and fig.shadow and App.content.menuSprite(fig.shadow)
  if own then
    local a = own.anims[0] and own.anims[0][1]
    return part(
      fig.shadow,
      x - (a and a.ax or math.floor(own.w / 2)),
      y - (a and a.ay or math.floor(own.h / 2)),
      a and a.frame or 0,
      alpha
    )
  end
  local img = G.image(App.content, m.id)
  local w = img and img:getWidth() or 40
  local n = 1
  for i = 1, #C.shadows do
    local s = App.content.menuSprite(C.shadows[i])
    if s and s.w <= w * 0.9 then n = i end
  end
  local s = App.content.menuSprite(C.shadows[n])
  if s then part(C.shadows[n], x - math.floor(s.w / 2), y - math.floor(s.h / 2), 0, alpha) end
end

-- upper screen ----------------------------------------------------------------

-- On cards World DS has other, short names for species, "MAngemon". Lost Evolution lets long ones go over the face.
local ROOM = 92
local function brief(m)
  local s = App.content.species[m.id]
  return s and s.short and m.name == s.name and s.short or Typed.mon(App.content, m)
end
local function called(m, x, y, w) name(brief(m), x, y, "right", w + (C.named or 0), C.named and ROOM) end

local function orderCard(m, x, y, t)
  part(m.enemy and C.orderCard.enemy or C.orderCard.party, x, y)
  face(m, x + 16, y)
  sign(m, x, y, t)
  hp(m, x + 64, y + (m.enemy and 10 or 2), 32)
  if not m.enemy then mp(m, x + 64, y + 10, 32) end
  called(m, x + 34, y + 16, 60)
end

function M.drawOrder(self, at)
  local n = math.floor((at.order.y - at.order.first) / 32) + 1
  local order = self:turnOrder(n + 1, true)
  pattern(C.panels.next, self.t, 0, 5, 112, 51, at.order.x, at.order.y + 5)
  part(C.next[1], at.order.x + C.next[2], at.order.y)
  local places = {}
  for i = 1, #order do
    local y = i == 1 and at.order.y + 16 or at.order.y - 32 * (i - 1)
    if i == 1 or y >= at.order.top then places[i] = y end
  end
  local o, plan, t = self.opening, nil, self.turned
  if o and o.lies then -- they are there at once
  elseif o then
    local from = {}
    for i, y in ipairs(places) do
      from[i] = y - at.screen.y
    end
    plan, t = Slide.drop(from), (o.t - o.at.cards) * Slide.step
  elseif t and not self.linked then
    plan = Slide.shift(#places)
  end
  for i, y in ipairs(places) do
    orderCard(order[i], at.order.x, y - (plan and Slide.above(plan, i, t) or 0), self.t)
  end
end

-- What is chosen: a skill or an item, or nil. While it is used the original still shows it.
local function chosen(self)
  if self.phase == "skills" then return self:skillList()[self.cursor], "skill" end
  if self.phase == "bag" then
    local r = self.bag:current()
    return r and App.content.items[r.id], "item"
  end
  if self.phase == "target" and not self.protecting then
    return self.item or self.skill, self.item and "item" or "skill"
  end
end

local function describe(what, kind)
  if kind == "item" then
    local own = App.content.itemText and App.content.itemText(what.id)
    return own and own ~= "" and own or table.concat(ItemText.lines(what), " ")
  end
  local own = what.id and App.content.skillText and App.content.skillText(what.id)
  if own and own ~= "" then return own end
  local n, mask = 0, what.targets or 4
  while mask > 0 do
    n, mask = n + mask % 2, math.floor(mask / 2)
  end
  local out = {
    what.kind == 0 and W("battle.hits") or what.own and W("battle.helps") or W("battle.affects"),
    what.all and W("battle.all") or n > 1 and W("battle.places", n) or W("battle.one"),
  }
  if (what.hits or 1) > 1 then out[#out + 1] = W("battle.times", what.hits) end
  return table.concat(out, " ") .. "."
end

-- A text as the game breaks it, or anew where that is too much for the room
local function lines(words, w)
  local f, own = P.font(C.fonts.text), {}
  for l in (words .. "\n"):gmatch("(.-)%s*\n") do
    own[#own + 1] = l
    if #own > 3 or T.width(f, l) > w then return T.wrap(f, (words:gsub("%s+", " ")), w) end
  end
  return own
end

-- One of the team: name, race, level, HP and MP, 112 x 32; wide: digits as far apart as in a text
local function plate(m, x, y, t, wide)
  local shift, down = C.plate or 0, wide and 0 or 1
  name(Typed.mon(App.content, m), x + 16, y + 16 + down, "left", 70)
  local stages = wide and C.results.stages
  if stages then part(stages[1], x + 80, y + 16, stages[2] + Evolve.stage(App.content, m.id)) end
  sign(m, x + 88, y + 16 + down, t)
  part(C.bars, x + 16, y + 8 + down)
  if wide then
    light(rank, m.level, x + 112, y + 24, "two", nil, 6)
  else
    rank(m.level, x + 112 + (C.named or 0), y + 25, "two")
  end
  hp(m, x + 32, y + 34 + down, 32)
  mp(m, x + 88, y + 34 + down, 32)
  local function values(now, most, at)
    if wide then return light(number, ("%4d/%4d"):format(now, most), at, y + 40) end
    share(now, most, at + 8 + shift, y + 41)
  end
  values(m.hp, m.stats.hp, x + 16)
  if (m.sp or 0) >= 0 then values(m.sp or 0, m.stats.sp, x + 72) end
end

-- What a skill or item does or, for a change, what is asked
local function explained(self)
  local what, kind = chosen(self)
  if C.describe and self.phase == "target" then return end
  -- whom to change: no text of its own
  return C.describe and self.phase == "bag" and self.changes and self.message or what and describe(what, kind)
end

-- The same without the level on `w` px, where there is less room than 114: with 98 the MP are closer to the HP, with
-- less there are only the name and the HP
local function slim(m, x, y, w, t)
  local all = w >= 98
  name(Typed.mon(App.content, m), x, y + 16, "left", all and 64 or w)
  View.scissor(x, y + 34, 50, 22) -- of the sprite with all the signs
  part(C.bars, x, y + 9)
  if all then
    View.scissor(x + 50, y + 34, 48, 22)
    part(C.bars, x - 6, y + 9)
  end
  View.scissor()
  hp(m, x + 16, y + 35, 32)
  share(m.hp, m.stats.hp, x + 12, y + 41)
  if not all then return end
  sign(m, x + 66, y + 16, t)
  mp(m, x + 66, y + 35, 32)
  if (m.sp or 0) >= 0 then share(m.sp or 0, m.stats.sp, x + 62, y + 41) end
end

-- In a window over the upper screen
local function described(self, at)
  local words = explained(self)
  if not words then return end
  local d, s = C.describe, at.screen
  local x, y = s.x + d[2], s.y + d[3]
  local came, far = self.came or math.huge, 0
  if self.parting then
    far = math.floor(self.parting.t)
  elseif not self.changes and came < PAGE.note then
    far = PAGE.note - math.floor(came)
  end
  if wide() then
    x, y = at.low.x + math.floor((at.low.w - 200) / 2), at.info.y + 34
  end
  part(d[1], x + far * PAGE.noteBy, y)
  if far > 0 or self.parting then return end
  for i, l in ipairs(T.wrap(P.font(C.fonts.text), words, 188)) do
    if i <= 3 then text(l, x + 4, y + 9 + (i - 1) * 16) end
  end
end

function M.drawInfo(self, at)
  local I = at.info
  local x0, y0 = I.x, I.y
  local what, kind = chosen(self)
  if I.strip and explained(self) then return end -- see explain
  if what and not C.describe then
    local style, x, y = C.text.info, x0 + 8, y0 + (I.columns > 1 and 24 or 16)
    local icon = kind == "item" and Icons.item(what.id)
    if icon then Icons.draw(icon, x, y, 16, 1) end
    text(what.name, x + (icon and 16 or 0), y, style)
    part(C.words.large.range, x, y + 16)
    reach(what, x + 33, y + 21)
    if kind == "skill" then
      part(C.words.large.mp, x + 60, y + 16)
      figures(Combat.cost(self.actor, what), x + 88, y + 16, style)
      part(C.words.large.effect, x, y + 32)
      figures(power(what), x + 32, y + 32, style)
      part(C.words.element, x + 66, y + 32)
      if C.elements[what.element] then part(C.elements[what.element], x + 96, y + 32) end
    end
    local dx, dy, w = x, y + (kind == "item" and 32 or 48), 112
    if I.columns > 1 then
      dx, dy, w = x + 132, y, at.low.w - 150
    end
    for i, l in ipairs(lines(describe(what, kind), w)) do
      if i <= 3 then text(l, dx, dy + (i - 1) * 16, style) end
    end
    return
  end
  for i, m in ipairs(self.party) do
    local x, y = x0, y0 + 32 * (i - 1) - 1
    local narrow = I.strip and math.floor(I.w / 3) < 114
    if I.strip then
      local w = math.floor(I.w / 3)
      x, y = x0 + math.floor((w - 114) / 2) - 16 + (i - 1) * w, y0 - 9
    elseif I.columns > 1 then
      local w = math.floor(at.low.w / 3)
      x, y = x0 + math.floor((w - 120) / 2) - 16 + (i - 1) * w, y0 + 16
    end
    if narrow then
      local w = math.floor(I.w / 3)
      slim(m, x0 + (i - 1) * w + 2, y0 - 9, w - 3, self.t)
    else
      light(plate, m, x, y, self.t)
    end
  end
end

-- For a finger, instead of the team: what the chosen skill or item does. It grows upwards.
local function explain(self, at)
  local I, words = at.info, explained(self)
  if not words then return end
  local lines = T.wrap(P.font(C.fonts.text), words, I.w - 16)
  View.scissor()
  local n = math.max(2, math.min(3, #lines))
  local y = at.screen.h - n * 16 - 6
  if at.screen.h - I.y > 60 then y = I.y + 2 end
  box(I.x + 2, y, I.w - 4, n * 16 + 4)
  for i = 1, math.min(n, #lines) do
    text(lines[i], I.x + 8, y + 2 + (i - 1) * 16)
  end
end

-- The small view of the battlefield, with the enemies on their places. Places measured in melonDS, World DS
local MINI = { { 27, 167 }, { 43, 175 }, { 63, 167 }, { 83, 175 }, { 99, 167 } }
function M.drawMini(self, at)
  local X, Y, s = at.mini.x, at.mini.y, at.screen
  View.scissor(X + 8, Y + 127, 122, 58) -- a tall one stays below the title
  for _, e in ipairs(self.enemies) do
    if e.hp > 0 then
      local place = (C.miniPlaces or MINI)[e.place]
      local x, y = X + place[1], Y + place[2]
      local mini = App.content.species[e.id].mini -- a picture of its own, the shadow is part of it
      local own = mini and App.content.menuSprite(mini)
      if own then
        local a = own.anims[0] and own.anims[0][1]
        part(mini, x - (a and a.ax or math.floor(own.w / 2)), y - (a and a.ay or own.h), a and a.frame or 0)
      else -- a Digimon that a mod brings along
        lg.setColor(0, 0, 0, 0.8)
        lg.ellipse("fill", x, y - 3, 6, 2)
        local img = G.image(App.content, e.id)
        lg.setColor(1, 1, 1)
        if img then lg.draw(img, x, y - 4, 0, 0.28, 0.28, img:getWidth() / 2, img:getHeight()) end
      end
    end
  end
  View.scissor(s.x, s.y, s.w, s.h)
end

-- Which panel has the small view of battle picture n: the last one that begins at or before it.
function M.head(first, n)
  local k = 1
  for i, from in ipairs(first) do
    if from <= (n or 0) then k = i end
  end
  return k
end

-- The grid behind the upper screen, in the wide one behind everything
local function behind(at)
  local s = at.screen
  if wide() then
    local p = P.panel(C.panels.grid, C.colours and C.colours[C.panels.grid])
    if p then
      local k = math.ceil(math.max(s.w / 256, s.h / 192))
      lg.setColor(1, 1, 1)
      lg.draw(G.picture(p), lg.newQuad(0, 0, 256, 192, p.w, p.h), math.floor((s.w - 256 * k) / 2), s.h - 192 * k, 0, k)
    end
  else
    panel(C.panels.grid, 0, 0, 256, 192, s.x, s.y)
  end
end

function M.drawUpper(self, at)
  local s = at.screen
  View.scissor(s.x, s.y, s.w, s.h)
  behind(at)
  local o = self.opening
  if o and o.t < o.at.leave then return View.scissor() end -- nothing else beside the words
  if at.info.strip then
    for x = at.low.x, s.x + s.w - 1, 128 do
      pattern(C.panels.info, self.t, 4, 0, math.min(128, s.x + s.w - x), s.h - at.info.y, x, at.info.y)
    end
  elseif wide() then
    for x = at.low.x, at.low.x + at.low.w - 1, 128 do
      pattern(C.panels.info, self.t, 4, 0, math.min(128, at.low.x + at.low.w - x), s.h - 256, x, 256)
    end
  else
    pattern(C.panels.next, self.t, 0, 5, 256, 51, s.x, s.y + 133)
    pattern(C.panels.info, self.t, 0, 0, 136, 192, at.info.x, s.y)
  end
  if o and o.t < o.at.cards then return View.scissor() end -- the headings and what is below them come with the cards
  local heads = C.panels.heads
  if C.heads then
    heads = heads:format(M.head(C.heads, self.background))
  else -- a number: each battle picture has its own
    heads = heads + (self.background or 0)
  end
  if wide() and at.mini then
    pattern(C.panels.info, self.t, 0, 0, 136, 192, at.info.x, at.info.y)
    panel(heads, 0, 0, 136, 192, at.info.x, at.info.y)
    M.drawMini(self, at)
  elseif at.info.strip then -- no room for the heading
  elseif wide() then
    panel(heads, 0, 0, 136, 16, at.info.x + math.floor((at.low.w - 136) / 2), at.info.y)
  else
    panel(heads, 0, 0, 136, 192, at.info.x, s.y)
    M.drawMini(self, at)
  end
  M.drawInfo(self, at)
  M.drawOrder(self, at)
  if C.describe and not at.info.strip then described(self, at) end
  View.scissor()
end

-- lower screen ----------------------------------------------------------------

local function picture(self)
  return self.background and App.content.battlefield and App.content.battlefield(self.background)
end

-- How far the view can go down in the picture, and whether up and down move it now: while one aims, as in the original
-- (Dawn 0x02234C98)
local function deep(self, at)
  local p = picture(self)
  return math.max(0, (p and p.h or 256) - at.low.h)
end

function M.tilts(self)
  local t = self.phase == "target" and self.targets[self.cursor]
  return t and t.enemy and deep(self, layout()) > 0 or false
end

-- Left edge of the view over places { [1..5] = true }: the middle of what the original has for each (0x02254462), or of
-- the places themselves
local EDGE_OF = { 0, 16, 108, 200, 216 }
local function over(self, at, places, room)
  local sum, n = 0, 0
  for i = 1, 5 do
    if places[i] then
      local x = at.low.w == 256 and room == 216 and EDGE_OF[i]
        or Layout.clamp(M.spot(self, { place = i })[1] - at.low.w / 2, 0, room)
      sum, n = sum + x, n + 1
    end
  end
  return n > 0 and sum / n or room / 2
end

-- Where the view of the picture should be, x and y, and how many frames the way takes: over what is shown or aimed at
-- (5, in World DS 10), always 60 down; over the middle of the enemy that acts or of all who are hit (22). nil: it
-- wanders to and fro, half a pixel a frame, as high as it was before. In Lost Evolution a whole pixel, and each way
-- slows down at its end (M.ease), over the place, not the middle of a figure (Dawn 0x0222B6C0, 0x02229804, 0x02233AF0, 0x02230CA8, 0x02243B44;
-- followed in melonDS).
function M.goal(self, at)
  local near = App.content.game.classic.near or 5
  local p = picture(self)
  local room, low = (p and p.w or 472) - at.low.w, deep(self, at)
  local stay = math.min(low, 60)
  if self.opening then
    local on = self.opening:aim()
    if on and on.enemy then return over(self, at, { [on.place] = true }, room), stay, near end
  end
  if
    self.phase == "command"
    or self.phase == "skills"
    or self.phase == "bag"
    or self.phase == "move"
    or self.phase == "relief"
  then
    return nil, self.up or stay, near, room
  end
  local target = self.phase == "target" and self.targets[self.cursor]
  if target and target.enemy then
    local what = self.item or self.skill
    return over(self, at, what and Combat.covers(what, target) or { [target.place] = true }, room),
      self.tilt or stay,
      near
  end
  local hit = self.phase == "cast" and (self.castPlace and { self.castPlace } or self.castOn)
  if hit and not (hit[1] and hit[1].enemy) then hit = self.actor.enemy and { self.actor } or nil end
  if not hit and self.phase == "enemy" then hit = { self.actor } end
  if hit and App.content.game.classic.ease then
    local places = {}
    for _, e in ipairs(hit) do
      places[e.place] = true
    end
    return over(self, at, places, room), stay, near
  end
  if hit then
    local x, y = 0, 0
    for _, e in ipairs(hit) do
      local s, fig = M.spot(self, e), App.content.sprite and App.content.sprite(Combat.body(e).id)
      local mid = fig and fig.middle or { 0, 60 + 96 - s[2] }
      x, y = x + s[1] + mid[1], y + s[2] + mid[2]
    end
    return Layout.clamp(x / #hit - at.low.w / 2, 0, room), Layout.clamp(y / #hit - 96, 0, low), 22
  end
  local way = self.way -- a way that has begun is gone to its end
  return way and way.x or self.camera or room / 2, way and way.y or self.up or stay, near
end

-- The place of an enemy in the picture. The figure of a large one is drawn from the place of the part with the HP,
-- which need not be the middle.
function M.spot(self, e)
  local p = picture(self)
  local places = p and #p.places == 5 and p.places
    or { { 60, 180 }, { 148, 180 }, { 236, 180 }, { 324, 180 }, { 412, 180 } }
  local x, y, n = places[e.place][1], places[e.place][2], 1
  local fig = e.id and App.content.sprite and App.content.sprite(e.id)
  for place in pairs(not (fig and fig.x) and e.parts or {}) do
    x, y, n = x + places[place][1], y + places[place][2], n + 1
  end
  return { x / n, y / n }
end

-- Whose cards are up now
local function cardsUp(self)
  local own, foe = false, false
  local target = self.phase == "target" and self.targets[self.cursor]
  local moves = self.phase == "move" and not C.menu.cross
  if target and not target.enemy or moves then own = true end
  if moves then foe = true end
  if self.phase == "cast" and self.castOn[1] and not self.castOn[1].enemy then own = true end
  for _, f in ipairs(self.fx) do
    if f.t < M.life - SLIDE then
      if f.who.enemy then
        foe = true
      else
        own = true
      end
    end
  end
  return own, foe
end

-- A frame's step on the way of the view in Lost Evolution, d px before the end (measured in melonDS)
function M.ease(d)
  local far = math.abs(d)
  local step = far > 32 and 16 or far > 16 and 8 or far > 8 and 4 or far > 4 and 2 or 1
  return d < 0 and math.max(d, -step) or math.min(d, step)
end

function M.update(self, dt)
  C = App.content.game.classic
  if self.turned and not self.opening then
    local from = self.turned
    self.turned = from + dt * Slide.step
    local n, opens = Slide.heard(from, self.turned, self.phase == "command")
    if n > 0 and not self.linked then Sound.opening("card") end
    if opens then Sound.opening("menu") end
  end
  parting(self, dt)
  passing(self, dt)
  paged(self, dt)
  flying(self, dt)
  local picked = self.phase == "bag" and self.bag.sel or self.phase == "skills" and self.cursor or self.choice
  local moves = self.parting or self.came and self.came < PAGE.there
  self.picked = picked == self.wasPicked and not moves and (self.picked or 0) + dt * Slide.step or 0
  self.wasPicked = picked
  self.beside = self.choice == self.wasChoice and (self.beside or math.huge) + dt * Slide.step or 0
  self.wasChoice = self.choice
  local own, foe = cardsUp(self)
  if own then self.raised = self.phase == "move" end
  self.cards = self.cards or { 0, 0 }
  for i, up in ipairs({ own, foe }) do
    self.cards[i] = Layout.clamp(self.cards[i] + (up and dt or -dt) / SLIDE, 0, 1)
  end
  local at = layout()
  if not M.tilts(self) then
    self.tilt = nil
  elseif Input.isDown("up") ~= Input.isDown("down") then -- up to the head of a tall one: 2 px a frame, over the whole picture
    local by = (Input.isDown("up") and -120 or 120) * dt
    self.tilt = Layout.clamp((self.tilt or self.up or 60) + by, 0, math.max(0, deep(self, at)))
    self.up, self.way = self.tilt, nil
  end
  local x, y, frames, room = M.goal(self, at)
  if not self.camera then
    self.camera, self.up = x or room / 2, y
  end
  if not x then
    local by = App.content.game.classic.wander or 30
    self.camera = self.camera + (self.back and -by or by) * dt
    if self.camera >= room then
      self.camera, self.back = room, true
    elseif self.camera <= 0 then
      self.camera, self.back = 0, false
    end
    x = self.camera
  end
  if App.content.game.classic.ease then
    self.up, self.eased = y, room and 0 or (self.eased or 0) + dt * 60
    while self.eased >= 1 do
      self.camera, self.eased = self.camera + M.ease(x - self.camera), self.eased - 1
    end
    return
  end
  local way = self.way
  if not way or way.y ~= y or (room and way.x) or (not room and way.x ~= x) then
    way = { x = not room and x or nil, y = y, dx = x - self.camera, dy = y - self.up, left = frames / 60 }
    way.time, self.way = way.left, way
  end
  local step = math.min(dt, way.left)
  way.left = way.left - step
  self.camera, self.up = self.camera + way.dx * step / way.time, self.up + way.dy * step / way.time
  if way.left <= 0 then
    self.camera, self.up = x, y
  end
end

-- The five places of a side, as cards. Answers the x of place i.
local function cardX(at, i) return at.low.x + math.floor((at.low.w - 5 * PLACE) / 2) + (i - 1) * PLACE end
-- One's own are 8 px higher when somebody moves: there the words of the support are under them.
local function cardY(self, at, enemy)
  if C.ownUp and self.phase == "move" then return enemy and at.low.y or at.low.y + at.low.h - C.ownUp end
  return enemy and at.low.y or at.low.y + at.low.h - ((self.raised or self.phase == "move") and 64 or 56)
end

-- How far the cards of a side still are from there: the enemies come from above, one's own from below
local function away(self, enemy)
  if self.phase == "move" and C.menu.cross then
    local own, foe = rowsAway(self)
    return enemy and -foe or own
  end
  if self.phase == "move" and self.trans and self.trans.to == "relief" and not enemy then return 0 end -- they stay
  if self.trans and (self.trans.pace.own or self.trans.pace.foe) then
    return math.min(64, put(self, enemy and "foe" or "own") or 64) * (enemy and -1 or 1)
  end
  local k = 1 - (self.cards and self.cards[enemy and 2 or 1] or 0)
  return math.floor(k * 64 + 0.5) * (enemy and -1 or 1)
end

-- The red card over place i of one's own side: over a card its colours mix with it, beside the card they stand as they
-- are.
local function mark(at, i, y, t)
  local p = P.panel(C.marks.tiles, C.marks.colours)
  if not p then return end
  local image = G.picture(p)
  image:setFilter("nearest", "nearest")
  local q, x = lg.newQuad(0, 0, PLACE, 64, p.w, p.h), cardX(at, i)
  return function(over)
    if not over then
      lg.setColor(1, 1, 1)
      return lg.draw(image, q, x, y)
    end
    View.scissor(at.low.x, y + 7, at.low.w, 48)
    lg.setColor(0, 0, 0, 0.25)
    lg.draw(image, q, x, y)
    lg.setBlendMode("add")
    local pulse, k = C.marks.pulse, 0.62
    if pulse then
      local way = math.abs(t * 60 % (2 * pulse.half) - pulse.half) / pulse.half
      k = math.floor(pulse.from + (pulse.to - pulse.from) * way) / 16
    end
    lg.setColor(1, 1, 1, k)
    lg.draw(image, q, x, y)
    lg.setBlendMode("alpha")
    View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  end
end

-- On the page for moving of World DS, Dawn and Dusk half of the ground is seen through the empty places, and none of the
-- plants before the enemies: there the place has its own colour. cards: { image, quad, x, y }
local cover
local MARKED = { [0x0829] = { 247, 41, 90 } } -- the chosen one is red instead of blue
local function through(self, at, cards)
  for _, c in ipairs(cards) do
    lg.setColor(0, 0, 0, 0.5)
    lg.draw(c[1], c[2], c[3], c[4])
    lg.setBlendMode("add")
    lg.setColor(1, 1, 1)
    lg.draw(c[1], c[2], c[3], c[4])
    lg.setBlendMode("alpha")
  end
  local p = picture(self)
  local front = p and p.front
  if not front or not lg.newShader then return end
  cover = cover
    or lg.newShader([[
      #ifndef LOVE_HIGHP_OR_MEDIUMP
      #define LOVE_HIGHP_OR_MEDIUMP
      #endif
      extern Image card; extern LOVE_HIGHP_OR_MEDIUMP vec2 size; extern LOVE_HIGHP_OR_MEDIUMP vec2 from;
      vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
        float a = Texel(t, uv).a;
        vec4 k = Texel(card, uv * size + from);
        return vec4(k.rgb, a > 0.5 ? k.a : 0.0);
      }]])
  local x = at.low.x - math.floor(Ahead(p, self.camera or 108, at.low.w) + 0.5)
  local y = at.low.y - math.floor((self.up or 60) + 0.5)
  local image = G.picture(front)
  lg.setColor(1, 1, 1)
  for _, c in ipairs(cards) do
    local qx, qy, qw, qh = c[2]:getViewport()
    local w, h = c[1]:getDimensions()
    local x0, y0 = math.max(c[3], at.low.x), math.max(c[4], at.low.y)
    local x1, y1 = math.min(c[3] + qw, at.low.x + at.low.w), math.min(c[4] + qh, at.low.y + at.low.h)
    if x1 > x0 and y1 > y0 then
      View.scissor(x0, y0, x1 - x0, y1 - y0)
      cover:send("card", c[1])
      cover:send("size", { front.w / w, front.h / h })
      cover:send("from", { (qx + x - c[3]) / w, (qy + y - c[4]) / h })
      lg.setShader(cover)
      lg.draw(image, x, y)
      lg.setShader()
    end
  end
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
end

-- The first place of somebody and how many it takes
local function span(m)
  local first, n = m.place, 1
  for place in pairs(m.parts or {}) do
    first, n = math.min(first, place), n + 1
  end
  return first, n
end

local function placeCards(self, at, enemy, marked)
  local y = cardY(self, at, enemy) + away(self, enemy)
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  local marks, clear = {}, C.pace and self.phase == "move"
  for i = 1, 5 do
    if marked and marked[i] and not clear then marks[#marks + 1] = mark(at, i, y - 8, self.t) end
  end
  for _, m in ipairs(marks) do
    m()
  end
  local side, taken = enemy and self.enemies or self.party, {}
  local fly = not enemy and self.flight and self.flight.cards[1]
  local function where(m)
    local first, n = span(m)
    if not fly or fly.m ~= m then return first, n, cardX(at, first), y end
    local dx, dy = flown(self, fly)
    return first, n, cardX(at, first) + dx, y + dy
  end
  for _, m in ipairs(side) do
    local first, n = span(m)
    for i = first, first + n - 1 do
      taken[i] = not (fly and fly.m == m)
    end
  end
  if clear then
    local cards = {}
    for i = 1, 5 do
      local q = not taken[i] and pictures(C.noCard, marked and marked[i] and MARKED or nil)
      if q then cards[#cards + 1] = { q.image, q[0], cardX(at, i), y } end
    end
    through(self, at, cards)
  end
  for i = 1, 5 do
    if not taken[i] and not clear then part(C.noCard, cardX(at, i), y) end
  end
  for _, m in ipairs(side) do
    local _, n, x, y = where(m)
    local middle = math.floor((n - 1) * PLACE / 2)
    part(enemy and C.placeCard.enemy[n] or C.placeCard.party, x, y - 16)
    face(m, x + middle + 16, y)
    sign(m, x + middle, y + 8, self.t)
    rank(m.level, x + middle + 6, y + 24)
  end
  for _, m in ipairs(side) do -- the ends of the bars lie over the card beside them
    local _, n, x, y = where(m)
    hp(m, x + 16, y + 34, n * PLACE - 16)
    if not enemy then mp(m, x + 16, y + 42, 32) end
  end
  for _, m in ipairs(marks) do
    m(true)
  end
  View.scissor()
end

-- The places something reaches when it is aimed at `target`.
local function covered(side, what, target)
  local on = {}
  for _, m in ipairs(Combat.reach(side, what, target)) do
    on[m.place] = true
  end -- of a large one only the parts it hits
  if what.targets and what.targets ~= 0 then
    local at = what.all and 3 or target.place
    for i = 1, 5 do
      if math.floor(what.targets / 2 ^ (at + 2 - i)) % 2 == 1 and at + 2 - i >= 0 and at + 2 - i <= 4 then
        on[i] = true
      end
    end
  end
  return on
end

-- The stripes on the ground in front of the enemies, wider towards the player. The original leaves half of the ground
-- and adds the colour of the stripe; the red of those that are aimed at goes up and down twice a second. Each has a
-- bright edge, with the bare ground between two of them. Measured in melonDS, the same in World DS and Dawn.
local GROUND, RED, EDGE = { 65 / 255, 72 / 255, 90 / 255 }, 250 / 255, { 41 / 255, 124 / 255, 150 / 255 }
local function stripes(self, on, dx, dy)
  local function x(line, y) return 236 + (line - 3.5) * (65 + 0.475 * (y - 132)) + dx end
  local y1, y2 = 132, 256
  local function strip(a, da, b, db, top)
    top = top or y1
    lg.polygon(
      "fill",
      x(a, top) + da,
      top + dy,
      x(b, top) + db,
      top + dy,
      x(b, y2) + db,
      y2 + dy,
      x(a, y2) + da,
      y2 + dy
    )
  end
  local k = self.t * 2 % 1
  k = k < 0.5 and 2 * k or 2 - 2 * k
  local own, ground, bright = C.lanes, C.lanes and C.lanes.ground or GROUND, RED
  if self.dark then -- 15 steps down and up again, brightest until it goes down for the first time
    local tr = self.trans
    local leaves = tr and type(tr.pace.ok) == "table" and tr.t or 0 -- it stands still then
    local s = math.floor((self.t - self.dark) * Slide.step - leaves + 0.5)
    k = s < -15 and 1 or math.abs((s + 15) % 30 - 15) / 15
    bright = 30 / 31
  end
  local red = own and own.from + (own.to - own.from) * k or bright * k
  lg.setColor(0, 0, 0, 0.5)
  for i = 1, 5 do
    strip(i, 1, i + 1, -1, y1 - 1)
  end
  lg.setBlendMode("add")
  for i = 1, 5 do
    lg.setColor(on[i] and red or ground[1], ground[2], ground[3])
    strip(i, 2, i + 1, -2)
  end
  lg.setColor(EDGE)
  for i = 1, 5 do
    strip(i, 1, i, 2)
    strip(i + 1, -2, i + 1, -1)
  end
  for i = 1, 5 do
    lg.rectangle("fill", x(i, y1) + 1, y1 - 1 + dy, x(i + 1, y1) - x(i, y1) - 2, 1)
  end
  lg.setBlendMode("alpha")
end

-- dx, dy: where the picture of the battlefield begins
function M.drawEnemies(self, dx, dy, which)
  for _, e in ipairs(self.enemies) do
    if not which or which(e) then
      local s = M.spot(self, e)
      local x, y = math.floor(s[1] + dx), math.floor(s[2] + dy)
      e.pos = { x, y }
      for _, m in pairs(e.parts or {}) do
        local at = M.spot(self, m)
        m.pos = { math.floor(at[1] + dx), math.floor(at[2] + dy) }
      end
      local there, white = true
      if self.opening then
        there, white = self.opening:look(e)
      else
        white = self:whiteOf(e)
      end
      local hit = self:struck(e)
      -- it blinks, and turns white before it is gone
      if hit and hit < 0.65 and math.floor(hit * 15) % 2 == 0 then white = 0.45 end
      if hit and e.hp <= 0 and hit > 0.65 then white = math.min(1, 0.3 + (hit - 0.65) * 2) end
      if there and (e.hp > 0 or hit and hit < 1) then
        local img, pose = G.image(App.content, e.id), self:pose(e)
        shadow(e, x, e.pos[2])
        local fig = App.content.sprite and App.content.sprite(e.id)
        if fig and fig.x then
          x, y = x + fig.x + math.floor(fig.w / 2), y + fig.y + fig.h
        else
          y = y - 6
        end -- each stands in its own way
        if img then
          local now, px, py, k = G.pose(App.content, e.id, pose, 1)
          lg.setColor(1, 1, 1)
          local ox, oy = math.floor(img:getWidth() / 2) - px, img:getHeight() - py
          lg.draw(now, x, y, 0, 1 / k, 1 / k, ox * k, oy * k)
          if white > 0 then
            G.shape(App.content, e.id, x, y, math.max(img:getWidth(), img:getHeight()), { 1, 1, 1, white }, nil, pose)
          end
        end
      end
    end
  end
end

function M.drawField(self, at)
  local L = at.low
  View.scissor(L.x, L.y, L.w, L.h)
  local p = picture(self)
  local dx, dy = L.x - math.floor((self.camera or 108) + 0.5), L.y - math.floor((self.up or 60) + 0.5)
  -- While a skill plays, World DS, Dawn and Dusk take the same away from every colour: 16 levels are 16 of 31. Lost
  -- Evolution makes them darker by a share.
  local shade, dark = self.phase == "cast" and self.cast:dark() or 0, 0
  if p and shade > 0 and not self.cast.line.depth then
    shade, dark = 0, shade * 16 / 31
  end
  if p then
    lg.setColor(1, 1, 1)
    if dark > 0 then G.darker(dark) end
    G.battlefield(p, dx, dy, 1, self.t * 60)
    if dark > 0 then G.darker() end
  else
    lg.setColor(0.1, 0.16, 0.24)
    lg.rectangle("fill", L.x, L.y, L.w, L.h)
  end
  if shade > 0 then
    lg.setColor(0, 0, 0, shade)
    lg.rectangle("fill", L.x, L.y, L.w, L.h)
  end
  local gone = self.trans and self.trans.pace.ok and type(self.trans.pace.ok) == "table"
  gone = gone and self.trans.t >= self.trans.pace.ok[1]
  local target = self.phase == "target" and not gone and self.targets[self.cursor]
  if target and target.enemy then stripes(self, covered(self.enemies, self.item or self.skill, target), dx, dy) end
  if self.opening then
    self.opening.dx, self.opening.dy = dx, dy
  else
    M.drawEnemies(self, dx, dy)
  end
  if p and p.front then -- plants and rocks before the enemies, faster than the ground
    lg.setColor(1 - shade, 1 - shade, 1 - shade)
    if dark > 0 then G.darker(dark) end
    G.battlefield(p.front, L.x - math.floor(Ahead(p, self.camera or 108, L.w) + 0.5), dy, 1, self.t * 60)
    if dark > 0 then G.darker() end
  end
  local tr, bars, sign = self.trans, true, C.hp
  if tr and tr.phase == "target" then
    local under = tr.pace.under
    if type(tr.pace.ok) == "table" then
      bars = false -- they go before the rest of the page
    elseif under then
      bars, sign = tr.t >= under[1], tr.t >= under[2] and C.hp
    end
  end
  for _, e in ipairs(target and target.enemy and bars and self.enemies or {}) do
    if Gauge.shown(e, "hp") > 0 then
      local x, y = e.pos[1], e.pos[2]
      if C.names then
        if sign then part(sign, x - 31, y + 1) end
        lg.setColor(0, 0, 0)
        lg.rectangle("fill", x - 17, y + 2, 34, 5)
      else
        y = y - 1
        if sign then part(sign, x - 32, y + 1) end
        lg.setColor(4 / 31, 4 / 31, 4 / 31)
        lg.rectangle("fill", x - 17, y + 3, 34, 4)
      end
      hp(e, x - 16, y + 3, 32)
      if C.names then
        rank(e.level, x - 48, y + 2, "right", 16)
        local s, a, b, w, h = brief(e), lg.getScissor() -- a longer one ends at the edge of its room
        View.scissor(x - 32, L.y, 64, L.h)
        name(s, x - 32, y + 11, T.width(P.font(C.fonts.name), s) > 64 and "left" or "center", 64, 200)
        lg.setScissor(a, b, w, h)
      end
    end
  end
end

-- x, y: of the card
local function chain(self, x, y, t)
  local left, from = chained(self), self.linked and CHAIN.linkedNumber or CHAIN.number
  if not self.linked then
    for _, w in ipairs({ { CHAIN.word, C.chain.word }, { CHAIN.start, C.chain.start } }) do
      local n = t - w[1]
      if n >= 0 and n < CHAIN.shown then part(w[2], x, y, n < 5 and 0 or 1) end
    end
  end
  t = t - from
  if t < 0 then return end
  local goes = self.linked and CHAIN.linkedGoes or CHAIN.goes
  local size = (t < 5 or t >= goes) and 0 or t >= 7 and t < 15 and 2 or 1
  part(
    C.chain.times[math.min(left, #C.chain.times)],
    x + math.max(8, 38 - 3 * math.max(0, math.floor(t) - goes)) - 16,
    y + 16,
    size
  )
end

local function actorCard(self, at)
  local far = self.trans and put(self, "card")
  if self.cardAt and self.phase == "command" then -- it comes back from the left
    far = math.max(0, self.cardAt - math.floor(self.came or 99)) * FLY.cards
  end
  if far then
    if far > 128 then return end
    lg.push()
    lg.translate(-far, 0)
  end
  local x, y, m, shift = at.low.x, at.low.y + at.low.h - 72, self.actor, C.actor or {}
  y = y + (shift.down or 0)
  local t = (self.phase == "command" or m.enemy) and self.turned or math.huge
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  part(C.actorFrame, x - Slide.plate(t) - (shift.frame or 0), y)
  if self.linked then
    x = x - Slide.plate(t)
  else
    y = y - Slide.card(t)
  end
  part(m.enemy and C.foeCard or C.actorCard, x, y + 8)
  face(m, x + 16, y + 8)
  sign(m, x, y + 8, self.t)
  local now, most, up = shift.now or 0, shift.most or 0, shift.up or 0
  if m.enemy then
    hp(m, x + 64, y + 18, 32)
  else
    hp(m, x + 64, y + 10, 32)
    mp(m, x + 64, y + 26, 32)
    tight(m.hp, x + 53 + now, y + 17 - up) -- the "/" is in the picture of the card
    tight(m.stats.hp, x + 77 + most, y + 17 - up)
  end
  if not m.enemy and (m.sp or 0) >= 0 then
    tight(m.sp, x + 53 + now, y + 33 - up)
    tight(m.stats.sp, x + 77 + most, y + 33 - up)
  end
  level(m, x, y + 43 - up)
  called(m, x + 22, y + 40, 64)
  if chained(self) then chain(self, x, y, t) end
  if far then lg.pop() end
  View.scissor()
end

-- The upper left corner of button i of the menu and whether the player is on it.
local function button(self, at, i)
  local b = C.menu[i]
  local on = (self.choice or C.menu[1].id) == b.id
  return at.low.x + at.low.w - 256 + C.menu.x - (on and 16 or 0), at.low.y + C.menu.y + (i - 1) * C.menu.step, on
end

-- The cross of signs: those one can go to from the chosen one, and always the first four. In the middle stands once more
-- what this one did last; its menu begins there.
local function meant(self, b) return b.after and self.did[self.actor] or b.command or b.id end
-- Animation n of a menu sprite after t ticks
local function played(id, x, y, n, t)
  local a = (App.content.menuSprite(id) or {}).anims
  a = a and a[n]
  local at, frame = a and math.floor(t or 0) % a.length or 0, 0
  for _, f in ipairs(a or {}) do
    frame, at = f.frame, at - f.ticks
    if at < 0 then break end
  end
  part(id, x, y, frame)
end

local function shownSign(self, b)
  if b.beside and self.parting then return false, false end
  local on = self.choice or C.menu[1].id
  if b.after and not self.did[self.actor] then return false, false end
  return b.id == on or not b.beside or b.beside == on, b.id == on
end

local function cross(self, at)
  local left = at.low.x + math.floor((at.low.w - 256) / 2)
  local t = crossTime(self)
  local far = math.max(0, -math.floor(t) * CROSS.by)
  local signs = {}
  for _, b in ipairs(C.menu) do
    signs[b.id] = b
  end
  local function sign(b, on)
    local is, x, y = signs[meant(self, b)], left + b[1], at.low.y + b[2]
    if b.beside then
      local by, own = math.min(1, math.min(t, self.beside or math.huge) / CROSS.out), signs[b.beside]
      if by < 0 then return end
      if on then by = 1 end
      x = left + own[1] + math.floor((b[1] - own[1]) * by)
      y = at.low.y + own[2] + math.floor((b[2] - own[2]) * by)
    elseif not b.after then
      x, y = x + (b[1] < 128 and -far or b[1] > 128 and far or 0), y + (b[2] < 96 and -far or b[2] > 96 and far or 0)
    end
    local grown = b.after and Layout.clamp((t + CROSS.grows) / CROSS.grows, 0, 1) or 1
    if grown > 0 then
      lg.push()
      lg.translate(x, y)
      lg.scale(grown)
      played(is.sprite, -16, -16, (b.anim or 0) + (on and 1 or 0), self.picked)
      if self:cannot(meant(self, b)) then part(C.menu.never, -16, -16) end
      lg.pop()
    end
    if on and t >= 0 and not self.parting then
      local l = b.labels and b.labels[is.id] or b.label
      part(l[1], x + l[3], y + l[4], l[2])
      text(W(is.word or "battle." .. is.id), x + l[5], y + l[6], nil, "center", 76)
    end
  end
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  for _, beside in ipairs({ true, false }) do -- those that come out from behind another one first
    for _, b in ipairs(C.menu) do
      local there, on = shownSign(self, b)
      if there and (b.beside ~= nil) == beside then sign(b, on) end
    end
  end
  View.scissor()
end

local function menu(self, at)
  if C.menu.cross then return cross(self, at) end
  local right = at.low.x + at.low.w - 256
  local t = self.phase == "command" and self.turned or math.huge
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  local function row(i, more) return self.trans and put(self, "menu", i + 1, more) or Slide.row(i, t) end
  part(C.title[1], right + C.title[2] + row(0), at.low.y + C.title[3])
  for i, b in ipairs(C.menu) do
    local x, y, on = button(self, at, i)
    local lit = on and blinks(self, "menu")
    if lit then G.lifted(BLINK) end
    part(b.sprite, x + row(i, on and 16), y)
    if lit then G.lifted() end
  end
  View.scissor()
end

-- Place and size of a button like "Back". For a finger the button A is in the lower corner, so what the original has there
-- goes to the upper one; the "Back" of the bag stays above the list.
local function buttonAt(at, b)
  local x, y = at.low.x + at.low.w - 256 + b[2], at.low.y + b[3]
  if not touch() then return x, y, buttonZoom(at) end
  if b == C.bagBack then return x, y + at.low.h - 192 - 7, listZoom(at, true) end -- the list is higher there
  if b.touch then
    y = at.low.y + (b.touch < 0 and at.low.h + b.touch or b.touch) / buttonZoom(at)[3]
  elseif b[3] >= 96 then
    y = at.low.y + 6
  end
  return x, y, buttonZoom(at)
end

-- aside: px to the right
-- A button that comes from below with the cards, still so far away
local function rising(at, b, down)
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  local x, y, z = buttonAt(at, b)
  zoomed(z, part, b[1], x, y + down)
  View.scissor()
end
local function buttons(at, aside, ...)
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  for _, b in pairs({ ... }) do -- there may be no "Okay"
    local x, y, z = buttonAt(at, b)
    zoomed(z, part, b[1], x + aside, y)
  end
  View.scissor()
end

-- "Okay" and "Back" of World DS, Dawn and Dusk; the one that was pressed comes further in and blinks
local function press(self, at, b, name)
  local far = b and put(self, name)
  if not far or far > 80 then return end
  local lit = blinks(self, name)
  if lit then G.lifted(BLINK) end
  buttons(at, far - (self.trans and self.trans.hit == name and 16 or 0), b)
  if lit then G.lifted() end
end

-- The list of skills beside the actor's card, or the one of items over the whole width. Answers x, y, width of a row
-- and the first row shown.
function M.list(self, at, bag)
  local items = bag or bag == nil and self.phase == "bag"
  local n, sel = items and #self.bag.rows or #self:skillList(), items and self.bag.sel or self.cursor
  -- it moves on at its edge
  local first = math.max(1, math.min(Layout.clamp(self.first or 1, sel - ROWS + 1, sel), n - ROWS + 1))
  self.first = first
  local x = at.low.x + at.low.w - 256 + (items and 0 or 104)
  return x, at.low.y + at.low.h - (items and not touch() and (C.bagUp or 59) or 66), items and 198 or 96, first, n, sel
end

-- The skills on cards, two at a time. Answers the x and y of the first, which one that is, how many there are.
function M.cards(self, at)
  local n, sel = #self:skillList(), self.cursor
  local first = math.max(1, math.min(Layout.clamp(self.first or 1, sel - 1, sel), n - 1))
  self.first = first
  return at.low.x + math.floor((at.low.w - 256) / 2) + C.cards.x, at.low.y + C.cards.y, first, n, sel
end

local function drawCards(self, at)
  local x, y, first, n, sel = M.cards(self, at)
  local far, words = slid(self)
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  for i = first, math.min(n, first + 1) do -- the upper one comes from above, the lower one from below
    local s, yy, on = self:skillList()[i], y + (i - first) * C.cards.step + (i == first and -far or far), i == sel
    local e = s.effects and s.effects[1]
    local able = self:usable(s)
    -- with stripes if its MP are not enough
    played(C.cards.sprites[s.element] or C.cards.sprites[0], x, yy, (able and 0 or 2) + (on and 1 or 0), self.picked)
    if C.elements[s.element] then part(C.elements[s.element], x + 98, yy + 3) end
    if words then text(s.name, x + 14, yy + 12) end
    reach(s, x + 16, yy + 29)
    part(C.words.values, x + 48, yy + 28)
    number(e and e.value or 0, x + 62, yy + 30, "right", 18)
    number(Combat.cost(self.actor, s), x + 94, yy + 30, "right", 18)
  end
  if first > 1 and words then played(C.cards.up, x + 52, y - 10, 1, self.t * 60) end
  if first + 1 < n and words then played(C.cards.down, x + 52, y + 2 * C.cards.step - 4, 1, self.t * 60) end
  View.scissor()
end

-- The things of Lost Evolution. Answers the x and y of the first row, which one that is, how many are seen, how many
-- there are.
function M.rows(self, at)
  local R, n, sel = C.rows, #self.bag.rows, self.bag.sel
  local room = math.floor((at.low.h / cardZoom(at)[3] - 48) / R.step)
  local seen = math.min(n, R.most, math.max(3, room))
  local first = math.max(1, math.min(Layout.clamp(self.first or 1, sel - seen + 1, sel), n - seen + 1))
  self.first = first
  local x = math.floor((at.low.w - 256) / 2) + R.x
  if touch() then -- beside the larger "Back"
    local z, back = cardZoom(at), buttonZoom(at)
    local free = at.low.w - (256 - C.back[2]) * back[3]
    local over = (x + 149 - at.low.w / 2) * z[3] + at.low.w / 2 - free
    x = x - math.max(0, math.ceil(over / z[3]))
  end
  return at.low.x + x, at.low.y + R.y, first, seen, n
end

local function drawRows(self, at)
  local R, far = C.rows, slid(self)
  local x, y, first, seen, n = M.rows(self, at)
  local function row(i)
    local r, yy, on = self.bag.rows[i], y + (i - first) * R.step, i == self.bag.sel
    local it = App.content.items[r.id]
    local colour = it and R.colours[it.effect] or R.colours.other
    played(R.sprite, x + far, yy, 2 * colour + (on and 1 or 0), self.picked)
    local count, style = (r.right or ""):gsub("%D", ""), r.dim and C.text.dim or nil
    text(r.label or r.title, x + far + 16, yy + 8, style)
    text("x", x + far + 120, yy + 8, style)
    for k = 1, #count do -- each digit has 8 px there
      text(count:sub(k, k), x + far + (#count < 2 and 129 or 119 + 8 * k), yy + 8, style)
    end
  end
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  for i = first, first + seen - 1 do
    if i ~= self.bag.sel then row(i) end
  end
  row(self.bag.sel) -- its frame lies over the others
  if far == 0 then
    local left = x - R.x
    if first > 1 then played(R.up[1], left + R.up[2], at.low.y + R.up[3], 1, self.t * 60) end
    if first + seen <= n then
      played(R.down[1], left + R.down[2], y + seen * R.step + R.down[3] - R.y - R.most * R.step, 1, self.t * 60)
    end
  end
  View.scissor()
end

local function drawList(self, at, bag)
  local x, y, w, first, n, sel = M.list(self, at, bag)
  local x2 = x + w
  local tr, far = self.trans, self.trans and put(self, "box") or 0
  y = y + far
  local right = at.low.x + at.low.w - (bag and 14 or 0)
  local window = bag and C.windows.items or C.windows.skills
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  part(window[1], x - window[2], y - 6)
  part(C.windows.side, at.low.x + at.low.w - 64, y - 6)
  local pace, labels = tr and tr.pace or {}, true
  if pace.hush and tr.t >= pace.hush and not (pace.words and tr.t >= pace.words) then return end
  if pace.words then
    if tr.t < pace.words then return end
    labels = tr.t >= pace.labels
  end
  for i = first, math.min(n, first + ROWS - 1) do
    local yy, row = y + (bag and 3 or 2) + (i - first) * 16, bag and self.bag.rows[i] or self:skillList()[i]
    local label, dim = row.name, self.phase == "skills" and not self:usable(row)
    if bag then
      label, dim = row.label or row.title, row.dim
    end
    cut(x, y, w - 3, 53)
    local icon = self.phase == "bag" and self.bag.rows[i].icon
    if icon then Icons.draw(icon, x + 23, yy, 16, dim and 0.8 or 1) end
    text(label, x + (icon and 40 or bag and 24 or 8), yy, dim and C.text.dim or nil)
    View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
    if i == sel then part(C.cursor, x - (bag and 18 or 26) + sway(self.t), yy + 4) end
  end
  if first > 1 then part(C.up, x + (bag and 88 or 40), y - (bag and 10 or 11) + sway(self.t)) end
  if first + ROWS - 1 < n then part(C.down, x + (bag and 88 or 40), y + (bag and 45 or 44) + sway(self.t)) end
  local m = self.changes and self.bag:current().mon
  if m then -- who would take over
    level(m, x2 + 14, y)
    hp(m, x2 + 9, y + 18, 32)
    number(m.hp .. "/", x2 + 4, y + 24, "right", 42)
    number(m.stats.hp, x2 + 4, y + 33, "right", 42)
    return
  end
  local what, kind = chosen(self)
  if not what then return end
  reach(what, x2 + (bag and 11 or 9), y + (bag and 8 or 7))
  if kind == "skill" then
    if labels then part(C.words.narrow or C.words.effect, x2 + 2, y + 18) end
    text(power(what), x2 + 28, y + 18, nil, "right", right - x2 - 36)
    if labels then part(C.words.mp, x2 + 2, y + 35) end
    text(Combat.cost(self.actor, what), x2 + 28, y + 34, nil, "right", right - x2 - 36)
  else
    local stock, n = W("battle.stock"), (self.bag:current().right or ""):gsub("%D", "")
    if C.columns and Lang.code == "en" then stock = stock:lower() end
    text(stock, x2 + 18, y + 19)
    if C.columns then
      text("x", x2 + 26, y + 35)
      figures(n, x2 + 26, y + 35)
    else
      text((#n < 2 and "x " or "x") .. n, x2, y + 35, nil, "right", right - x2 - 5)
    end
  end
end

local LENDS = { "atk", "def", "spirit", "spd" }
-- What each one gives to those beside it: over the card to the right, under it to the left, as in the original.
local function lend(self, id, x, y, n) played(id, x, y, n, self.rest) end -- its arrow grows, in all games
local LENT = { { 12, -17 }, { -8, 45 } } -- where the words of the support stand on a card: to the right, to the left
local function support(self, at, y)
  local right, left = unpack(C.lends or LENT)
  for _, m in ipairs(self.party) do
    for _, stat in ipairs(LENDS) do
      if m.hp > 0 and m.lends and m.lends[stat] then
        for _, o in ipairs(self.party) do
          if o.place == m.place + 1 and o.hp > 0 then
            lend(self, C.support[stat], cardX(at, m.place) + right[1], y + right[2], 0)
          end
          if o.place == m.place - 1 and o.hp > 0 then
            lend(self, C.support[stat], cardX(at, m.place) + left[1], y + left[2], 1)
          end
        end
        break
      end
    end
  end
end

-- What happened to somebody: numbers in the figures of the game, words in its font.
local function floating(self, at)
  for _, f in ipairs(self.fx) do
    local m, wait = f.who, f.hit and NUMBER or 0
    local x, y = cardX(at, m.place) + 24, cardY(self, at, m.enemy) + (m.enemy and 31 or 3)
    local digits, word = f.text:match("^%+?(%d+)$"), f.kind and C.effects[f.kind]
    if type(word) == "table" then word = word[f.up and 1 or 2] end
    local t = f.t - wait
    y = y - math.floor(digits and math.max(0, t) * 29 or math.max(0, t) * 15)
    if f.t < 0 or t >= (digits and SEEN or WORD) then -- its turn has not come, or is over
    elseif f.t < wait then
      if f.crit then part(C.critical, x - 31, y - 15) end
    elseif digits then
      local sprite = f.heal and C.digits.heal or C.digits.damage
      if f.mark and C.effects[f.mark] then part(C.effects[f.mark], x - 31, y - 28) end
      for i = 1, #digits do
        part(sprite, math.floor(x - #digits * 4.5 + (i - 1) * 9) - 3, y, tonumber(digits:sub(i, i)))
      end
    elseif word then
      part(word, x - 31, y - 15)
    elseif f.text == W("battle.miss") then
      part(C.miss, x - math.floor((App.content.menuSprite(C.miss) or { w = 64 }).w / 2) + 1, y - 15)
    else
      text(f.text, x - 40, y, nil, "center", 80)
    end
  end
end

local function message(self, at, lines)
  local said = self.message
  if self.short and self.short.of == said then said = self.short.text end
  if not lines and (not said or said == "") then return end
  local f, w = P.font(C.fonts.text), 90
  lines = lines or T.wrap(f, said, 200)
  local n = C.windows.note
  if #lines == 1 and T.width(f, lines[1]) <= n[4] - 8 then -- the small window of the original
    local x, y = at.low.x + math.floor((at.low.w - n[4]) / 2), at.low.y + 13
    part(n[1], x - n[2], y - n[3])
    return text(lines[1], x, y + 4, nil, "center", n[4])
  end
  for _, l in ipairs(lines) do
    w = math.max(w, T.width(f, l) + 20)
  end
  local x, y = at.low.x + math.floor((at.low.w - w) / 2), at.low.y + 12
  box(x, y, w, #lines * 16 + 5)
  for i, l in ipairs(lines) do
    text(l, x, y + 2 + (i - 1) * 16, nil, "center", w)
  end
end

-- The words on the upper screen, the scan on the lower one; laid out wide, both share the screen.
function M.drawOpening(self, at)
  local L, s = at.low, at.screen
  local function middle(m)
    if Scan.ready() then return m.pos[1], m.pos[2] - 25, 38 end -- one height for all, as in the original
    local h = G.digimonHeight(App.content, m.id, 64)
    return m.pos[1], m.pos[2] - 6 - h / 2, 32
  end
  self.opening:scan(
    L.x,
    L.y,
    L.w,
    L.h,
    function(which) M.drawEnemies(self, self.opening.dx, self.opening.dy, which) end,
    middle,
    math.max(0.8, L.w / 480),
    function(s, x, y, w, align)
      if align then return text(s, x, y, nil, align, w) end
      name(s, x, y, nil, w)
    end
  )
  local own = Lang.code == "en" and Scan.words(self.fixed, 256) or nil
  self.opening:words(s.x, s.y, s.w, s.h, own)
  View.scissor()
  lg.setLineStyle("smooth")
end

-- The pages of a won battle (src/ui/battle/results.lua)
function M.results(gain) return Results.new(gain, App.content.game.classic.results.pace) end
local D =
  { part = part, panel = panel, text = text, name = name, number = rank, plate = plate, box = box, light = light }

local function dark(by)
  if by <= 0 then return end
  View.scissor()
  lg.setColor(0, 0, 0, by)
  lg.rectangle("fill", 0, 0, View.w, View.h)
  lg.setColor(1, 1, 1)
end

-- The card of who acts goes to the left when its cards come (Lost Evolution)
local function leaves(self, at)
  local left = (math.floor(self.came or 99) + 2) * FLY.cards
  if not C.menu.cross or self.parting or left > 128 or self.relieves then return end
  lg.push()
  lg.translate(-left, 0)
  actorCard(self, at)
  lg.pop()
end

-- "Relief Digimon": the team above, those who wait below (src/ui/battle/relief.lua)
local function reliefY(at, row)
  if row == 1 then return at.low.y + (C.pace and at.low.h - 192 or 0) + C.relief.front end
  return at.low.y + at.low.h - 192 + C.relief.wait
end
-- In World DS, Dawn and Dusk the team goes up from the page for moving while those who wait come from below, and back
local function lowered(self)
  local tr = self.trans
  if not C.pace then return (rowsAway(self)) end
  if not tr then return 0 end
  if tr.to == "relief" then return math.max(0, tr.pace.own - math.floor(tr.t)) * FLIES.cards end
  return math.floor(tr.t) * FLIES.cards
end

-- The buttons of that page, those that are there now: "back", "end"
local function reliefButtons(self)
  if not C.pace then return C.relief.back end
  if self.sure or self.flight then return end
  if self.relieves ~= "called" then return C.relief.back end
  if self.relief.picked then return C.relief.undo end
  for _, m in ipairs(self.party) do
    if m.hp > 0 then return nil, C.relief.over end
  end
end

-- "Change" or "OK" and "Cancel", the chosen one is larger: a picture with both, below it both as they are when chosen
local function surePlace(at, i) return at.low.x + math.floor((at.low.w - 256) / 2) + 48 + (i - 1) * 80, at.low.y + 16 end
local function sure(self, at, there)
  if not (self.sure and there) or self.flight then return end
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  for i = 1, 2 do
    local x, y = surePlace(at, i)
    local on = (i == 1) == (self.sure.yes or false)
    panel(C.relief[self.sure.undo and "change" or "ok"], (i - 1) * 80, on and 32 or 0, 80, 32, x, y)
  end
  View.scissor()
end

local function relief(self, at)
  local r, down = self.relief, lowered(self)
  local lends, chosen = rested(self)
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  local frame, marks, cards, flight = C.relief.frame, {}, {}, self.flight
  local fx, fy = cardX(at, 1) - 8 + frame[2], at.low.y + at.low.h - 192 + frame[3] + down
  if type(frame[1]) == "string" then
    panel(frame[1], 0, 0, 232, 40, fx, fy)
  else
    part(frame[1], fx, fy)
  end
  for row = 1, 2 do
    local y = reliefY(at, row) + down
    for i = r.FIRST[row], r.LAST do
      local m, x, yy = r:who(row, i), cardX(at, i), y
      local on = r.row == row and r.col == i or r.picked and r.picked.row == row and r.picked.col == i
      if chosen and on then marks[#marks + 1] = mark(at, i, y - 8, self.t) end
      for _, c in ipairs(m and flight and flight.cards or {}) do
        if c.m == m then
          local dx, dy = flown(self, c)
          x, yy = x + dx, yy + dy
        end
      end
      if not m or yy ~= y or x ~= cardX(at, i) then
        cards[#cards + 1] = { x = cardX(at, i), y = y, front = row == 1 }
      end
      if m then cards[#cards + 1] = { m = m, x = x, y = yy, last = yy ~= y } end
    end
  end
  for _, m in ipairs(marks) do
    m()
  end
  for pass = 1, 2 do -- those that fly are over the others
    for _, c in ipairs(cards) do
      if (pass == 2) == (c.last or false) then
        if c.m then
          part(C.placeCard.party, c.x, c.y - 16)
          face(c.m, c.x + 16, c.y)
          sign(c.m, c.x, c.y + 8, self.t)
          rank(c.m.level, c.x + 6, c.y + 24)
        elseif not C.pace or c.front then -- there nothing but the frame is seen where nobody waits
          part(C.noCard, c.x, c.y, 0, 1, C.relief.empty)
        end
      end
    end
    for _, c in ipairs(cards) do -- the ends of the bars lie over the card beside them
      if c.m and (pass == 2) == (c.last or false) then
        hp(c.m, c.x + 16, c.y + 34, 32)
        mp(c.m, c.x + 16, c.y + 42, 32)
      end
    end
  end
  for _, m in ipairs(marks) do
    m(true)
  end
  View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
  if lends then support(self, at, reliefY(at, 1)) end
  if not C.pace then return rising(at, C.relief.back, down) end
  sure(self, at, lends)
  local back, over = reliefButtons(self)
  if back then press(self, at, back, "undo") end
  if over then press(self, at, over, "undo") end
end

function M.draw(self)
  C, P = App.content.game.classic, App.content.battleParts
  C.text.dim = C.text.dim or { { 0.6, 0.65, 0.72 }, C.text.box[2] }
  local at = layout()
  lg.setLineWidth(1)
  lg.setLineStyle("rough")
  if self.phase == "results" and self.pages.t >= 0 then
    D.C = C
    if not wide() then M.drawField(self, at) end
    View.scissor()
    behind(at)
    if C.results.one and not wide() then
      View.scissor(at.low.x, at.low.y, at.low.w, at.low.h)
      panel(C.panels.grid, 0, 0, 256, 192, at.low.x, at.low.y)
      View.scissor()
    end
    ResultPage.draw(D, self.pages, at, wide())
    local pace = C.results.pace
    if pace then dark(1 - (math.floor(self.pages.t / pace.bright) + 1) / 16) end
    return lg.setLineStyle("smooth")
  end
  M.drawUpper(self, at)
  M.drawField(self, at)
  if self.opening then return M.drawOpening(self, at) end
  if at.info.strip then explain(self, at) end
  local phase = self.phase
  local own = phase == "target" and self.targets[self.cursor] and not self.targets[self.cursor].enemy
  local up = self.cards or { 0, 0 }
  local onParty = up[1] > 0
  for _, m in ipairs(self.party) do
    m.pos = { cardX(at, m.place) + 28, cardY(self, at) + 40 }
  end
  if phase == "cast" then
    local places = {}
    for i, m in ipairs(self.castPlace and { self.castPlace } or self.castOn) do
      places[i] = { m.pos[1], m.pos[2] - 32 }
    end
    table.sort(places, function(a, b) return a[1] < b[1] end)
    if onParty then placeCards(self, at, false) end
    if up[2] > 0 then placeCards(self, at, true) end
    self.cast:draw(places, 1, { at.low.x, at.low.y, at.low.w, at.low.h })
  end
  local rows = phase == "bag" and C.rows and not self.changes
  local tr = self.trans
  if tr and phase ~= "command" and phase ~= "skills" and phase ~= "bag" then -- what is left of the page before
    if tr.pace.card then actorCard(self, at) end
    if tr.pace.menu then zoomed(buttonZoom(at), menu, self, at) end
    if tr.pace.box then
      local bag = tr.list == "bag"
      zoomed(listZoom(at, bag), drawList, self, at, bag)
      View.scissor()
    end
  end
  if phase == "command" or phase == "skills" or phase == "bag" then
    -- for a finger the list may need the place of the card; whose turn it is stands at "NEXT DIGIMON", too
    local covered = phase == "skills"
      and touch()
      and at.low.w < (C.cards and 208 + 128 * cardZoom(at)[3] or 104 + 176 * listZoom(at)[3])
    if (phase ~= "bag" or rows or tr and tr.pace.card) and not covered then actorCard(self, at) end
    if C.menu.cross then
      if phase == "command" then menu(self, at) end
    elseif phase == "command" or not touch() then -- the larger list has no room beside it
      zoomed(buttonZoom(at), menu, self, at)
    end
    if phase == "skills" and C.cards then
      zoomed(cardZoom(at), drawCards, self, at)
    elseif rows then
      zoomed(cardZoom(at), drawRows, self, at)
    elseif phase ~= "command" and (not tr or put(self, "box")) then
      zoomed(listZoom(at, phase == "bag"), drawList, self, at, phase == "bag")
      View.scissor()
    end
    if phase ~= "command" and C.menu.cross then
      buttons(at, (slid(self)), phase == "bag" and not rows and C.bagBack or C.back)
    end
  elseif own then
    local target = self.targets[self.cursor]
    local on = self.protecting and { [target.place] = true } or covered(self.party, self.item or self.skill, target)
    if tr and (tr.hit and tr.hit ~= "menu" or tr.t < tr.pace.own + C.pace.came.mark) then on = nil end
    placeCards(self, at, false, on)
  end
  if phase == "target" or tr and tr.to == "act" then
    if C.pace then
      press(self, at, C.confirm, "ok")
      press(self, at, C.back, "back")
    else
      buttons(at, 0, C.confirm, C.back)
    end
  elseif phase == "move" then
    placeCards(self, at, true)
    local lends, marks = rested(self)
    placeCards(self, at, false, marks and { [self.cursor] = true })
    if lends then support(self, at, cardY(self, at)) end
    if C.pace then
      press(self, at, C.moveBack, "back")
      if self:canSwap() then press(self, at, C.swap, self.trans and self.trans.hit == "swap" and "swap" or "back") end
    else
      rising(at, C.moveBack, (rowsAway(self)))
    end
    leaves(self, at)
  elseif phase == "relief" and C.relief then
    relief(self, at)
    leaves(self, at)
  elseif phase == "enemy" and self.actor.enemy then
    actorCard(self, at)
  elseif phase ~= "cast" and phase ~= "leave" then
    if onParty then placeCards(self, at, false) end
    if up[2] > 0 then placeCards(self, at, true) end
  end
  floating(self, at)
  if phase == "leave" and self.results then
    local lines = { self.message }
    for _, l in ipairs(self.results) do
      lines[#lines + 1] = l
    end
    message(self, at, lines)
  elseif phase == "wait" or phase == "cast" or phase == "leave" or phase == "enemy" then
    message(self, at)
  elseif self.notice then
    message(self, at, { self.notice })
  elseif phase == "results" then
    local pace = C.results.pace
    dark(math.min(1, (self.pages.t + pace.dark + pace.black) / pace.dark))
  end
  View.scissor()
  lg.setLineStyle("smooth")
end

-- input -----------------------------------------------------------------------

function M.pressed(self, a)
  C = App.content.game.classic
  if self.trans and not self.trans.ready then return end
  local cross = C.menu.cross
  if cross and (self.parting or crossTime(self) < 0) then return end -- not there yet, or gone
  if cross and a ~= "primary" then
    local from = self.choice or "skill"
    self.choice = self.did[self.actor] and cross.after[from] and cross.after[from][a]
      or cross[from] and cross[from][a]
      or self.choice
    if self.choice ~= from then
      self.beside, self.wasChoice = 0, self.choice
    end
    return
  end
  local n, i = #App.content.game.classic.menu, 1
  local list = App.content.game.classic.menu
  for k, b in ipairs(list) do
    if b.id == self.choice then i = k end
  end
  if a == "up" then
    self.choice = list[(i - 2) % n + 1].id
  elseif a == "down" then
    self.choice = list[i % n + 1].id
  elseif a == "primary" then
    self:command(meant(self, list[i]))
  end
end

-- Row `to` of the skills or items is chosen, or the next one behind it that is no title
function M.scroll(self, to)
  if self.phase ~= "bag" then
    self.cursor = to
    return
  end
  local rows, by = self.bag.rows, to < self.bag.sel and -1 or 1
  while rows[to] and rows[to].title do
    to = to + by
  end
  if rows[to] then self.bag.sel = to end
end

function M.pointer(self, x, y)
  local function inside(...) return Layout.holds({ ... }, x, y) end
  C, P = App.content.game.classic, App.content.battleParts
  local at = layout()
  local phase = self.phase
  if phase == "results" then return self:pressed("primary") end
  if self.parting or self.flight or self.trans and not self.trans.ready then return end
  local function on(b)
    local bx, by, z = buttonAt(at, b)
    local px, py = under(z, x, y)
    return Layout.holds({ bx, by + (b[4] or 0), 80, 32 }, px, py)
  end
  if phase == "command" then
    for i, b in ipairs(C.menu.cross and {} or C.menu) do
      local bx, by = button(self, at, i)
      local px, py = under(buttonZoom(at), x, y)
      if Layout.holds({ bx, by + C.menu.inset, 64, C.menu.step }, px, py) then
        self.choice = b.id
        return self:command(b.id)
      end
    end
    for _, b in ipairs(C.menu.cross and crossTime(self) >= 0 and C.menu or {}) do
      local bx = at.low.x + math.floor((at.low.w - 256) / 2) + b[1]
      if shownSign(self, b) and inside(bx - 16, at.low.y + b[2] - 16, 32, 32) then
        local before = self.choice or "skill"
        self.choice = b.id
        if b.opens and before ~= b.id and not self:cannot(b.opens) then return end -- first it shows the sign beside it
        return self:command(meant(self, b))
      end
    end
  elseif phase == "skills" and C.cards then
    local cx, cy, first, n, sel = M.cards(self, at)
    x, y = under(cardZoom(at), x, y)
    for i = first, math.min(n, first + 1) do
      if inside(cx + 8, cy + (i - first) * C.cards.step + 8, 112, 36) then
        if i == sel then return self:pressed("primary") end
        self.cursor = i
        return
      end
    end
    if inside(cx, cy - 20, 128, 28) then
      return self:pressed("up")
    elseif inside(cx, cy + 2 * C.cards.step - 4, 128, 24) then
      return self:pressed("down")
    end
    self:pressed("secondary")
  elseif phase == "bag" and C.rows and not self.changes then
    if on(C.back) then return self:pressed("secondary") end
    local rx, ry, first, seen, n = M.rows(self, at)
    x, y = under(cardZoom(at), x, y)
    ry = ry + 8 -- the empty edge of the sprite
    if inside(rx + 11, ry, 138, seen * C.rows.step) then
      local i = first + math.floor((y - ry) / C.rows.step)
      if i == self.bag.sel then return self:pressed("primary") end
      return M.scroll(self, i)
    end
    if inside(rx + 11, ry - 20, 138, 20) then
      return first > 1 and M.scroll(self, first - 1)
    elseif inside(rx + 11, ry + seen * C.rows.step, 138, 20) then
      return first + seen <= n and M.scroll(self, first + seen)
    end
    self:pressed("secondary")
  elseif phase == "skills" or phase == "bag" then
    if phase == "bag" and C.bagBack and touch() and on(C.bagBack) then return self:pressed("secondary") end
    local lx, ly, w, first, n, sel = M.list(self, at)
    x, y = under(listZoom(at, phase == "bag"), x, y)
    if touch() then -- a tap beyond an end shows what comes there
      local to = inside(lx, ly - TOUCH.beyond, w, TOUCH.beyond - 1) and first - 1
        or inside(lx, ly + 51, w, TOUCH.beyond) and first + ROWS
      if to then
        if to >= 1 and to <= n then M.scroll(self, to) end
        return
      end
    end
    if inside(lx, ly, w, 53) then
      local i = first + Layout.clamp(math.floor((y - ly - 2) / 16), 0, ROWS - 1)
      if i > n then return end
      if i ~= sel then
        if phase == "bag" then
          if not self.bag.rows[i].title then self.bag.sel = i end
        else
          self.cursor = i
        end
        return
      end
      return self:pressed("primary")
    end
    if inside(lx, ly - 12, w, 12) then
      return self:pressed("up")
    elseif inside(lx, ly + 53, w, 13) then
      return self:pressed("down")
    end
    self:pressed("secondary")
  elseif phase == "target" then
    if C.confirm and on(C.confirm) then
      return self:pressed("primary")
    elseif on(C.back) then
      return self:pressed("secondary")
    end
    local target, what = self.targets[self.cursor], not self.protecting and (self.item or self.skill) or nil
    for _, m in ipairs(target.enemy and Combat.aims(self.enemies) or self.party) do
      local hit = m.enemy and m.pos and math.abs(x - m.pos[1]) < 40 and y > m.pos[2] - 100 and y < m.pos[2] + 16
        or not m.enemy and inside(cardX(at, m.place), cardY(self, at), PLACE, 48)
      if hit then
        if not what and target == m or what and Combat.covers(what, target)[m.place] then
          return self:pressed("primary")
        end -- once more: that one
        self.cursor = Combat.aimOn(self.targets, what, m) or self.cursor
        return
      end
    end
  elseif phase == "move" then
    if on(C.moveBack) then return self:pressed("secondary") end
    if C.swap and self:canSwap() and on(C.swap) then return self:pressed("menu") end
    for i = 1, 5 do
      if inside(cardX(at, i), cardY(self, at), PLACE, 48) then return self:move(i) end
    end
  elseif phase == "relief" and C.relief then
    for i = 1, self.sure and 2 or 0 do
      local bx, by = surePlace(at, i)
      if inside(bx, by, 80, 32) then
        self.sure.yes = i == 1
        return self:pressed("primary")
      end
    end
    if self.sure then return end
    local back, over = reliefButtons(self)
    if back and on(back) then return self:pressed("secondary") end
    if over and on(over) then return self:pressed("menu") end
    local r = self.relief
    for row = 1, 2 do
      for i = r.FIRST[row], r.LAST do
        if inside(cardX(at, i), reliefY(at, row), PLACE, 48) and r:who(row, i) then
          if r.picked and row == r.picked.row then r:back() end -- another one of the same row
          if r.may and (row == 2 and not (r.picked and r.may(r:who(row, i)))) then return end
          r.row, r.col = row, i
          return self:pressed("primary")
        end
      end
    end
  else
    self:pressed("primary")
  end
end

-- When a game is left
function M.reset()
  C, P = nil, nil
end

return M
