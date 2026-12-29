-- The page "Relief Digimon" on the modern battle screen: the team in its five places, below it those who wait, each with
-- its portrait. It works like the page of the original (src/ui/battle/relief.lua has the cursor, src/scenes/battle.lua
-- what happens); the theme draws the frame and the plates (piece "place" in src/ui/battle/pieces.lua).
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local App = require("src.app")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local Relief = require("src.ui.battle.relief")
local L = require("data.ui.battle").change
local lg = love.graphics
local M = {}

-- Where everything is: x, y, w, h of the frame, the size of a plate; it stands below the enemies and to the left of the
-- turn order or the button A
local at = {}
local function layout()
  local touch = Input.device == "touch"
  local room = View.w - 2 * L.edge - (touch and L.touch or L.rail)
  local w = math.min(L.width, math.floor((room - 2 * L.pad - 4 * L.gap) / 5))
  at.tw, at.th = w, L.height
  at.w = 5 * w + 4 * L.gap + 2 * L.pad
  at.h = 2 * L.height + L.support + 2 * L.pad
  at.x = L.edge + math.floor((room - at.w) / 2)
  at.y = math.floor(View.h - at.h - L.edge)
  return at
end

-- The plate of place i of a row, { x, y, w, h }
local function plate(p, row, i, out)
  out = out or {}
  out[1] = p.x + L.pad + (i - 1) * (p.tw + L.gap)
  out[2] = p.y + L.pad + (row - 1) * (p.th + L.support)
  out[3], out[4] = p.tw, p.th
  return out
end

-- The buttons at the lower left, beside those who wait: { word, action, x, y, w, on, key }
local function buttons(self, p)
  local x, w = p.x + L.pad, 2 * p.tw + L.gap
  local y = p.y + p.h - L.pad - L.button
  if self.sure then
    local half = math.floor((w - L.gap) / 2)
    return {
      { T(self.sure.undo and "battle.swap" or "battle.ok"), "yes", x, y, half, self.sure.yes or false },
      { T("battle.cancel"), "no", x + half + L.gap, y, half, not self.sure.yes },
    }
  end
  local back, over = self:reliefButtons()
  if back then return { { T("battle.back"), "secondary", x, y, w, false } } end
  if over then return { { T("battle.changedone"), "menu", x, y, w, false } } end
  return {}
end

-- What is asked now
local function words(self)
  local s = self.sure
  if s and s.undo then return T("battle.suretrade", s.undo[2].name, s.undo[1].name) end
  if s then return T("battle.sureend") end
  if self.message then return self.message end
  return T(self.relief.picked and self.relief.row == 2 and "battle.whochange" or "battle.wholeaves")
end
M.words = words

-- Cards on their way: { cards, act, t }, see Battle:flies
function M.fly(self, cards, act)
  self.flight = { cards = cards, act = act, t = 0 }
  return true
end
function M.update(self, dt)
  local f = self.flight
  if not f then return end
  f.t = f.t + dt
  if self.phase ~= "relief" then self.flight = nil end
  if f.t < L.time or not self.flight then return end
  self.flight = nil
  f.act()
end

-- What somebody gives to those beside it, between the two rows
local LENDS = { { "atk", "stat.atk" }, { "def", "stat.def" }, { "spirit", "stat.spirit" }, { "spd", "stat.spd" } }
local function support(m, r)
  if m.hp <= 0 or not m.lends then return end
  for _, l in ipairs(LENDS) do
    if m.lends[l[1]] then
      local s, f = Layout.fit("< " .. T(l[2]) .. " +" .. m.lends[l[1]] .. " >", r[3], App.fonts.small, App.fonts.tiny)
      return G.text(s, Layout.centred(s, f, r[1], r[3]), Layout.middle(r[2] + r[4], L.support, f), L.lends, f)
    end
  end
end

local box, goal = {}, {}
function M.draw(self, piece)
  local p, r, draw = layout(), self.relief, piece("place")
  piece("frame")(p.x, p.y, p.w, p.h)
  local title = T("battle.relief")
  local s, f = Layout.fit(title, 2 * p.tw + L.gap - 6, App.fonts.big, App.fonts.normal, App.fonts.small)
  G.text(s, p.x + L.pad + 3, p.y + L.pad + p.th + L.support + 4, L.title, f)
  local flight = self.flight
  for row = 1, 2 do
    for i = r.FIRST[row], r.LAST do
      local m, flies = r:who(row, i), false
      for _, c in ipairs(m and flight and flight.cards or {}) do
        flies = flies or c.m == m
      end
      local here = r.row == row and r.col == i
      local picked = r.picked and r.picked.row == row and r.picked.col == i
      plate(p, row, i, box)
      -- the one the cursor is on pulses, one that was picked before does not
      local on = (picked or here) and (picked and 1 or L.pulse + (1 - L.pulse) * (0.5 + 0.5 * math.sin(self.t * 6)))
        or 0
      draw(not flies and m or nil, box, on)
      if row == 1 and m and not flight then support(m, box) end
    end
  end
  for _, c in ipairs(flight and flight.cards or {}) do
    local k = math.min(1, flight.t / L.time)
    k = k * k * (3 - 2 * k)
    plate(p, c.from[1], c.from[2], box)
    plate(p, c.to[1], c.to[2], goal)
    box[1], box[2] = box[1] + (goal[1] - box[1]) * k, box[2] + (goal[2] - box[2]) * k
    draw(c.m, box, 0)
  end
  lg.setColor(1, 1, 1)
  for _, b in ipairs(flight and {} or buttons(self, p)) do
    local key = not self.sure and Input.device ~= "touch" and Input.hint(b[2])
    Skin.button(key and key .. "  " .. b[1] or b[1], b[3], b[4], b[5], b[6])
  end
end

function M.pointer(self, x, y)
  local p = layout()
  for _, b in ipairs(buttons(self, p)) do
    if Layout.holds({ b[3], b[4], b[5], L.button }, x, y) then
      if not self.sure then return self:pressed(b[2]) end
      self.sure.yes = b[2] == "yes"
      return self:pressed("primary")
    end
  end
  for row = 1, 2 do
    for i = Relief.FIRST[row], Relief.LAST do
      if Layout.holds(plate(p, row, i), x, y) then return self:reliefAt(row, i) end
    end
  end
end

return M
