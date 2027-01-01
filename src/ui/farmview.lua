-- The farm at the top right of the field, what the original shows on the upper screen. The player switches it on
-- (action "farm"), and it fades in by itself when a Digimon there does something. Until then the minimap is at this
-- place.
local View = require("src.core.view")
local G = require("src.gfx")
local App = require("src.app")
local Settings = require("src.settings")
local Farm = require("src.farm")
local Sprites = require("src.rom.fieldsprites")
local Picture = require("src.ui.farmpicture")
local Text = require("src.ui.farmtext")
local Stage = require("src.ui.farmstage")
local Balloon = require("src.ui.balloon")
local T = require("src.ui.romtext")
local U = require("data.ui.field").farm
local Layout = require("src.ui.layout")
local Num = require("src.num")
local Typed = require("src.typed")
local Ahead = require("src.ahead")
local Native = require("src.native")
local lg = love.graphics

local V = {}
V.__index = V
local OCTANT = { [0] = "right", "downright", "down", "downleft", "left", "upleft", "up", "upright" }

function V.new() return setmetatable({ alpha = 0, light = 1, ticks = 0, actors = {}, queue = {} }, V) end

local function any() return App.content.farm and App.content.maps.picture and App.state.farms and #App.state.farms > 0 end

-- Someone on a farm did something: { m, good, outcome, changes }, see src/islands.lua; or { m, lines = { ... } }.
function V:notify(deed)
  if not (deed and Settings.farmEvents and any() and deed.m and deed.m.farm) then return end
  if #self.queue < U.most then self.queue[#self.queue + 1] = deed end
  if deed.good then self.holds = App.content.game.farm.shows end
end

-- Does somebody do something there, or wait for it? The clock of the farm stands meanwhile (flag 0x66 in World DS). Where
-- ours has a shorter scene than the original, the clock stands for as many steps as there (farm.shows).
function V:telling()
  if self.holds then return true end
  if self.deed and self.deed.good then return true end
  for _, d in ipairs(self.queue) do
    if d.good then return true end
  end
  return false
end

-- The script puts the view away or takes it out again: what happens there is over (flag 0x61, 0x0208D258)
function V:put(away)
  self.away = away
  if away then self:stop() end
end

function V:stop()
  self.holds = nil
  if self.deed then self:finish() end
  self.queue = {}
end

-- Switches the view on or off. Returns false when there is no farm.
function V:toggle()
  if not any() then return false end
  local seen = Settings.farm or self.deed ~= nil
  if self.deed then self:finish() end -- its scene ends too, not only the deed
  self.queue = {}
  Settings.set("farm", not seen)
  return true
end

-- The button: what is at this place in turn: the minimap, the farm, or nothing, where a finger moves the view. Who has
-- turned the minimap off only switches the farm. Returns false when there is nothing to change.
function V:turn()
  if Settings.minimap == "off" or self.deed and not Settings.farm then return self:toggle() end
  if Settings.farm and any() then
    self:toggle()
    Settings.set("minimap", "swipe")
  elseif Settings.minimap == "swipe" then
    Settings.set("minimap", "on")
  elseif not self:toggle() then -- no farm yet
    Settings.set("minimap", "swipe")
  end
  return true
end

function V:shown() return self.alpha > 0.5 end

-- The farm to show: where the deed is, else the one the Digivice shows (Dawn, Dusk) or the first; it stays while the
-- view fades out.
local function which(self, going)
  local n = #App.state.farms
  local i = self.deed and self.deed.m.farm or going and self.i or App.state.shown or 1
  return Layout.clamp(i, 1, n)
end

local function actor(self, m, home)
  local a = self.actors[m]
  if not a then
    a = { x = home[1], y = home[2], dir = 7, vx = 0, vy = 0, count = love.math.random(0, U.think - 1) }
    self.actors[m] = a
  end
  a.home = home
  return a
end

local function face(a, dx, dy)
  if dx ~= 0 or dy ~= 0 then a.dir = Sprites.DIRS[OCTANT[math.floor(math.atan2(dy, dx) / (math.pi / 4) + 0.5) % 8]] end
end

-- Someone with nothing to do (0x020C47A4): every 16 steps it stops or goes on in one of eight directions, in a box
-- around its place.
local function stroll(a)
  a.count = a.count + 1
  if a.count >= U.think then
    a.count, a.vx, a.vy = 0, 0, 0
    if love.math.random(0, 1) == 1 then
      local r = love.math.random(0, 65534)
      local way, up, down = r % 3, r < 21845 and a.y > a.home[2] - U.box[2], r < 43690 and a.y < a.home[2] + U.box[2]
      local vy = up and -1 or down and 1 or 0
      if way == 0 and a.x < a.home[1] + U.box[1] then
        a.vx, a.vy = 1, vy / 2
      elseif way == 1 and a.x > a.home[1] - U.box[1] then
        a.vx, a.vy = -1, vy / 2
      else
        a.vy = vy
      end
    end
  end
  a.x, a.y, a.walks = a.x + a.vx, a.y + a.vy, a.vx ~= 0 or a.vy ~= 0
  face(a, a.vx, a.vy * 2)
end

-- One field step of someone: goes to a.goal, or wanders.
local function live(a, busy)
  if a.goal then
    local dx, dy = a.goal[1] - a.x, a.goal[2] - a.y
    local far = math.sqrt(dx * dx + dy * dy)
    if far <= U.walk then
      a.x, a.y, a.goal, a.walks = a.goal[1], a.goal[2], nil, false
    else
      a.x, a.y, a.walks = a.x + dx / far * U.walk, a.y + dy / far * U.walk, true
      face(a, dx, dy)
    end
  elseif busy then
    a.walks = false
  else
    stroll(a)
  end
end

-- What the view looks at when nothing happens: one after the other of those who are there and of the goods, in any
-- order (0x0228622C)
local function sights(self)
  if self.sight and self.sight.x then return self.sight end
  if not self.tour or #self.tour == 0 then
    self.tour = {}
    for _, s in ipairs(self.spots) do
      if s.at then table.insert(self.tour, love.math.random(1, #self.tour + 1), s) end
    end
  end
  local s = table.remove(self.tour)
  local at = s and (s.m and self.actors[s.m] or { x = s.at[1], y = s.at[2] })
  self.sight = at and { x = at.x, y = at.y } or { x = self.map.w / 2, y = self.map.h / 2 }
  return self.sight
end

-- A deed with a scene of its own, see src/ui/farmstage.lua
function V:play()
  if self.stage:step() then return end
  self.done = (self.done or 0) + 1
end

function V:finish()
  local a = self.actors[self.deed.m]
  if a and a.back then
    a.goal, a.back = a.home, nil
  end
  self.deed, self.done, self.focus, self.stage, self.sight = nil, nil, nil, nil, nil
end

-- The next deed that waits, once nothing else is shown
function V:nextDeed()
  local deed = table.remove(self.queue, 1)
  if deed.m.farm then -- else it has left meanwhile
    self.deed, self.at = deed, 0
    deed.lines = deed.lines or Text.deed(deed)
  end
end

local function fontOf(name) return App.content.battleParts and App.content.battleParts.font(name) end

-- How many parts of the farm day are over
local function clock(parts)
  return Layout.clamp(math.floor((App.state.dayTime or 0) / App.content.game.farm.day * parts), 0, parts)
end

-- The frame around the picture when n parts of the day are over: a clock without a box shows them by its colours
local function frame(s, n)
  local swap = {}
  for i = s.clock.box and s.clock.parts or n, s.clock.parts - 1 do
    swap[s.clock.first + i] = s.clock.first + i + s.clock.dark
  end
  return App.content.battleParts.panel(s.panel, nil, swap)
end

-- What the view of farm i with picture n needs, into w; in a task it pauses
local function make(w, i, n, deed)
  local content = App.content
  local s = content.game.farm.screen
  for _, who in ipairs(content.farm.maps[n] and Picture.spots(i, content.farm.maps[n]) or {}) do
    Picture.ready(who)
    Native.pause()
  end
  if s and content.battleParts then
    frame(s, clock(s.clock.parts))
    Native.pause()
    local name, said = fontOf(s.name.font), deed and fontOf("font00")
    if name then T.ready(name, s.name.colours) end
    Native.pause()
    if said then T.ready(said, U.result.text.colours) end
  end
  if s and content.menuSprite then content.menuSprite(s.sign[1]) end
  Native.pause()
  w.map, w.places = Picture.load(n) -- last: these pictures are freed by hand
end

function V:drop()
  local w = self.work
  self.work = nil
  if not w then return end
  w.task:close()
  if w.map then Picture.free(w.map) end
end

-- Whether all of it is there. In one piece it stopped the game on a PS Vita for 0.45 s, so src/ahead.lua makes it, and
-- the view comes when it is done.
function V:ready()
  if not Native.there then return true end
  local i = which(self, false)
  local n = Picture.number(i)
  if self.work and (self.work.i ~= i or self.work.n ~= n) then self:drop() end
  if not self.work then
    local w = { i = i, n = n }
    w.task = Native.task(function() make(w, i, n, self.deed) end)
    w.task.gentle = true
    self.work = w
  end
  if not self.work.task.over then Ahead.first(self.work.task) end
  return self.work.task.over or false
end

-- The frame for the next part of the day, before it begins
function V:nextFrame()
  local s = App.content.game.farm.screen
  if not (Native.there and s and App.content.battleParts) or s.clock.box then return end
  local n = clock(s.clock.parts) + 1
  if n > s.clock.parts then n = 0 end
  if self.later ~= n then
    self.later = n
    self.next = Native.task(function() frame(s, n) end)
    self.next.gentle = true
  end
  if not self.next.over then Ahead.first(self.next) end
end

-- Fades in or out. Answers whether it is to be seen.
function V:fade(quiet)
  -- a scene hides the view, the moment it takes to change places does not
  self.waited = quiet and (self.waited or 0) + 1 or 0
  local brief = self.alpha > 0 and self.waited <= U.patience
  local wanted = self.deed or Settings.farm and (not quiet or brief)
  if self.alpha == 0 then
    if not wanted then
      self:drop()
    elseif not self:ready() then
      return wanted
    end
  end
  self.alpha = Num.toward(self.alpha, wanted and 1 or 0, 1 / U.fade)
  return wanted
end

-- The sign goes first, then the lines, then something happens; after it the lines come back before the sign does
-- (0x02286A28, 0x02286E78)
function V:stepSign()
  self.light = self.deed and math.max(0, self.light - U.live.off) or math.min(1, self.light + U.live.on)
  -- "LIVE"; "CALL!" while the report of a day waits (0x02286C6C)
  local call = App.farmReport and App.farmReport.unread and 1 or 0
  if self.what ~= call then
    self.what, self.sign = call, nil
  end
  self.sign = not self.deed and self.light == 1 and (self.sign or -1) + 1 or nil
end

-- Loads the farm that is to be seen, and where everything stands on it. Answers false when there is no picture.
function V:loadFarm(leaving)
  self.i = which(self, leaving)
  local n = Picture.number(self.i)
  if self.number ~= n or self.from ~= self.i then
    if self.number ~= n then
      local w = self.work
      self.work = nil
      if w and w.map and w.n == n then
        self.map, self.places = w.map, w.places
      else
        self.map, self.places = Picture.load(n)
      end
    end
    self.number, self.from, self.cam, self.sight, self.tour, self.actors = n, self.i, nil, nil, nil, {}
  end
  if not (self.map and self.places) then return false end
  self.spots = Picture.spots(self.i, self.places)
  return true
end

-- Everybody who lives there. d: the deed that is shown now, nil = none; the one it is about goes to its good first.
function V:stepActors(d)
  local target
  for _, s in ipairs(self.spots) do
    if d and d.good and s.good and s.good.kind == d.good then target = target or s.at end
  end
  for _, s in ipairs(self.spots) do
    if s.m and s.at then
      local a = actor(self, s.m, s.at)
      local mine = d and d.m == s.m
      if mine and self.at == 1 and target then
        a.goal, a.back = { target[1] + 10, target[2] + 4 }, true
      end
      if mine and not a.goal and not self.done then -- it is there
        self.done = 0
        if a.back then a.dir = Sprites.DIRS.left end
      end
      if not s.m.egg then live(a, mine) end
      s.at, s.dir, s.actor = { math.floor(a.x), math.floor(a.y) }, a.dir + (a.walks and 8 or 0), a
      if mine then self.focus = a end
    end
  end
end

-- The middle of what is seen moves one pixel a step
function V:stepView()
  local to = self.focus or sights(self)
  self.cam = self.cam or { to.x, to.y }
  local dx, dy = to.x - self.cam[1], to.y - self.cam[2]
  local far = math.sqrt(dx * dx + dy * dy)
  if far <= 1 then
    self.cam[1], self.cam[2] = to.x, to.y
    self.sight = nil
  else
    self.cam[1], self.cam[2] = self.cam[1] + dx / far, self.cam[2] + dy / far
  end
end

-- One field step. quiet: a scene plays or the player can not walk; then nothing new begins.
function V:step(quiet)
  if self.holds then self.holds = self.holds > 1 and self.holds - 1 or nil end
  if not any() then
    self.alpha = 0
    return
  end
  if not self.deed and #self.queue > 0 and not quiet then self:nextDeed() end
  local wanted = self:fade(quiet)
  if self.alpha == 0 then
    self.map, self.number, self.actors, self.stage, self.sight, self.tour = nil, nil, {}, nil, nil, nil
    return
  end
  self.ticks = self.ticks + 1
  self:nextFrame()
  self:stepSign()
  if not self:loadFarm(not wanted) then
    if self.deed then self:finish() end -- there is no picture to show it on
    return
  end

  local d = self.light == 0 and self.deed or nil
  if d and d.good and self.at == 0 and not self.stage then self.stage = Stage.new(d, self.i, self.map, self.places) end
  if d then self.at = self.at + 1 end
  if self.stage then
    self:play()
    if (self.done or 0) > U.stay or self.at > U.never then return self:finish() end
    self.cam = { self.stage:look() }
    return
  end
  self:stepActors(d)
  if d then
    if self.done then self.done = self.done + 1 end
    if (self.done or 0) > U.stay or self.at > U.longest then self:finish() end
  end
  self:stepView()
end

-- Its size on the view; at 100% whole px of the window for one of the picture, see View.screen
function V.rect()
  local w, h, k = View.screenSize(U.w, U.h, U.size)
  local s = math.min(Settings.farmScale, (View.w - 20) / w, (View.h - 50) / h)
  w, h, k = w * s, h * s, k * s
  return View.w - w - 10, 10, w, h, k
end

local E = require("data.games.frames").emotes
local BUBBLE = { E.drop, E.dots, E.exclamation, E.exclamation } -- by outcome of a deed

-- One line of text: in the font of the game, else in ours
local function line(text, x, y, colours, font)
  local f = fontOf(font or "font00")
  if f then return T.print(f, text, x, y, colours) end
  lg.setFont(App.fonts.small)
  lg.setColor(colours[1])
  lg.print(text, x, y)
end

local function broken(text, w)
  local f = fontOf("font00")
  if f then return T.wrap(f, text, w) end
  return select(2, App.fonts.small:getWrap(text, w))
end

local PALE, GOLD = { { 1, 1, 1 }, { 0.26, 0.5, 0.7 } }, { { 1, 0.9, 0.5 }, { 0.45, 0.35, 0.1 } }
-- Words of ours in a box above the lower edge of the frame, with a title
local function words(lines, title)
  local rows = {}
  for _, l in ipairs(lines) do
    for _, r in ipairs(broken(l, U.w - 32)) do
      rows[#rows + 1] = r
    end
  end
  while #rows > 4 do
    table.remove(rows, 1)
  end
  local n = #rows + (title and 1 or 0)
  local h = n * 14 + 8
  local y = U.h - 42 - h
  lg.setColor(0.45, 0.78, 0.97)
  lg.rectangle("fill", 10, y, U.w - 20, h)
  lg.setColor(0.125, 0.255, 0.54)
  lg.rectangle("fill", 11, y + 1, U.w - 22, h - 2)
  if title then line(title, 16, y + 2, GOLD) end
  for i, l in ipairs(rows) do
    line(l, 16, y + 2 + (i - (title and 0 or 1)) * 14, PALE)
  end
end

-- What came of a deed, in the box of the original (its picture, green in the first game, orange in Dawn and Dusk): it
-- comes in from the left, stays and leaves to the right (0x0202C294 in Dawn). done: steps since it began
local function result(lines, title, done)
  local b, rows = U.result, { title }
  local own = App.content.game.farm.screen
  local t = own and own.result or b.text
  for _, l in ipairs(lines) do
    for _, r in ipairs(broken(l, t.w)) do
      rows[#rows + 1] = r
    end
  end
  local more = math.max(0, #rows * t.row + 14 - b.h) -- a long one makes it higher
  local top = -math.floor(more / 2)
  local p = App.content.battleParts and App.content.battleParts.panel(b.panel)
  local x = V.slide(done or b.come)
  lg.push()
  lg.translate(x, top)
  if p then
    local w, h, cut = b.pic[3], b.pic[4], b.cut -- the rows below the cut are repeated in a higher box
    Balloon.picture(p, b.at[1], b.at[2], w, cut, b.pic[1], b.pic[2])
    for y = 0, more - 1 do
      Balloon.picture(p, b.at[1], b.at[2] + cut + y, w, 1, b.pic[1], b.pic[2] + cut)
    end
    Balloon.picture(p, b.at[1], b.at[2] + cut + more, w, h - cut, b.pic[1], b.pic[2] + cut)
  else
    lg.setColor(t.edge or b.edge)
    lg.rectangle("fill", b.x, b.y, b.w, b.h + more, b.round)
    lg.setColor(t.fill or b.fill)
    lg.rectangle("fill", b.x + 1, b.y + 1, b.w - 4, b.h + more - 4, b.round - 1)
  end
  for i, r in ipairs(rows) do
    line(r, t.x, t.y + (i - 1) * t.row, t.colours)
  end
  lg.pop()
end

-- Where the box is `done` steps after it began, in px from its place
function V.slide(done)
  local b = U.result
  if done < b.come then return -(b.come - done) * b.speed end
  return math.max(0, done - (U.stay - b.come)) * b.speed
end

-- Every second line of the picture, as one thing to draw
local stripes
local function lined()
  local corners = {}
  for y = 0, U.h - 1, 2 do
    -- stylua: ignore
    for _, c in ipairs({ { 0, y }, { U.w, y }, { 0, y + 1 }, { U.w, y }, { U.w, y + 1 }, { 0, y + 1 } }) do
      corners[#corners + 1] = c
    end
  end
  return lg.newMesh(corners, "triangles", "static")
end

-- What lies over the farm: lines like on the picture of a camera, the frame, a sign, the name of the farm
local function over(self, balloon)
  if self.light > 0 then
    local s = App.content.game.farm.screen
    local by = s and s.light or U.live.light
    if by.own then -- mixed, else added
      local n = by.own * self.light
      lg.setBlendMode("alpha", "premultiplied")
      lg.setColor(by[1] * n, by[2] * n, by[3] * n, (1 - by.behind) * self.light)
    else
      lg.setBlendMode("add")
      lg.setColor(by[1], by[2], by[3], self.light)
    end
    stripes = stripes or lined()
    lg.draw(stripes)
    lg.setBlendMode("alpha")
  end
  local content = App.content
  local s = content.game.farm.screen
  local parts = s and content.battleParts
  if parts then
    local box = s.clock.box
    local p = frame(s, clock(s.clock.parts))
    if p then
      Balloon.picture(p, 0, 0, U.w, U.h)
      if box then -- what is left of the day is dark, from above
        local dark = math.floor(box[4] * (1 - clock(s.clock.parts) / s.clock.parts))
        if dark > 0 then Balloon.picture(p, box[1], box[2], box[3], dark, U.w + box[1], box[2]) end
      end
    end
  end
  if not s then return balloon and balloon() end
  local sign = self.sign and content.menuSprite and content.menuSprite(s.sign[1])
  if sign then G.fieldSprite(sign, self.what or 0, self.sign, s.sign[2], s.sign[3]) end
  local f = fontOf(s.name.font)
  if f then
    T.print(f, Typed.farm(content, App.state, self.i), s.name.x, s.name.y, s.name.colours, "center", s.name.w)
  end
  if balloon then balloon() end -- over everything, the frame and its name plate included, as in the original
end

local function axis(p, view, size)
  if view >= size then return math.floor((size - view) / 2) end
  return Layout.clamp(math.floor(p - view / 2 + 0.5), 0, size - view)
end

-- What the one who did something feels
local function bubble(self, s, x, y)
  if not (self.done and self.deed and s.m == self.deed.m) then return end
  local bubbles, n = App.content.emotes, BUBBLE[self.deed.outcome or 3]
  local list = bubbles and bubbles.anims[n]
  if list then
    local id = App.content.species[s.m.id].walker
    local sp = id and App.content.fieldSprite and App.content.fieldSprite(id) or nil
    local across, up = Sprites.corner(sp, sp and Sprites.at(sp, (s.dir or 7) % 8, 0))
    G.fieldSprite(bubbles, n, math.min(self.done, list.length - 1), x + across, y + up)
  else
    line(({ "!", "...", "~" })[n + 1], x - 3, y - 44, GOLD)
  end
end

local function inside(self)
  lg.clear(0.1, 0.16, 0.14, 1)
  local cx, cy = axis(self.cam[1], U.w, self.map.w), axis(self.cam[2], U.h, self.map.h)
  if self.stage then
    self.stage:draw(cx, cy, U.w, U.h)
    local t = self.stage.text
    over(self, t and function()
      local n, m = self.stage:written(), self.deed.m
      if Balloon.has() then
        Balloon.draw(self.stage:speaker(cx, cy), { text = t.text, name = t.name, face = Balloon.face(m.id) }, n)
      else
        words(Balloon.written(t.text, n, 4), t.name)
      end
    end)
    if self.done and not t then result({ unpack(self.deed.lines, 2) }, nil, self.done) end
    return
  end
  self.bubble = self.bubble or function(s, x, y) return bubble(self, s, x, y) end
  Picture.draw(self.map, self.spots, cx, cy, self.ticks, nil, self.bubble)
  over(self)
  if self.done and self.deed then result({ unpack(self.deed.lines, 2) }, self.deed.lines[1], self.done) end
end

-- Draws the picture in it, see Scenes.prepare
function V:prepare()
  if self.alpha == 0 or not (self.map and self.places) then return end
  if not self.canvas then
    self.canvas = lg.newCanvas(U.w, U.h, { dpiscale = 1 })
    self.canvas:setFilter("nearest", "nearest")
  end
  local old = lg.getCanvas()
  lg.push("all")
  lg.reset()
  lg.setCanvas(self.canvas)
  inside(self)
  lg.setCanvas(old)
  lg.pop()
  local _, _, _, _, k = V.rect()
  self.image, self.times = View.enlarge(self.canvas, k)
end

-- covered: another screen lies above the field, so the window must stay below it
function V:draw(covered)
  if self.alpha == 0 or not (self.map and self.places) then return end
  if not self.image then self:prepare() end
  local x, y, w, h, k = V.rect()
  local image, times = self.image, self.times
  self.image = nil
  local look = require("src.ui.theme").look()
  if look then
    look.panel(x - 4, y - 4, w + 8, h + 8, 0.95 * self.alpha)
  else
    lg.setColor(0.03, 0.08, 0.17, 0.8 * self.alpha)
    lg.rectangle("fill", x - 2, y - 2, w + 4, h + 4)
  end
  if covered then
    lg.setColor(1, 1, 1, self.alpha)
    lg.draw(self.canvas, x, y, 0, k)
  else
    View.screen(image, x, y, k, self.alpha, times)
  end
end

function V.onto(px, py)
  local x, y, w, h = V.rect()
  return px >= x - 2 and px <= x + w + 2 and py >= y - 2 and py <= y + h + 2
end

return V
