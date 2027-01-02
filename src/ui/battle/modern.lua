-- The battle on one screen, as it is made for this engine: command wheel (bottom-left), party cards (bottom), turn
-- order rail (right), enemy HP over each enemy (top bar when alone). Layout comes from data/ui/battle.lua.
-- A look of the battle (this and src/ui/battle/classic.lua) has draw(battle), pointer(battle, x, y), pressed(battle,
-- action) for the choice of a command, and may have view(battle) (the least size it needs) and update(battle, dt). What
-- happens is in src/scenes/battle.lua.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local Pads = require("src.core.pads")
local Stills = require("src.core.stills")
local G = require("src.gfx")
local App = require("src.app")
local Rules = require("data.rules")
local Combat = require("src.combat")
local Lang = require("src.lang")
local Scan = require("src.ui.battle.scan")
local Wheel = require("src.ui.battle.wheel")
local Pieces = require("src.ui.battle.pieces")
local Change = require("src.ui.battle.change")
local Summary = require("src.ui.battle.summary")
local Gauge = require("src.ui.battle.gauge")
local Theme = require("src.ui.theme")
local L = require("data.ui.battle")
local List = require("src.ui.list")
local Icons = require("src.ui.icons")
local Sprites = require("src.rom.fieldsprites")
local St = require("src.state")
local Settings = require("src.settings")
local Layout = require("src.ui.layout")
local Skin = require("src.ui.skin")
local Badges = require("src.ui.badges")
local M = {}
local NONE = {} -- the parts of all that have none
local lg = love.graphics

-- A piece of the screen as the theme draws it, see src/ui/battle/pieces.lua
local function piece(name)
  local look = Theme.look()
  return look and look.battle[name] or Pieces[name]
end

local function anchor(a, w)
  return View.w * a.anchor[1] + a.offset[1] - (w or 0) * a.anchor[1], View.h * a.anchor[2] + a.offset[2]
end

-- The commands around the middle: Digimon World DS has none for protecting.
local function around()
  local out = {}
  for _, b in ipairs(L.wheel.buttons) do
    if b.id ~= "guard" or App.content.game.protect then out[#out + 1] = b end
  end
  return out
end

-- More commands on small plates over the wheel, each with a key of its own: two in Lost Evolution, and in the other games
-- one to those who wait while somebody moves. Each is as wide as its key and its word need. Answers all of them, or the
-- one at x, y.
local function more(self, x, y)
  local cx, cy = anchor(L.wheel)
  local all = self.phase == "command" and App.content.game.autoAndChange and L.wheel.more
    or self.phase == "move" and self:canSwap() and L.wheel.swap
    or NONE
  local m, n, total = L.wheel.small, #all, 0
  local most = n > 0 and (m.room[n] - (n - 1) * m.gap) / n
  for _, b in ipairs(all) do
    local key, f = Input.device ~= "touch" and Input.hint(b.key) or nil, App.fonts.small
    b.sign, b.signFont = key, key and Pads.isSign(key) and f or App.fonts.tiny
    b.signs = key and b.signFont:getWidth(key) + m.pad[2] or 0
    b.w = math.min(most, math.max(m.w, math.ceil(b.signs + f:getWidth(T(b.label)) + 2 * m.pad[1])))
    total = total + b.w + m.gap
  end
  -- they grow to the left until they are at the edge
  local left = math.max(m.edge, cx - m.left + (n * (m.w + m.gap) + m.gap) / 2 - total)
  for _, b in ipairs(all) do
    b.x, b.y, b.h = left, cy - m.up, m.h
    left = left + b.w + m.gap
    if x and Layout.holds({ b.x, b.y, b.w, b.h }, x, y) then return b end
  end
  return not x and all or nil
end

-- The directions pick a command on the wheel, the same one again uses it, the opposite one goes back to the middle.
function M.pressed(self, a)
  if a == "left" or a == "right" or a == "up" or a == "down" then
    local id, again = Wheel.go(around(), self.choice, a)
    if again then
      self:command(id)
    else
      self.choice = id
    end
  elseif a == "primary" then
    self:command(self.choice or L.wheel.center.id)
  elseif a == "secondary" then
    self.choice = nil
  else
    for _, b in ipairs(more(self)) do
      if b.key == a then return self:command(b.id) end
    end
  end
end

function M.pointer(self, x, y)
  if self.phase == "cast" or self.phase == "results" then
    self:pressed("primary")
  elseif self.phase == "command" then
    local cx, cy = anchor(L.wheel)
    local small = more(self, x, y)
    if small then return self:command(small.id) end
    local b = piece("wheel").at(around(), x - cx, y - cy)
    if b then
      self.choice = Input.device ~= "touch" and b.dir and b.id or nil
      return self:command(b.id)
    end
  elseif self.phase == "skills" then
    local px, py, w, row, _, top = M.skillBox(self)
    local i = math.floor((y - top) / row) + 1
    if x >= px and x < px + w and self:skillList()[i] and y >= top then
      self.cursor = i
      return self:pressed("primary")
    end
    if x >= px and x < px + w and y >= py and y < top then return end -- the line above the skills
    self.phase = "command"
  elseif self.phase == "bag" then
    local again = self.bag:click(x, y)
    if again ~= nil then
      self:pickItem()
    else
      self:leaveBag()
    end
  elseif self.phase == "target" then
    local best, near
    -- the nearest one, since they stand close together
    for _, m in ipairs(self.targets[self.cursor].enemy and Combat.aims(self.enemies) or self:team()) do
      local whole = Combat.body(m) -- all of a large one can be touched: the part nearest to it is meant
      local h, d = whole.pos and M.height(whole), nil
      if
        h
        and math.abs(x - whole.pos[1]) < math.max(44, (whole.box or 0) * (whole.zoom or 1) / 2)
        and y > whole.pos[2] - h - 12
        and y < whole.pos[2] + 12
      then
        d = math.abs(x - M.stand(self, m)) -- they stand on a slant, so only how far to the side counts
      end
      if d and (not near or d < near) then
        best, near = m, d
      end
    end
    best = best and Combat.aimOn(self.targets, not self.protecting and (self.item or self.skill) or nil, best)
    if best then
      self.cursor = best
      return self:pressed("primary")
    end
    self:unaim()
  elseif self.phase == "move" then
    if more(self, x, y) then return self:pressed("menu") end
    for i = 1, 5 do
      local px, py = M.place(self, i)
      if math.abs(x - px) < 22 and y > py - 50 and y < py + 14 then return self:move(i) end
    end
    self:menu()
  elseif self.phase == "relief" then
    Change.pointer(self, x, y)
  else
    self:pressed("primary")
  end
end

-- drawing ---------------------------------------------------------------------

local function online(line, i)
  local k, a, b = (i - 1) / 4, line.from, line.to
  local left = math.max(View.w * a[1], line.minX or 0)
  local right = math.min(View.w * b[1], View.w - (line.right or 0))
  return left + (right - left) * k, View.h * (a[2] + (b[2] - a[2]) * k)
end

-- Where place i of the party is on the screen. On a touch screen the cards can stand beside the button A, further to the
-- left than usual; then the team stands closer together.
local near = {} -- the line then, kept as long as nothing it depends on changes
local function teamLine(self)
  local line, n, look = L.partyLine, #self.party, piece("cards")
  if Input.device ~= "touch" then return line end
  if near.w ~= View.w or near.h ~= View.h or near.n ~= n or near.look ~= look then
    near.w, near.h, near.n, near.look = View.w, View.h, n, look
    local cards, stacked = look(n)
    near.line = line
    if stacked then
      local least = math.max(View.w * line.from[1], line.minX or 0) + L.touch.team
      local right = View.w - math.max(least, cards[#cards][1] - 24)
      near.line = { from = line.from, to = line.to, minX = line.minX, right = math.max(line.right or 0, right) }
    end
  end
  return near.line
end
function M.place(self, i) return online(teamLine(self), i) end

-- The same for the enemies, whose line is another one when they are wide, see M.crowd
local function enemyAt(self, i) return online(self.enemyLine or L.enemyLine, i) end

-- Where an enemy stands on it; a large one stands in the middle of its places
local function middle(m)
  local sum, n = m.place, 1
  for place in pairs(m.parts or NONE) do
    sum, n = sum + place, n + 1
  end
  return sum / n
end

-- Whether an enemy may show its walking sprite: if the player likes. One that takes several places is a giant made of
-- parts and keeps its battle sprite, and so does the only enemy of a story battle unless the player wants it small too.
local function small(m) return Settings.smallEnemies and not next(m.parts or NONE) and not (m.boss and Settings.bossArt) end

-- The walking sprite of m, or nil: then its battle sprite is used, or what a resource pack has for battles.
local function walker(m)
  if G.replaced(App.content, m.id) then return nil end
  if m.enemy and not small(m) then return nil end
  local id = App.content.species[m.id].walker
  return id and App.content.fieldSprite and App.content.fieldSprite(id)
end

local function direction(m) return Sprites.DIRS[m.enemy and L.enemyDir or L.partyDir] end

-- The box a battle sprite of w x h pixels is drawn in: small ones twice as large as long as they fit into `usual`, the
-- others pixel by pixel, and smaller only where the room is too small for them.
function M.box(w, h, usual, roomW, roomH)
  local s = math.min(usual / w, usual / h)
  s = s >= 1 and math.floor(s) or math.min(1, roomW / w, roomH / h)
  return s * math.max(w, h)
end

-- How many times as large as its box a single boss of w x h pixels is drawn, k: the size of one of its pixels there.
-- As large as the data says, in whole px of the screen; for want of room smaller, but never smaller than without this.
function M.bossZoom(w, h, k, roomW, roomH)
  local B, d = L.boss, View.density()
  local most = math.min(roomW / w, roomH / h)
  local want = math.min(k * B.zoom, most)
  local even = math.floor(want * d + 0.01) / d
  return math.max(1, (even >= k * B.least and even or want) / k)
end

-- Finds room for several enemies: `line` becomes theirs, and the answer is how many times as large as usual they are
-- drawn. all: { at = place, may lie between two, w =, h = usual size in px, fixed = it cannot be made smaller }, ...
-- from left to right.
function M.crowd(all, line)
  local C, E, right = L.crowd, L.enemyLine, View.w - piece("railWidth")()
  local said, steps, s = L.message.offset[1] + L.message.width + 4, 0, 1
  for _, e in ipairs(all) do
    if not e.fixed then steps = math.floor((1 - C.least) * 20 + 0.5) end
  end
  line.from, line.to, line.right = line.from or {}, line.to or {}, 0
  for step = 0, steps do
    s = 1 - step / 20
    for wider = 0, 4 do
      local k = wider / 4
      local x1 = View.w * (E.from[1] + (C.left - E.from[1]) * k)
      local x5 = math.min(View.w * E.to[1], View.w - E.right * (1 - k))
      for _, e in ipairs(all) do -- nobody reaches into the turn order
        local w = e.w * (e.fixed and 1 or s)
        if e.at > 1 then x5 = math.min(x5, x1 + (right - w / 2 - x1) * 4 / (e.at - 1)) end
      end
      line.from[1], line.from[2] = x1 / View.w, E.from[2] + C.lower * k
      line.to[1], line.to[2] = x5 / View.w, E.to[2] + C.lower * k
      local fits, before, last = true, nil, nil
      for _, e in ipairs(all) do
        local x, y = online(line, e.at)
        local by = e.fixed and 1 or s
        local w = e.w * by
        local top = x - math.max(w, L.enemyHpWidth) / 2 < said and C.message or C.top
        fits = fits and x - w / 2 >= C.edge and (e.fixed or y - e.h * by >= top)
        fits = fits and (not before or (before + w) / 2 <= (x - last) * C.overlap)
        before, last = w, x
      end
      if fits then return s end
    end
  end
  return s
end

-- Height in px of m on the screen, about.
function M.height(m)
  local sp = walker(m)
  local f = sp and Sprites.at(sp, direction(m), 0)
  return f and Sprites.height(sp, f) * L.walkerZoom
    or G.digimonHeight(App.content, m.id, m.box or L.spriteSize) * (m.zoom or 1)
end

-- Where the message stands
local function messageAt(self)
  local x, y = anchor(L.message)
  return x, #self.enemies == 1 and y + 34 or y -- the bar of the only enemy is up there
end

-- The cards of the page "Relief Digimon" trade their places, see src/ui/battle/change.lua
function M.fly(self, cards, act) return self.phase == "relief" and Change.fly(self, cards, act) end

-- What the player is asked to choose
local CHOOSING = { command = true, skills = true, bag = true, target = true, move = true, relief = true }

-- Whose turn it is steps forward, and back when it is over.
function M.update(self, dt)
  Change.update(self, dt)
  for _, m in ipairs(self:team()) do
    local goal, was = self.actor == m and m.hp > 0 and self.phase ~= "move" and 1 or 0, m.forward or 0
    local by = dt / L.step.time
    m.forward = goal > was and math.min(goal, was + by) or math.max(goal, was - by)
    m.walks = m.forward ~= was -- (m.step belongs to the turn order)
  end
  local T, shown = L.tamer, self.tamer or 0
  self.tamer = CHOOSING[self.phase] and math.min(1, shown + dt / T.come) or math.max(0, shown - dt / T.go)
end

-- The player, who fades out while the turns are taken.
function M.drawTamer(self, x, y)
  local id = St.hero(App.state, App.content)
  local sp = id and App.content.fieldSprite and App.content.fieldSprite(id)
  if not sp then return end
  local k = self.tamer * self.tamer * (3 - 2 * self.tamer)
  if not sp.below then
    lg.setColor(0, 0, 0, 0.4 * k)
    lg.ellipse("fill", x, y, 20, 6)
  end
  lg.push()
  lg.translate(math.floor(x), math.floor(y))
  lg.scale(L.walkerZoom)
  G.fieldSprite(sp, Sprites.DIRS[L.partyDir], self.t * 60, 0, 0, k)
  lg.pop()
end

-- The five places while somebody moves, and what it gives to its neighbours there: "ATK" with an arrow to each side.
local LENDS = { { "atk", "stat.atk" }, { "def", "stat.def" }, { "spirit", "stat.spirit" }, { "spd", "stat.spd" } }
function M.drawPlaces(self)
  for i = 1, 5 do
    local x, y = M.place(self, i)
    local on = i == self.cursor
    lg.setColor(on and { 1, 0.8, 0.2, 0.35 } or { 0.3, 0.8, 1, 0.18 })
    lg.ellipse("fill", x, y, 26, 8)
    lg.setColor(on and { 1, 0.8, 0.2 } or { 0.5, 0.9, 1, 0.8 })
    lg.setLineWidth(on and 2 or 1)
    lg.ellipse("line", x, y, 26, 8)
    lg.setLineWidth(1)
  end
end

function M.drawSupport(self)
  lg.setFont(App.fonts.small)
  for _, m in ipairs(self.party) do
    if m.hp > 0 and m.lends then
      local words = {}
      for _, l in ipairs(LENDS) do
        if m.lends[l[1]] then words[#words + 1] = T(l[2]) .. " +" .. m.lends[l[1]] end
      end
      if #words > 0 then
        local w = App.fonts.small:getWidth("< " .. words[1] .. " >") + 10
        lg.setColor(0.02, 0.06, 0.12, 0.85)
        lg.rectangle("fill", m.pos[1] - w / 2, m.pos[2] + 8, w, 15, 4, 4)
        lg.setColor(1, 0.8, 0.4)
        lg.printf("< " .. words[1] .. " >", m.pos[1] - w / 2, m.pos[2] + 9, w, "center")
      end
    end
  end
end

-- How many times as large as its picture an enemy of w x h pixels usually is, beside others
local function usual(m, w, h) return M.box(w, h, small(m) and L.besideWalkers or L.spriteSize, w, h) / math.max(w, h) end

local function leftFirst(a, b) return a.at < b.at end

-- Line and size of several enemies, found anew only when the screen or one of their pictures is another one
local function crowd(self)
  local had = self.crowd or { pictures = {} }
  local same = had.w == View.w and had.h == View.h and had.n == #self.enemies
  for i, m in ipairs(self.enemies) do
    same = same and had.pictures[i] == (walker(m) or G.image(App.content, m.id) or false)
  end
  if same then return had.size end
  local all = {}
  for i, m in ipairs(self.enemies) do
    local sp, img = walker(m), G.image(App.content, m.id)
    local w, h = L.spriteSize, L.spriteSize
    if sp then
      w, h = sp.w / (sp.scale or 1) * L.walkerZoom, M.height(m)
    elseif img then
      w, h = img:getDimensions()
      local s = usual(m, w, h)
      w, h = w * s, h * s
    end
    all[i] = { at = middle(m), w = w, h = h, fixed = sp ~= nil }
    had.pictures[i] = sp or img or false
  end
  table.sort(all, leftFirst)
  self.enemyLine = self.enemyLine or {}
  self.crowd, had.w, had.h, had.n = had, View.w, View.h, #self.enemies
  had.size = M.crowd(all, self.enemyLine)
  return had.size
end

function M.layoutUnits(self)
  local alone, size = #self.enemies == 1, 1
  if alone then
    self.enemyLine = nil
  elseif #self.enemies > 0 then
    size = crowd(self)
  end
  -- the way from the middle of the party to the middle of the enemies
  local ax, ay = M.place(self, 3)
  local bx, by = enemyAt(self, 3)
  local far = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
  self.ahead = { (bx - ax) / far, (by - ay) / far }
  for _, row in ipairs({ self.party, self.rear or {} }) do
    for _, m in ipairs(row) do
      local x, y = M.place(self, m.place)
      local n = (m.forward or 0) * L.step.far - (m.rear and L.step.behind or 0)
      m.pos = { x + self.ahead[1] * n, y + self.ahead[2] * n }
    end
  end
  self.aside = 0
  for _, m in ipairs(self.enemies) do
    local at = middle(m)
    local x, y = enemyAt(self, at)
    local img = G.image(App.content, m.id)
    m.box, m.zoom = nil, nil
    if img and not walker(m) then
      local w, h, top = img:getWidth(), img:getHeight(), 44
      if alone then
        y = math.max(y, math.min(top + h, View.h * L.lowest)) -- nearer if it is tall
        local most = small(m) and L.besideWalkers or L.spriteSize
        m.box = M.box(w, h, most, 2 * (View.w - L.enemyLine.right + 40 - x), y - top)
      else
        local s, d = usual(m, w, h), View.density()
        -- made smaller, those shown larger than their picture keep whole px of the screen
        s = s > 1 and size < 1 and math.max(1, math.floor(s * size * d + 0.01) / d) or s * size
        m.box = s * math.max(w, h)
      end
      if m.boss then
        local cards, stacked = piece("cards")(#self.party) -- where they stand at the right it stays above them
        local down = math.min(View.h * L.boss.lowest, stacked and cards[1][2] - 6 or View.h)
        local k = m.box / math.max(w, h)
        m.zoom = M.bossZoom(w, h, k, 2 * (View.w - L.enemyLine.right + 40 - x), down - L.boss.top)
        y = math.max(y, math.min(L.boss.top + h * k * m.zoom, down))
        -- it grows away from the team, up to the turn order
        self.aside = Layout.clamp(View.w - L.enemyLine.right + 40 - w * k * m.zoom / 2 - x, 0, w * k * (m.zoom - 1) / 2)
        x = x + self.aside
      end
    end
    m.pos = { x, y }
    if alone then self.nearer = y - select(2, enemyAt(self, at)) end
  end
  if not alone then self.nearer = 0 end
end

-- Where one aims at m: a part of a large boss at its own place, everybody else where the figure stands; m can be an
-- empty place (Combat.places)
function M.stand(self, m)
  if m.over and not m.enemy then return M.place(self, Layout.clamp(m.place, 1, 5)) end
  if m.over then m = { enemy = true, place = Layout.clamp(m.place, 1, 5), main = m } end
  if not (m.enemy and (m.main or next(m.parts or NONE))) then return m.pos[1], m.pos[2] end
  local x, y = enemyAt(self, m.place)
  return x + (self.aside or 0), y + (self.nearer or 0)
end

-- What the chosen skill or item will reach: the places it covers and { [m] = true }, nil while no target is chosen
function M.aimed(self)
  local target = self.phase == "target" and self.targets[self.cursor]
  if not target then return nil end
  local what = not self.protecting and (self.item or self.skill)
  if not what then return { [target.place] = true }, { [Combat.body(target)] = true } end
  local who = {}
  for _, m in ipairs(Combat.whole(Combat.reach(target.enemy and self.enemies or self:row(target), what, target))) do
    who[m] = true
  end
  return Combat.covers(what, target), who
end

-- The parts of a giant m that lie on these places, as { { from, to, soft = }, ... } in px beside its middle before
-- m.zoom; nil: all of it, or it has no parts. The border of two parts is in the middle between them, as for a touch.
function M.hitParts(self, m, places)
  if not (places and m.enemy and next(m.parts or NONE)) then return nil end
  local out, last, all, k = {}, nil, true, m.zoom or 1
  local before -- where the part to the left stands
  for place = 1, 5 do
    if place == m.place or m.parts[place] then
      local x, hit = enemyAt(self, place), places[place] or false
      x = (x + (self.aside or 0) - m.pos[1]) / k -- it is drawn k times as large
      if hit and not last then
        last = { before and (before + x) / 2 or -math.huge, math.huge, soft = L.aim.soft / k }
        out[#out + 1] = last
      elseif not hit then
        if last then last[2] = (before + x) / 2 end
        last, all = nil, false
      end
      before = x
    end
  end
  return not all and out or nil
end

local function pulse(self) return 1 - L.aim.pulse * (0.5 - 0.5 * math.sin(self.t * L.aim.speed)) end

-- The places on the ground, the empty ones too
function M.drawAim(self, places)
  local A, c, on = L.aim, L.aim.color, self.targets[self.cursor].enemy
  for i = 1, 5 do
    if places[i] then
      local x, y = M.place(self, i)
      if on then
        x, y = enemyAt(self, i)
        x, y = x + self.aside, y + self.nearer
      end
      for k = 3, 1, -1 do -- softer towards the edge
        lg.setColor(c[1], c[2], c[3], A.ground * pulse(self) / 1.5)
        lg.ellipse("fill", x, y, A.place[1] * (0.55 + 0.15 * k), A.place[2] * (0.55 + 0.15 * k))
      end
      lg.setColor(c[1], c[2], c[3], 0.8 * pulse(self))
      lg.ellipse("line", x, y, A.place[1], A.place[2])
    end
  end
end

-- alpha: how much of it shows over what was drawn before, usually all
function M.drawBackdrop(self, alpha)
  local W, H = View.w, View.h
  alpha = alpha or 1
  local picture = self.background and App.content.battlefield and App.content.battlefield(self.background)
  if picture then -- fills the screen; what is too much goes at the sides or above
    local s = math.max(W / picture.w, H / picture.h, L.backdropZoom)
    lg.setColor(1, 1, 1, alpha)
    -- without the things in front: the party stands there
    return G.battlefield(picture, (W - picture.w * s) / 2, H - picture.h * s, s, self.t * 60)
  end
  if alpha < 0.5 then return end
  local horizon = H * 0.36
  for i = 0, 23 do
    local k = i / 23
    lg.setColor(0.03 + 0.05 * k, 0.10 + 0.14 * k, 0.22 + 0.22 * k)
    lg.rectangle("fill", 0, i * horizon / 24, W, horizon / 24 + 1)
  end
  -- data-grid floor in perspective
  lg.setColor(0.04, 0.16, 0.26)
  lg.rectangle("fill", 0, horizon, W, H - horizon)
  lg.setColor(0.3, 0.8, 1, 0.22)
  for i = 0, 12 do
    local k = (i / 12) ^ 2
    local y = horizon + k * (H - horizon)
    lg.line(0, y, W, y)
  end
  for i = -12, 12 do
    lg.line(W / 2 + i * 14, horizon, W / 2 + i * 90, H)
  end
  -- columns of light
  for i = 0, 7 do
    local x = (i * 97 + 30) % W
    lg.setColor(0.4, 0.85, 1, 0.05 + 0.03 * math.sin(self.t * 1.5 + i))
    lg.rectangle("fill", x, 0, 10 + (i % 3) * 6, horizon)
  end
end

local HERE = { 0, 0 }
local function sprites(sp, pose, ticks, a, at)
  for i = 1, #at, 2 do
    G.fieldSprite(sp, pose, ticks, at[i] / L.walkerZoom, at[i + 1] / L.walkerZoom, a, nil, true)
  end
end

-- The walking sprite sp of m at x, y, a: how strong; color: only its shape, filled with that, once for each of at =
-- { dx, dy, dx, dy, ... }, so far beside x, y
local function walking(sp, pose, t, x, y, color, a, at)
  lg.push()
  lg.translate(x, y)
  lg.scale(L.walkerZoom)
  if color then
    G.filled(color, sprites, sp, pose, t * 60, a, at or HERE)
  else
    G.fieldSprite(sp, pose, t * 60, 0, 0, a)
  end
  lg.pop()
end

-- draw(content, id, x, y, ...) for the battle sprite of m, a single boss larger than the box says
local function figure(m, x, y, draw, ...)
  if (m.zoom or 1) == 1 then return draw(App.content, m.id, x, y, ...) end
  lg.push()
  lg.translate(x, y)
  lg.scale(m.zoom)
  draw(App.content, m.id, 0, 0, ...)
  lg.pop()
end

-- m in one colour, a: how strong; at: as above; parts: only these of a giant, see M.hitParts
local function shape(self, m, sp, pose, size, acts, x, y, color, a, at, parts)
  if sp then return walking(sp, pose, self.t, math.floor(x), math.floor(y), color, a, at) end
  local flip = not m.enemy and not (acts and acts[3])
  if not parts then return figure(m, x, y, G.shape, size, color, flip, acts, a, at) end
  for _, p in ipairs(parts) do
    figure(m, x, y, G.shape, size, color, flip, acts, a, at, p)
  end
end

-- Where the shapes of the light around a target lie: eight in each distance
local light
local function lightAt(far)
  if light and light.far == far then return light end
  light = { far = far }
  for _, r in ipairs(far) do
    for i = 0, 7 do
      light[#light + 1] = r * math.cos(i * math.pi / 4)
      light[#light + 1] = r * math.sin(i * math.pi / 4)
    end
  end
  return light
end

local WHITE = { 1, 1, 1 }
function M.drawMon(self, m)
  local x, y = m.pos[1], m.pos[2]
  local white = 0
  if self.opening and m.enemy then
    local there
    there, white = self.opening:look(m)
    if not there then return end
  elseif m.enemy then
    white = self:whiteOf(m)
  end
  if self.lunge and self.lunge.who == m then
    local n = math.sin(self.lunge.t / 0.3 * math.pi) * (m.enemy and -22 or 22)
    x, y = x + self.ahead[1] * n, y + self.ahead[2] * n
  end
  for _, f in ipairs(self.fx) do
    if f.who == m and f.hit and f.t < 0.3 then x = x + math.sin(self.t * 60) * 3 end
  end
  local sp, alpha = walker(m), m.hp > 0 and 1 or 0.2
  if not (sp and sp.below or next(m.parts or NONE)) then
    lg.setColor(0, 0, 0, 0.4)
    lg.ellipse("fill", x, y, 26 * (m.zoom or 1), 7 * (m.zoom or 1))
  end
  if self.actor == m and (self.phase == "command" or self.phase == "target") then
    lg.setColor(0.4, 1, 0.7, 0.5 + 0.3 * math.sin(self.t * 6))
    lg.ellipse("line", x, y, 30, 9)
  end
  local pose, size = direction(m) + (m.walks and 8 or 0), m.box or L.spriteSize
  local acts, flip = not sp and self:pose(m) or nil, not m.enemy
  if flip and acts and G.live(App.content, m.id) then -- it can be seen from behind
    acts[3], flip = true, false
  end
  local A, glow = L.aim, self.hits and self.hits[m] and pulse(self)
  local parts = glow and M.hitParts(self, m, self.aims)
  if parts then glow = glow * A.part end
  if glow then shape(self, m, sp, pose, size, acts, x, y, A.color, A.edge * glow, lightAt(A.around), parts) end
  if sp then
    walking(sp, pose, self.t, math.floor(x), math.floor(y), nil, alpha)
  else
    figure(m, x, y, G.digimon, size, flip, alpha, acts)
  end
  if glow then shape(self, m, sp, pose, size, acts, x, y, A.color, A.body * glow, nil, parts) end
  if white > 0 then shape(self, m, sp, pose, size, acts, x, y, WHITE, white) end
  local condition = m.hp > 0 and self:condition(m)
  if condition then
    lg.setFont(App.fonts.tiny)
    lg.setColor(0.85, 0.65, 1)
    lg.printf(condition, x - 40, y + 4, 80, "center")
  end
  if m.guarding then
    lg.setColor(0.5, 0.8, 1, 0.35)
    lg.circle("line", x, y - M.height(m) / 2, 38)
  end
end

local function smallKey(_, _, _, part) return tostring(piece("small")) .. part end

function M.drawEnemyHp(self)
  local w = L.enemyHpWidth
  local alone = #self.enemies == 1
  local function above(m)
    if Gauge.shown(m, "hp") <= 0 then return end
    local x, y = m.pos[1] - w / 2, math.max(8, m.pos[2] - M.height(m) - 10)
    local bar = piece("small")
    Stills.draw(m, smallKey, x - 14, y - 8, w + 28, 22, bar, x, y, w, Gauge.share(m, "hp"))
  end
  for _, e in ipairs(alone and NONE or self.enemies) do
    above(e)
  end
  for _, m in ipairs(self.rear or NONE) do -- they have no cards
    above(m)
  end
  if alone then
    local e = self.enemies[1]
    local _, y = anchor(L.enemyBar)
    local x = math.min(e.pos[1] - L.enemyBar.width / 2, View.w - 60 - L.enemyBar.width)
    piece("enemy")(e, x, y, L.enemyBar.width)
  end
end

-- The button A for a finger, always in one place
function M.thumb()
  local a = L.touch.a
  return View.w - a.x, View.h - a.y, a.r, true
end

function M.fast() return L.touch.fast end

-- Where the sign for fast forward of width w stands at the top: in the middle, but not over the message
function M.fastSign(w) return math.max(math.floor((View.w - w) / 2), L.message.offset[1] + L.message.width + 4) end

-- The cross of directions and the button B; among the commands the wheel is the cross
function M.pads(self)
  if self.phase == "command" or self.phase == "relief" then return end -- there one touches the plates
  local x, y = anchor(L.wheel)
  local c, b = L.touch.cross, L.touch.b
  return { x = x, y = y, r = c.r, shown = c.shown }, { x = View.w - b.x, y = View.h - b.y, r = b.r, shown = b.shown }
end

function M.drawWheel(self)
  -- for a finger the cross is there on the other pages
  if Input.device ~= "touch" or not CHOOSING[self.phase] or self.phase == "command" then
    local cx, cy = anchor(L.wheel)
    piece("wheel").draw(cx, cy, around(), self.choice, self.phase == "command", self.t)
  end
  for _, b in ipairs(more(self)) do
    local c, pad = self:cannot(b.id) and 0.5 or 1, L.wheel.small.pad[1]
    piece("frame")(b.x, b.y, b.w, b.h)
    local word, f = Layout.fit(T(b.label), b.w - 2 * pad - b.signs, App.fonts.small, App.fonts.tiny)
    lg.setFont(f)
    lg.setColor(1, 1, 1, c)
    lg.print(
      word,
      b.x + pad + b.signs + (b.w - 2 * pad - b.signs - f:getWidth(word)) / 2,
      b.y + (b.h - f:getHeight()) / 2
    )
    if b.sign then
      lg.setFont(b.signFont)
      lg.setColor(1, 0.86, 0.36, c)
      lg.print(b.sign, b.x + pad, b.y + (b.h - b.signFont:getHeight()) / 2)
    end
  end
end

-- The lower left corner of a list and its width. Where the cards are stacked at the right (M.drawParty), it stays to the
-- left of them.
local function listAt(self)
  local S, x, y = L.skills, anchor(L.skills)
  local wide = S.width + (Input.touchMode and S.larger[1] or 0)
  local cards, stacked = piece("cards")(#self.party)
  if stacked then
    for _, r in ipairs(cards) do
      x = math.min(x, r[1] - 6 - wide)
    end
  end
  local wheel, up = anchor(L.wheel)
  -- for a finger it stands over the cross where there is no room beside it
  if Input.device == "touch" and x < wheel + L.touch.cross.shown then y = up - L.touch.cross.shown - 6 end
  return math.max(4, x), y, wide
end

-- Place and width of the list of skills, height of a row and of all, and where the first row begins
function M.skillBox(self)
  local S = L.skills
  local x, y, wide = listAt(self)
  local n, more = #self:skillList(), 2 * S.pad[2] + S.head
  local row = Input.touchMode and Layout.clamp(math.floor((y - 6 - more) / math.max(1, n)), S.row, S.touch) or S.row
  return x, y - n * row - more, wide, row, n * row + more, y - n * row - S.pad[2]
end

function M.drawBag(self)
  local S = L.skills
  local x, y, wide = listAt(self)
  local px, py = S.pad[1], S.pad[2]
  local h = math.min(#self.bag.rows, 8, math.floor((y - 6 - 2 * py) / List.row())) * List.row() + 2 * py
  piece("frame")(x, y - h, wide, h)
  self.bag:draw(x + px, y - h + py, wide - 2 * px - 5, h - 2 * py, true) -- 5: for the bar at the right
end

function M.drawSkills(self)
  local S, x, y, w, row, h, top = L.skills, M.skillBox(self)
  local tiny = App.fonts.tiny
  piece("frame")(x, y, w, h)
  lg.setFont(tiny)
  lg.setColor(Skin.colours.note)
  lg.printf(T("digimon.effect"), x, top - 2 - tiny:getHeight(), w - 8 - S.mp, "right")
  lg.printf(T("stat.sp"), x, top - 2 - tiny:getHeight(), w - 8, "right")
  local side = S.range + (Input.touchMode and S.larger[2] or 0)
  for i, s in ipairs(self:skillList()) do
    local yy = top + (i - 1) * row
    if i == self.cursor then piece("chosen")(x + S.pad[1], yy, w - 2 * S.pad[1], row) end
    local able = self:usable(s)
    local c = able and { 1, 1, 1 } or { 0.55, 0.6, 0.65 }
    local up = (row - S.row) / 2
    Badges.element(s.element, x + 10, yy + math.floor((row - 14) / 2), able and 1 or 0.5)
    local name, font = Layout.fit(s.name, w - 37 - side, App.fonts.small, tiny)
    G.text(name, x + 29, Layout.middle(yy, row, font), c, font)
    Skin.range(s, x + w - 2 - side, yy + math.floor((row - 6) / 2), true)
    lg.setFont(tiny)
    lg.setColor(c)
    lg.printf(Combat.power(s) or "-", x, yy + 3 + up, w - 8 - S.mp, "right")
    lg.printf(Combat.cost(self.actor, s), x, yy + 3 + up, w - 8, "right")
  end
end

-- All that the look of a card depends on
local function cardKey(m, r, active)
  if G.waits(App.content, m.id) then return nil end
  return ("%s %s %s %s %s %s %s %s %s %s"):format(
    tostring(piece("card")),
    m.name,
    m.id,
    T("lv", m.level),
    m.hp,
    tostring(m.sp),
    Gauge.share(m, "hp"),
    Gauge.share(m, "sp"),
    tostring(active),
    r[3]
  )
end
local CARDS, LIGHT = {}, 14 -- the slot of each; px around a card for its light
for i = 1, 5 do
  CARDS[i] = "card" .. i
end
function M.drawParty(self)
  local cards, card = piece("cards")(#self.party), piece("card")
  for i, m in ipairs(self.party) do
    local r, active = cards[i], self.actor == m and (self.phase == "command" or self.phase == "target")
    local x, y, w, h = r[1] - LIGHT, r[2] - LIGHT, r[3] + 2 * LIGHT, r[4] + 2 * LIGHT
    Stills.draw(CARDS[i] or "card" .. i, cardKey, x, y, w, h, card, m, r, active)
  end
end

local names = {}
local function railKey(order)
  for i, m in ipairs(order) do
    if G.waits(App.content, m.id) then return nil end
    names[i] = m.id .. (m.enemy and "-" or "+")
  end
  return ("%s %s %s"):format(tostring(piece("rail")), T("battle.turn"), table.concat(names, " ", 1, #order))
end

function M.drawRail(self)
  local R = L.turnRail
  local count = View.w < 560 and R.count - 1 or R.count
  -- on a phone the cards at the right need the room
  if View.h < 340 and select(2, piece("cards")(#self.party)) then
    count = R.count - 2
  elseif Input.device == "touch" then -- the button A is below
    count = math.min(count, R.count - 1)
  end
  local order = self:turnOrder(count)
  if self.actor and self.actor.hp > 0 and (CHOOSING[self.phase] or self.phase == "enemy") then
    table.insert(order, 1, self.actor)
    order[count + 1] = nil
  end
  local rail, room = piece("rail"), piece("railRoom")
  local w, h = room(#order)
  Stills.draw("rail", railKey, View.w - w, 0, w, h, rail, order)
end

-- The sign at who is aimed at
function M.drawTarget(self)
  local m = self.targets[self.cursor]
  if not m then return end
  local mx, my = M.stand(self, m)
  local body = Combat.body(m.over or m)
  local word = T("battle.target")
  local x, y = messageAt(self)
  -- it stands below the message
  local under = self.message and mx - App.fonts.small:getWidth(word) / 2 - 5 < x + L.message.width
  local part -- of a large one: the middle of what is seen of it at this place
  if body.enemy and next(body.parts or {}) then
    local k = body.zoom or 1
    local dx, up = G.partOf(App.content, body.id, body.box or L.spriteSize, (mx - body.pos[1]) / k)
    part = { body.pos[1] + dx * k, body.pos[2] - up * k }
  end
  local cards, stacked = piece("cards")(#self.party) -- the word keeps clear of the cards where they stand at the right
  local side = m.enemy and self.enemies or self.party
  piece("target")(mx, my, M.height(body), word, self.t, {
    top = math.max(#self.enemies == 1 and 50 or 16, under and y + 43 or 0),
    right = stacked and my + 30 > cards[1][2] and cards[1][1] or nil,
    crowd = #side > 1,
    part = part,
  })
end

-- Who is drawn first: the enemies, since a large boss can reach down to the team, then by how far down they stand
function M.behind(a, b)
  if (a.enemy or false) ~= (b.enemy or false) then return a.enemy or false end
  return a.pos[2] < b.pos[2]
end

-- What the first battle would have to make, see src/ui/battle/early.lua
function M.prepare()
  Skin.dress()
  local wheel = piece("wheel")
  if wheel and wheel.prepare then wheel.prepare(around()) end
end

-- What is seen after the opening, drawn during it where nobody sees it, one part in every fourth picture: its letters and
-- pictures are made then, and not all in the first picture after it.
local LATER, nowhere = { "drawEnemyHp", "drawWheel", "drawParty", "drawRail" }, nil
local function rehearse(self)
  local frame = (self.rehearsed or 0) + 1
  local n = frame / 4 -- not in the first picture, which has enough to do
  self.rehearsed = frame
  if not LATER[n] then return end
  nowhere = nowhere or lg.newCanvas(1, 1)
  lg.push("all")
  lg.setCanvas(nowhere)
  M[LATER[n]](self)
  lg.pop()
end

-- The end of a won battle: until all else is gone the battle is still drawn below its own background
M.news = true -- tells on the map who can digivolve since the battle
function M.results(gain) return Summary.new(gain) end

local shown
local function backdrop(alpha) M.drawBackdrop(shown, alpha) end
function M.drawSummary(self)
  local pages = self.pages
  if pages.t < L.summary.out then
    self.pages = nil
    M.draw(self)
    self.pages = pages
  end
  shown = self
  Summary.draw(pages, backdrop)
end

function M.draw(self)
  Skin.dress() -- the colours of the game that runs
  if self.pages then return M.drawSummary(self) end
  M.layoutUnits(self)
  M.drawBackdrop(self)
  if self.phase == "cast" then
    lg.setColor(0, 0, 0, self.cast:dark())
    lg.rectangle("fill", 0, 0, View.w, View.h)
  end
  -- draw back to front by y
  local all = self.standing or {}
  self.standing = all
  for i = #all, 1, -1 do
    all[i] = nil
  end
  for _, m in ipairs(self.units) do
    if not m.main then all[#all + 1] = m end
  end
  if (self.tamer or 0) > 0 then
    local x, y = M.place(self, 3)
    self.tamerUnit = self.tamerUnit or { tamer = true, pos = {} }
    local pos = self.tamerUnit.pos
    pos[1], pos[2] = math.max(L.tamer.minX, x + L.tamer.at[1]), y + L.tamer.at[2]
    all[#all + 1] = self.tamerUnit
  end
  table.sort(all, M.behind)
  if self.phase == "move" then M.drawPlaces(self) end
  local aimed
  aimed, self.hits = M.aimed(self)
  self.aims = aimed
  if aimed then M.drawAim(self, aimed) end
  for _, m in ipairs(all) do
    if self.opening and m.enemy then -- the opening draws them
    elseif m.tamer then
      M.drawTamer(self, m.pos[1], m.pos[2])
    else
      M.drawMon(self, m)
    end
  end
  if self.opening then
    rehearse(self)
    self.opening:scan(0, 0, View.w, View.h, function(which)
      for _, m in ipairs(all) do
        if m.enemy and (not which or which(m)) then M.drawMon(self, m) end
      end
    end, function(m)
      local h = M.height(m)
      return m.pos[1], m.pos[2] - h / 2, math.max(26, h * 0.6)
    end, 1)
    return self.opening:words(
      0,
      0,
      View.w,
      View.h,
      Lang.code == "en" and Scan.words(self.fixed, math.min(View.w, View.h * 4 / 3)) or nil
    )
  end
  if self.phase == "cast" then
    local places = {}
    for i, m in ipairs(self.castPlace and { self.castPlace } or self.castOn) do
      local x, y = M.stand(self, m)
      if not self.castPlace then
        x, y = m.pos[1], m.pos[2]
      end
      places[i] = { x, y - M.height(Combat.body(m)) / 2 }
    end
    table.sort(places, function(a, b) return a[1] < b[1] end)
    self.cast:draw(places, L.fxZoom, { 0, 0, View.w, View.h })
  end
  M.drawEnemyHp(self)
  if self.phase == "move" then M.drawSupport(self) end
  lg.setFont(App.fonts.big)
  for _, f in ipairs(self.fx) do
    local m = f.who
    local yy = m.pos[2] - M.height(m) * 0.7 - f.t * 30
    lg.setColor(0, 0, 0, 1 - f.t)
    lg.print(f.text, m.pos[1] - 9, yy + 1)
    lg.setColor(f.heal and { 0.5, 1, 0.6, 1 - f.t } or f.crit and { 1, 0.85, 0.2, 1 - f.t } or { 1, 1, 1, 1 - f.t })
    lg.print(f.text, m.pos[1] - 10, yy)
  end
  -- message banner
  local said = self.phase == "relief" and Change.words(self) or self.message
  if said then
    local x, y = messageAt(self)
    if self.results and #self.results > 0 then
      local w = 0
      for i, l in ipairs(self.results) do
        w = math.max(
          w,
          App.fonts.small:getWidth(l) + (self.results.items and Icons.item(self.results.items[i]) and 38 or 20)
        )
      end
      piece("frame")(x + 10, y + 25, w + 2, #self.results * 14 + 7)
    end
    piece("banner")(said, x, y, L.message.width)
    if self.results then
      for i, l in ipairs(self.results) do
        local icon = self.results.items and Icons.item(self.results.items[i])
        if icon then Icons.draw(icon, x + 20, y + 13 + i * 14, 14) end
        G.text(l, x + (icon and 38 or 20), y + 14 + i * 14, { 0.6, 1, 0.7 }, App.fonts.small)
      end
    end
  end
  if self.phase == "relief" then
    Change.draw(self, piece)
  else
    M.drawWheel(self)
    M.drawParty(self)
  end
  if self.phase == "target" then M.drawTarget(self) end
  if self.phase == "skills" then
    M.drawSkills(self)
  elseif self.phase == "bag" then
    M.drawBag(self)
  end
  M.drawRail(self)
end

return M
