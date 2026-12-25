-- The credits, on screens of 256 x 192 as large as whole px of the window allow. What they show: game.credits, see
-- data/games/<id>/game.lua. Digimon World DS (0x020C8E7C): a page fades in, stays and fades out, the last one stays
-- until a button is pressed. Dawn and Dusk (0x020E63E4): the player and the own Digimon walk past, one page beside
-- every nine of them; who is touched cheers and tells the name. The upper screen has the title, shown beside or above
-- the other one.
-- Ours: the second button goes to the last page.
local View = require("src.core.view")
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Sound = require("src.sound")
local G = require("src.gfx")
local RomText = require("src.ui.romtext")
local St = require("src.state")
local Num = require("src.num")
local lg = love and love.graphics
local C = {}
C.__index = C
local W, H, LINE = 256, 192, 16

-- done() is called when the player goes on after the last page.
function C.new(done)
  local def = App.content.game.credits
  local self =
    setmetatable({ def = def, done = done, page = 1, ticks = 0, clock = 0, late = 0, light = 0, texts = {} }, C)
  if def.parade then self:marchers() end
  return self
end

function C.has()
  local c = App.content
  return c.game.credits ~= nil and c.message ~= nil and c.battleParts ~= nil
end

function C:enter()
  Input.padVisible = false
  self.tune = Sound.playing()
  Sound.music(self.def.tune)
end

function C:quiet() return true end

-- Everyone who walks: the player first, then the Digimon that are with him or on the farms
function C:marchers()
  local content, P = App.content, self.def.parade
  self.first = {
    sprite = St.hero(App.state, content) == content.game.maps.hero.girl and P.girl or P.boy,
    walk = P.lead.walk,
    cheer = P.lead.cheer,
  }
  self.others = {}
  for _, list in ipairs({ App.state.party, App.state.reserve, App.state.farm or {} }) do
    for _, m in ipairs(list) do
      if #self.others < P.most then
        self.others[#self.others + 1] = {
          sprite = content.species[m.id].walker,
          walk = m.egg and 0 or P.walk,
          cheer = m.egg and 0 or P.cheer,
          name = m.name,
        }
      end
    end
  end
  self.next = 0
  self:line()
end

-- The nine of this page
function C:line()
  self.row = { self.first }
  for i = 2, self.def.parade.count do
    self.row[i] = self.others[self.next % #self.others + 1]
    self.next = self.next + 1
  end
  self.cheers = nil
end

function C:last() return self.page == #self.def.pages end

-- How far page and marchers have come from the right edge, in px
function C:x(i) return W + (i - 1) * self.def.parade.apart - self.ticks end

function C:turn()
  self.page, self.ticks = self.page + 1, 0
  if self.row then self:line() end
end

function C:tick()
  self.clock = self.clock + 1
  if self.gone then
    self.light = self.light - 1 / self.def.dark
    if self.light <= 0 and not self.closed then
      self.closed = true
      Sound.music(self.tune)
      Scenes.pop()
      if self.done then self.done() end
    end
    return
  end
  self.light = math.min(1, self.light + 1 / self.def.dark)
  if self.light < 1 then return end
  self.ticks = self.ticks + 1
  local d = self.def
  if self.row then
    if self:last() and self:x(1) == 0 then Sound.effect(d.parade.fin) end
    if self:x(#self.row) < -32 then
      if self:last() then
        self.over = true
      else
        self:turn()
      end
    end
    if self.cheers then
      self.cheers.ticks = self.cheers.ticks + 1
      if self.cheers.ticks > d.parade.cheering then self.cheers = nil end
    end
  elseif self:last() then
    self.over = self.ticks >= d.fade
  elseif self.ticks >= 2 * d.fade + d.stay + d.pause then
    self:turn()
  end
end

function C:update(dt)
  self.late = math.min(self.late + dt * 60, 10)
  while self.late >= 1 and not self.closed do
    self.late = self.late - 1
    self:tick()
  end
end

function C:pressed(a, isRepeat)
  if isRepeat or self.gone then return end
  if self.over and (a == "primary" or a == "secondary") then
    self.gone = true
  elseif a == "secondary" and not self:last() then
    self.page = #self.def.pages - 1
    self:turn()
  end
end

-- How strong the page is, 0 to 1 (World DS)
function C:strength()
  local d, t = self.def, self.ticks
  if t <= d.fade or self:last() then return math.min(1, t / d.fade) end
  return Num.clamp(1 - (t - d.fade - d.stay) / d.fade, 0, 1)
end

local function font() return App.content.battleParts.font("font00") end

-- A page as { x, y, words } from its upper left corner: lines in the middle, names in columns below each other
function C:text(id)
  if self.texts[id] then return self.texts[id] end
  local f, out, y, columns = font(), {}, 0, {}
  for l in ((App.content.message(self.def.file, id) or "") .. "\n"):gmatch("(.-)\n") do
    l = l:gsub("^%s+", ""):gsub("%s+$", "")
    local a, b = l:match("^(.-)%s%s+(.+)$")
    if a then
      columns[#columns + 1] = { y, a, b }
    elseif l ~= "" then
      out[#out + 1] = { math.floor((W - RomText.width(f, l)) / 2), y, l }
    end
    y = y + LINE
  end
  local wide, both = 0, 0
  for _, c in ipairs(columns) do
    wide = math.max(wide, RomText.width(f, c[2]))
  end
  for _, c in ipairs(columns) do
    both = math.max(both, wide + 16 + RomText.width(f, c[3]))
  end
  for _, c in ipairs(columns) do
    local x = math.max(2, math.floor((W - both) / 2))
    out[#out + 1] = { x, c[1], c[2] }
    out[#out + 1] = { x + wide + 16, c[1], c[3] }
  end
  self.texts[id] = out
  return out
end

function C:words(x, y)
  for _, w in ipairs(self:text(self.def.pages[self.page])) do
    RomText.print(font(), w[3], x + w[1], y + w[2], self.def.letters)
  end
end

local function picture(p, y)
  local image = p and App.content.battleParts.panel(p)
  if image then
    lg.setColor(1, 1, 1)
    lg.draw(G.picture(image), 0, y or 0)
  end
end

-- One screen after the other, on canvases of their own
local SCREENS = {}
function SCREENS.title(self) picture(self.def.title) end
function SCREENS.parade(self)
  local P = self.def.parade
  picture(self.def.back)
  local x = math.max(-W, self:x(1))
  if self:last() then x = math.max(0, x) end
  self:words(x, P.text)
  for i, m in ipairs(self.row) do
    local sp, cheer = m.sprite and App.content.fieldSprite(m.sprite), self.cheers and self.cheers.i == i
    if sp then
      G.fieldSprite(sp, cheer and m.cheer or m.walk, cheer and self.cheers.ticks or self.ticks, self:x(i), P.feet)
    end
  end
  local m = self.cheers and self.row[self.cheers.i]
  if m and m.name then
    local w = RomText.width(font(), m.name)
    RomText.print(
      font(),
      m.name,
      math.max(2, math.min(W - w - 2, self:x(self.cheers.i) - w / 2)),
      P.name,
      self.def.letters
    )
  end
end

-- The words of a page fade as one picture
local function sheet(self)
  self.sheet = self.sheet or lg.newCanvas(W, H, { dpiscale = 1 })
  lg.setCanvas(self.sheet)
  lg.clear(0, 0, 0, 0)
  self:words(0, self.def.text)
end

function SCREENS.pages(self)
  local at = math.floor(self.clock * 0.25) % H -- the pattern begins again after one screen
  picture(self.def.ground, at)
  picture(self.def.ground, at - H)
  picture(self.def.back)
  local s = self:strength()
  lg.setBlendMode("alpha", "premultiplied")
  lg.setColor(s, s, s, s)
  lg.draw(self.sheet)
  lg.setBlendMode("alpha")
end

-- Where the screens stand: { name, x, y } each, px of the view for one of theirs
function C:places()
  local d = View.density()
  local function zoom(cols, rows)
    return math.max(1, math.floor(math.min(View.w / (W * cols), View.h / (H * rows)) * d + 0.001)) / d
  end
  if not self.row then
    local k = zoom(1, 1)
    return { { "pages", (View.w - W * k) / 2, (View.h - H * k) / 2 } }, k
  end
  local wide, high = zoom(2, 1), zoom(1, 2)
  if high > wide then
    local x, y = (View.w - W * high) / 2, (View.h - 2 * H * high) / 2
    return { { "title", x, y }, { "parade", x, y + H * high } }, high
  end
  local x, y = (View.w - 2 * W * wide) / 2, (View.h - H * wide) / 2
  return { { "title", x, y }, { "parade", x + W * wide, y } }, wide
end

function C:pointer(x, y)
  if self.over then return self:pressed("primary") end
  if not self.row then return end
  local list, k = self:places()
  local px, py = (x - list[2][2]) / k, (y - list[2][3]) / k
  for i, m in ipairs(self.row) do
    if
      m.sprite
      and math.abs(px - self:x(i)) <= 16
      and py > self.def.parade.feet - 40
      and py < self.def.parade.feet + 6
    then
      self.cheers = { i = i, ticks = 0 }
    end
  end
end

-- Draws the screens, see Scenes.prepare
function C:prepare()
  self.canvas = self.canvas or {}
  lg.push("all")
  for i, s in ipairs((self:places())) do
    lg.reset()
    if not self.canvas[i] then
      self.canvas[i] = lg.newCanvas(W, H, { dpiscale = 1 })
      self.canvas[i]:setFilter("nearest", "nearest")
    end
    if s[1] == "pages" then sheet(self) end
    lg.setCanvas(self.canvas[i])
    lg.clear(0, 0, 0, 1)
    SCREENS[s[1]](self)
  end
  lg.pop()
  self.ready = true
end

function C:draw()
  if not self.ready then self:prepare() end
  self.ready = false
  lg.setColor(0, 0, 0)
  lg.rectangle("fill", 0, 0, View.w, View.h)
  local list, k = self:places()
  for i, s in ipairs(list) do
    lg.setColor(1, 1, 1, math.max(0, self.light))
    lg.draw(self.canvas[i], s[2], s[3], 0, k)
  end
  lg.setColor(1, 1, 1)
end

return C
