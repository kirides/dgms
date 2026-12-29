-- HUD pieces shown over the field.
local T = require("src.lang").text
local View = require("src.core.view")
local G = require("src.gfx")
local App = require("src.app")
local Fonts = require("src.fonts")
local Settings = require("src.settings")
local Input = require("src.core.input")
local Layout = require("src.ui.layout")
local Layers = require("src.ui.layers")
local Stills = require("src.core.stills")
local Paint = require("src.ui.paint")
local H = {}
local CARD, LEAST, ROW = 118, 84, 40 -- a party card at its usual size, the narrowest one, and from one row to the next
local EDGE = 6 -- px around what src/core/stills.lua keeps, for shadows and lines

-- Where n party cards go in a space `room` px wide and `height` high: scale, cards side by side, width of a card. Those
-- that do not fit side by side go below each other; where even that is too large, the scale gets smaller.
function H.cards(n, scale, room, height)
  n = math.max(1, n)
  scale = math.min(scale, room / (LEAST + 6))
  local across = Layout.clamp(math.floor(room / scale / (LEAST + 6) + 0.001), 1, n)
  local tall = math.ceil(n / across) * ROW * scale
  if tall > height then return H.cards(n, scale * height / tall * 0.999, room, height) end
  return scale, across, math.min(CARD, math.floor(room / scale / across) - 6)
end

-- right: how much of the width something else takes at the top right
function H.party(right)
  local left = 8
  if H.menuShown() then
    local x, _, mw = H.menuRect()
    left = x + mw + 10
  end
  local scale, across, w = H.cards(#App.state.party, Settings.uiScale, View.w - right - left, View.h - 60)
  love.graphics.push()
  love.graphics.translate(left, 8)
  Fonts.scaled(scale, H.partyCards, across, w)
  love.graphics.pop()
end

-- One of them, and what its look depends on
local function card(m, x, y, w)
  local small, tiny = App.fonts.small, App.fonts.tiny
  G.panel(x, y, w, 34)
  G.digimon(App.content, m.id, x + 16, y + 30, 26)
  local name, f = Layout.fit(m.name, w - 36, small, tiny)
  G.text(name, x + 32, y + (f == small and 3 or 4), nil, f)
  G.text(T("lv", m.level), x + 32, y + 15, { 0.8, 0.9, 1 }, App.fonts.small)
  G.bar(x + 66, y + 19, w - 72, 5, m.hp / m.stats.hp)
end
local function cardKey(m)
  if G.waits(App.content, m.id) then return nil end
  return ("%s %s %s %s %s"):format(m.name, m.id, T("lv", m.level), m.hp / m.stats.hp, Paint.glass(1))
end

function H.partyCards(across, w)
  for i, m in ipairs(App.state.party) do
    local x, y = (i - 1) % across * (w + 6), math.floor((i - 1) / across) * ROW
    Stills.draw("party" .. i, cardKey, x - EDGE, y - EDGE, w + 2 * EDGE, 34 + 2 * EDGE, card, m, x, y, w)
  end
end

-- Name plus a small copy of the map, on the colour `back`. px, py: player position in map pixels.
local mapRect
function H.minimap(name, map, back, px, py, size, alpha)
  if alpha <= 0 then return end
  local w, h = map.w, map.h
  local scale, s = Settings.mapScale, size / math.max(w, h)
  local look = require("src.ui.theme").look()
  if look and look.minimap then
    Fonts.scaled(scale, function()
      local r = look.minimap(name, Layers.picture(map, back), w, h, px, py, size, alpha, View.w / scale)
      mapRect = { r[1] * scale, r[2] * scale, r[3] * scale, r[4] * scale }
    end)
    return
  end
  local mw, mh = w * s, h * s
  local x, y = View.w / scale - mw - 4 - 8 / scale, 8 / scale
  mapRect = mapRect or {}
  mapRect[1], mapRect[2] = (x - 4) * scale, y * scale
  mapRect[3], mapRect[4] = (mw + 8) * scale, (mh + 20) * scale
  Fonts.scaled(scale, H.map, name, map, back, x, y, mw, mh, s, px, py, alpha)
end

-- The panel of the small map with the name of the place
local function mapPanel(name, x, y, w, h, alpha)
  G.panel(x - 4, y, w, h, 0.88 * alpha)
  G.text(name, x, y + 2, { 1, 1, 1, alpha }, App.fonts.small)
end
local function mapKey(name, _, _, _, _, alpha) return ("%s %s %s"):format(name, alpha, Paint.glass(1)) end

function H.map(name, map, back, x, y, mw, mh, s, px, py, alpha)
  local w, h = math.max(mw + 8, 4 + App.fonts.small:getWidth(name)), mh + 20 -- a long name goes beyond the panel
  local left, top = x - 4 - EDGE, y - EDGE
  Stills.draw("map", mapKey, left, top, w + 2 * EDGE, h + 2 * EDGE, mapPanel, name, x, y, mw + 8, h, alpha)
  Layers.little(map, back, x, y + 16, s, alpha)
  love.graphics.setColor(1, 0.3, 0.3, alpha)
  love.graphics.rectangle("fill", x + px * s - 2, y + 16 + py * s - 2, 4, 4)
end

function H.onMap(px, py)
  local r = mapRect
  return r and Layout.holds(r, px, py)
end

-- A short message at the bottom that needs no answer.
function H.toast(text, alpha)
  local f = App.fonts.small
  local w = f:getWidth(text) + 20
  local scale = math.min(Settings.uiScale, (View.w - 16) / w)
  Fonts.scaled(scale, function()
    local x, y = (View.w / scale - w) / 2, (View.h - 40) / scale - 20
    local look = require("src.ui.theme").look()
    if look then
      look.panel(x, y, w, 20, 0.9 * alpha)
    else
      love.graphics.setColor(0.07, 0.09, 0.16, 0.9 * alpha)
      love.graphics.rectangle("fill", x, y, w, 20, 6, 6)
    end
    G.text(text, x + 10, y + 3, { 1, 0.9, 0.5, alpha }, App.fonts.small)
  end)
end

-- The button MENU is only for a finger: keys and controllers have one of their own. It stands at the top left, away from
-- the other buttons and the edges.
function H.menuShown() return Input.device == "touch" end

function H.menuRect()
  local scale = math.max(1.35, Settings.uiScale)
  return 30, 12, 66 * scale, 22 * scale, scale
end

local function menuButton(word)
  G.panel(0, 0, 66, 22)
  love.graphics.setFont(App.fonts.normal)
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf(word, 0, 4, 66, "center")
end
local function menuKey(word, scale) return ("%s %s %s"):format(word, scale, Paint.glass(1)) end

function H.menuButton()
  if not H.menuShown() then return end
  local x, y, _, _, scale = H.menuRect()
  love.graphics.push()
  love.graphics.translate(x, y)
  Fonts.scaled(scale, function()
    local w, h = 66 + 2 * EDGE, 22 + 2 * EDGE
    Stills.draw("menu", menuKey, -EDGE, -EDGE, w, h, menuButton, T("field.menu"), scale)
  end)
  love.graphics.pop()
end

function H.onMenu(px, py)
  if not H.menuShown() then return false end
  local x, y, w, h = H.menuRect()
  return px >= x and px <= x + w and py >= y and py <= y + h
end
return H
