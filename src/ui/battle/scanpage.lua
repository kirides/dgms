-- How a battle of Digimon Story: Lost Evolution begins (followed in a recording of the original): a patch of code grows
-- over the map until all is white, "Encount DIGIMON!" spins in while a sight finds the enemies, and one page
-- "Scanning" lists all of them with their scan data. Does what src/ui/battle/opening.lua does, with other times and
-- pictures; game.classic.scan names those, `page` the times in seconds.
local View = require("src.core.view")
local App = require("src.app")
local Fonts = require("src.fonts")
local G = require("src.gfx")
local T = require("src.lang").text
local Scan = require("src.ui.battle.scan")
local Layout = require("src.ui.layout")
local Opening = require("src.ui.battle.opening")
local lg = love and love.graphics

local O = setmetatable({}, { __index = Opening })
O.__index = O
local ROWS = 5 -- of the list

local function clamp(v) return v < 0 and 0 or v > 1 and 1 or v end

function O.new(enemies, percent, both, warning, page)
  local o = setmetatable(Opening.new(enemies, percent, both, warning), O)
  local at = { flash = page.still }
  at.white = at.flash + page.grow
  at.battle = at.white + page.white
  at.tune, at.sight = at.battle, at.battle + page.clear
  at.land = at.sight + page.spin
  at.leave = at.land + page.stand
  at.frame = at.leave + page.leave
  at.found = at.frame + page.roll
  at.close = at.found + page.shown
  -- the panels of the upper screen are there with the page, their cards do not fall
  at.scan, at.cards, at.over = at.frame, at.frame, at.close
  o.at, o.both, o.lies, o.speed = at, both, true, page
  o.cues = {
    { at.flash, "flash" },
    { at.battle, "words" },
    { at.sight, "scan" },
    { at.frame, "open" },
    { at.found, "found" },
    { at.close, "close" },
  }
  return o
end

function O:update(dt, hear)
  if self.t < self.at.frame and self.t + dt >= self.at.frame then self:find() end
  return Opening.update(self, dt, hear)
end

function O:now() return self.list[1], 1, 0 end -- the view stays over the first one
function O:aim() return self.list[1] end
function O:look() return true, 0 end

function O:whiteness()
  local t, at = self.t, self.at
  if t < at.battle then return clamp((t - at.flash) / (at.white - at.flash)) end
  return 1 - clamp((t - at.battle) / (at.sight - at.battle))
end

-- The patch of code: rows of two pixels of the DS with ragged ends
local function code(image, far, t)
  local k = math.max(1, math.floor(View.h / 192 + 0.5))
  local cx, cy, r = View.w / 2, View.h / 2, far * math.sqrt(View.w ^ 2 + View.h ^ 2) * 0.62
  local iw, ih, up = image:getWidth(), image:getHeight(), math.floor(t * 40) * k
  local quad = lg.newQuad(0, 0, 1, 1, iw, ih)
  for y = math.floor((cy - r) / (2 * k)) * 2 * k, cy + r, 2 * k do
    local inside = r * r - (y - cy) ^ 2
    if inside > 0 and y > -2 * k and y < View.h then
      local n = math.floor(y / (2 * k))
      local half = math.sqrt(inside) + 14 * k * (math.sin(n * 12.9898 + math.floor(t * 20)) * 43758.5453 % 1)
      local x, w = math.floor((cx - half) / k) * k, math.floor(2 * half / k) * k
      lg.setColor(0.5, 0.5, 0.89, 0.95)
      lg.rectangle("fill", x, y, w, 2 * k)
      quad:setViewport(x / k, (y + up) / k, w / k, 2, iw, ih)
      lg.setColor(1, 1, 1)
      lg.draw(image, quad, x, y, 0, k)
    end
  end
end

function O:flash()
  local a, at = self:whiteness(), self.at
  if self:onMap() and self.t > at.flash then
    local c = App.content
    local p = c.battleParts and c.battleParts.panel(c.game.classic.scan.code)
    if p then
      local image = G.picture(p)
      image:setFilter("nearest", "nearest")
      image:setWrap("repeat", "repeat")
      code(image, clamp((self.t - at.flash) / (at.white - at.flash) * 1.15), self.t)
      image:setWrap("clamp", "clamp")
    end
  end
  if a > 0 then
    lg.setColor(1, 1, 1, self:onMap() and a ^ 1.6 or a)
    lg.rectangle("fill", 0, 0, View.w, View.h)
  end
end

-- They come spinning out of the depth, stand, and the screen they are on turns white (on one screen they fade)
function O:words(x, y, w, h, own, wide)
  local t, at = self.t, self.at
  local come, go = clamp((t - at.sight) / (at.land - at.sight)), clamp((t - at.leave) / (at.frame - at.leave))
  if t >= at.sight and t < at.frame then
    if not own then return Opening.words(self, x, y, w, h, own, wide) end
    View.scissor(x, y, w, h)
    lg.push()
    lg.translate(x + w / 2, y + h / 2)
    lg.rotate((1 - come) * self.speed.turns * 2 * math.pi)
    lg.scale(math.max(0.01, come))
    lg.setColor(1, 1, 1, self.both and 1 or 1 - go)
    own()
    lg.pop()
    View.scissor()
  end
  local white = t < at.frame and go or 1 - clamp((t - at.frame) / self.speed.clear)
  if self.both and white > 0 then
    lg.setColor(1, 1, 1, white)
    lg.rectangle("fill", x, y, w, h)
  end
end

function O:scan(x, y, w, h, enemies, middle, _, write)
  local t, at = self.t, self.at
  enemies()
  if not Scan.ready() or t < at.sight then return end
  View.scissor(x, y, w, h)
  if t < at.frame then
    local far = (t - at.sight) / self.speed.sight
    for _, m in ipairs(far < 1 and self.list or {}) do
      local mx, my, r = middle(m)
      local pixel = View.density()
      Scan.sight(mx, my, far, math.max(1, math.floor(r / 38 * pixel + 0.5)) / pixel)
    end
  elseif t < at.close then
    local S = Scan.size(w, h)
    write = write
      or function(s, tx, ty, tw, align)
        local short, f = Layout.fit(s, tw, App.fonts.small, App.fonts.tiny)
        lg.setFont(f)
        lg.setColor(1, 1, 1)
        lg.printf(short, tx, Layout.middle(ty, 14, f), tw, align)
      end
    local rows, any = {}, false
    for i = 1, ROWS do
      local m = self.list[i]
      local n = m and self.found[m]
      any = any or n and true
      rows[i] = m and { m.name, n and T("battle.percent", math.floor(n)) or "---" } or { "-------" }
    end
    lg.push()
    lg.translate(x, y)
    Fonts.scaled(
      S,
      function()
        Scan.frame(w / S, h / S, {
          t = t,
          rows = rows,
          write = write,
          rolls = t < at.found,
          done = t >= at.found,
          fine = any,
        })
      end
    )
    lg.pop()
  end
  View.scissor()
end

return O
