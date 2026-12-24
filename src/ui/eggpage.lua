-- The gallery of the DigiEggs in Digimon Story: Lost Evolution, second page of the DigiDex: 18 places on each of its
-- pages, and what is known of the chosen egg. Eggs are only made with a second console, so none was ever made here.
local T = require("src.lang").text
local App = require("src.app")
local G = require("src.gfx")
local Sound = require("src.sound")
local Quests = require("src.quests")
local Layout = require("src.ui.layout")
local Parts = require("src.ui.parts")
local Skin = require("src.ui.skin")

local E = {}
E.__index = E
local COLUMNS, ROWS = 6, 3
local PLACES = COLUMNS * ROWS
local CARD, GRID = { 250, 152 }, { 222, 128 } -- sizes of both parts
local FIRST, STEP = { 15, 20 }, { 32, 40 } -- the places in the grid
local YELLOW = { 1, 0.95, 0.3 }

function E.new() return setmetatable({ at = 1 }, E) end

function E:move(by)
  local count = #App.content.gallery.kinds
  local at = Layout.clamp(self.at + by, 1, count)
  if at ~= self.at then Sound.answer("move") end
  self.at = at
end

function E:pressed(a)
  local by = ({ left = -1, right = 1, up = -COLUMNS, down = COLUMNS })[a]
  if by then self:move(by) end
  return by ~= nil or a == "primary"
end

function E:pointer(x, y)
  for i, r in ipairs(self.arrows or {}) do
    if Layout.holds(r, x, y) then return self:move(i == 1 and -PLACES or PLACES) end
  end
  for i, r in pairs(self.rects or {}) do
    if Layout.holds(r, x, y) then return self:move(i - self.at) end
  end
end

function E:hint() return T("eggs.hint") .. "\n" .. Skin.keys("secondary", "back") end

-- The forms from egg e that the player has met
local function born(e)
  local met, names = {}, {}
  for _, g in ipairs(Quests.gallery(App.state, App.content)) do
    met[g.id] = g.met
  end
  for _, id in ipairs(e.born) do
    if met[id] then names[#names + 1] = App.content.species[id].name end
  end
  return names
end

function E:card(x, y)
  local small, tiny = App.fonts.small, App.fonts.tiny
  local e = App.content.gallery.kinds[self.at]
  if not Parts.draw("gallery.card", x, y) then Skin.card("blue", x, y, CARD[1], CARD[2]) end
  local function put(text, bx, by, bw, bh, colour)
    local line, f = Layout.fit(text, bw - 4, small, tiny)
    G.text(line, x - 3 + bx + math.floor((bw - f:getWidth(line)) / 2), Layout.middle(y + by, bh, f), colour, f)
  end
  put(T("eggs.number", self.at), 4, 0, 48, 16)
  put(T("eggs.made"), 132, 0, 54, 16, YELLOW)
  put("0", 132, 16, 54, 16)
  put(T("eggs.size"), 190, 0, 62, 16, YELLOW)
  put("0 cm", 190, 16, 62, 16)
  put(T("eggs.criteria"), 46, 40, 86, 16)
  local _, lines = small:getWrap(App.content.gallery.text(e.hidden), 146)
  G.text(table.concat(lines, "\n"), x + 15, y + 66, nil, small)
  if not Parts.get("gallery.card") then put(T("eggs.born"), 174, 64, 66, 16) end
  for i, name in ipairs(born(e)) do
    put(name, 175, 66 + i * 16, 66, 16)
  end
end

function E:grid(x, y, t)
  local tiny, first = App.fonts.tiny, math.floor((self.at - 1) / PLACES) * PLACES
  local own = Parts.draw("gallery.places", x, y)
  if not own then Skin.card("green", x, y, GRID[1], GRID[2]) end
  self.rects = {}
  for i = first + 1, math.min(first + PLACES, #App.content.gallery.kinds) do
    local k = i - first - 1
    local px, py = x + FIRST[1] + k % COLUMNS * STEP[1], y + FIRST[2] + math.floor(k / COLUMNS) * STEP[2]
    self.rects[i] = { px, py - 14, 32, 34 }
    if i == self.at then
      love.graphics.setColor(YELLOW)
      love.graphics.rectangle("line", px - 0.5, py - 4.5, 33, 26, 3)
    end
    if own then -- dark on the light place
      love.graphics.setFont(tiny)
      love.graphics.setColor(0.02, 0.08, 0.35)
      love.graphics.print(tostring(i), px + 13, py + 6)
    else
      G.text(tostring(i), px + 13, py + 7, nil, tiny)
    end
  end
end

-- Both parts side by side, or one above the other in a narrow window
function E:draw(x, y, w, h)
  local both = CARD[1] + GRID[1]
  local wide, gap = w >= both - 24, Layout.clamp(w - both, 0, 8) -- may reach into the margins of the page
  if wide then
    local left = x + math.floor((w - both - gap) / 2)
    self:card(left, y + 4)
    self:grid(left + CARD[1] + gap, y + 4)
    self:keys(left + CARD[1] + gap, y + 4 + GRID[2] + 6)
  else
    local left = x + math.floor((w - CARD[1]) / 2)
    self:card(left, y)
    self:grid(left + 16, y + CARD[2] + 4)
    self:keys(left + 16, y + CARD[2] + GRID[2] + 8)
  end
end

-- What turns the page of the places
function E:keys(x, y)
  local pages = math.ceil(#App.content.gallery.kinds / PLACES)
  self.arrows = { { x, y, 48, 20 }, { x + GRID[1] - 48, y, 48, 20 } }
  for i, r in ipairs(self.arrows) do
    if not Parts.draw(i == 1 and "select.left" or "select.right", r[1], r[2] + 2) then
      Skin.button(i == 1 and "<" or ">", r[1], r[2], r[3], false)
    end
  end
  local text = ("%d/%d"):format(math.floor((self.at - 1) / PLACES) + 1, pages)
  local f = App.fonts.small
  G.text(text, x + math.floor((GRID[1] - f:getWidth(text)) / 2), y + 3, nil, f)
end

return E
