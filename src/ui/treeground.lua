-- An evolution tree of Lost Evolution over both screens of the original: the lower one looks at a place of its ground,
-- the upper one at what lies above. The view moves with the stylus and glides onto one of the 5 x 6 places, whether
-- something stands there or not (0x0210B1AC to 0x0210B4E4).
local App = require("src.app")
local G = require("src.gfx")
local Tree = require("src.ui.treeview")
local Two = require("src.ui.twoscreens")

local V = {}
V.__index = V
local COLUMNS, ROWS = 5, 6
local MIDDLE, HALF = Two.W / 2, Two.H / 2
local LEAST = 2
local WAITS = 2 -- steps until the view goes to a place
local TURNS = 12 -- steps until the colours of the ground go on

-- Half of the way that is left, at least half a px
local function nearer(v, to)
  local by = math.max(0.5, math.abs(to - v) / 2)
  return v < to and math.min(to, v + by) or math.max(to, v - by)
end
V.nearer = nearer

local function limit(v, most) return math.max(0, math.min(most, v)) end

-- Looks at this place, else at the first one of the species that stands for the tree, or at the first of all
function V.new(tree, column, row)
  local self = setmetatable({ tree = tree, column = 0, row = 0, t = 0 }, V)
  local found = column ~= nil
  if found then
    self.column, self.row = column, row
  end
  for y = 0, ROWS - 1 do
    for x = 0, COLUMNS - 1 do
      local p = tree.places[x .. "/" .. y]
      if not found and p and p.kind == 0 and p.id == tree.sign then
        found, self.column, self.row = true, x, y
      end
    end
  end
  self:aim()
  self.x, self.y = self.toX, self.toY
  return self
end

local function middle(column, row) return Tree.at(App.content, { x = column, y = row }) end

function V:aim()
  self.toX, self.toY = middle(self.column, self.row)
end

function V:at() return self.tree.places[self.column .. "/" .. self.row] end

-- The place whose middle is nearest to x, y of the ground, closer than `least` px: column, row or nil
function V.nearest(x, y, least)
  local best, column, row = least and least ^ 2 or math.huge, nil, nil
  for r = 0, ROWS - 1 do
    for c = 0, COLUMNS - 1 do
      local px, py = middle(c, r)
      local d = (math.floor(px) - math.floor(x)) ^ 2 + (math.floor(py) - math.floor(y)) ^ 2
      if d < best then
        best, column, row = d, c, r
      end
    end
  end
  return column, row
end

-- What a px of the lower screen shows of the ground
function V:ground(x, y) return x + math.floor(self.x) - MIDDLE, y + math.floor(self.y) - HALF end

function V:choose(column, row)
  self.column, self.row = limit(column, COLUMNS - 1), limit(row, ROWS - 1)
  self.loose, self.pulled, self.wait = nil, nil, WAITS
  self:aim()
end

-- One place further. Returns whether there is one, or the view was between places
function V:step(dx, dy)
  local column, row, loose = self.column, self.row, self.loose
  if loose then
    self:choose(V.nearest(self.toX, self.toY))
  else
    self:choose(column + dx, row + dy)
  end
  return loose or column ~= self.column or row ~= self.row
end

-- The stylus moves the ground
function V:drag(dx, dy)
  self.toX = limit(math.floor(self.toX) + dx, Tree.SIZE)
  self.toY = limit(math.floor(self.toY) + dy, Tree.SIZE)
  self.loose, self.wait = true, nil
end

-- The same as far as it moved more than two px. Returns whether it did
function V:follow(dx, dy)
  dx, dy = math.abs(dx) > LEAST and dx or 0, math.abs(dy) > LEAST and dy or 0
  if dx == 0 and dy == 0 then return false end
  self:drag(dx, dy)
  self.pulled = true
  return true
end

-- The stylus was lifted at x, y of the lower screen: that place comes into the middle, unless the view was moved; then it
-- stays between the places. Returns whether it is another
function V:lift(x, y)
  if self.pulled then
    self.pulled = nil
    return false
  end
  local column, row, loose = self.column, self.row, self.loose
  self:choose(V.nearest(self.toX + x - MIDDLE, self.toY + y - HALF))
  return loose or column ~= self.column or row ~= self.row
end

function V:still() return self.x == self.toX and self.y == self.toY and not self.wait end
function V:move()
  self.t = self.t + 1
  if self.wait and self.wait > 0 then
    self.wait = self.wait - 1
    return
  end
  self.wait = nil
  self.x, self.y = nearer(self.x, self.toX), nearer(self.y, self.toY)
end

local function half(v) return v < 0 and math.ceil(v / 2) or math.floor(v / 2) end

-- upper: which screen; o: see src/ui/treeview.lua
function V:draw(upper, o)
  local lg = love.graphics
  local x, y = math.floor(self.x) - MIDDLE, math.floor(self.y) - HALF - (upper and Two.H or 0)
  local image = G.picture(App.content.treepage.ground(math.floor(self.t / TURNS) % 8))
  image:setFilter("nearest", "nearest")
  local w, h = image:getDimensions()
  lg.setColor(1, 1, 1)
  local other = y + (upper and Two.H or -Two.H) -- the original mixes them up: the ground of each screen lies as if it were the other
  for gy = -(half(other) % h), Two.H - 1, h do
    for gx = -(half(x) % w), Two.W - 1, w do
      lg.draw(image, gx, gy)
    end
  end
  lg.push()
  lg.translate(-x, -y)
  -- the original counts the tiles of the frames one px too far wherever the view begins before the ground (0x020A9970)
  Tree.draw(App.state, App.content, self.tree, self.t, o, x < 0 and 1 or 0, y < 0 and 1 or 0)
  lg.pop()
end

return V
