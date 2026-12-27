-- The list on the lower screen of the DigiLab's pages (src/ui/page.lua): six rows with stripes, a slider, arrows for the
-- pages. Rows are { name, icon, n = how many, if that is shown }, or what paint(row, y) of the list draws. Numbers:
-- `list` of data/games/lostevo/digilab.lua.
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Pen = require("src.ui.pen")

local L = {}
L.__index = L

-- sign: which word is over the rows, a movement of their sprite
-- page: whose list it is; head, empty: numbers of the texts over it and in it when there is nothing
function L.new(page, head, empty)
  return setmetatable(
    { page = page, look = page.look.list, head = head, empty = empty, rows = {}, at = 1, top = 0, still = 0 },
    L
  )
end

-- The chosen row stays as far as there is one; first: the first one is chosen again
function L:set(rows, first)
  self.rows = rows
  if first then self.top = 0 end
  self:go(first and 1 or math.min(self.at, math.max(1, #rows)))
  self.shown = rows[self.at]
end

-- Other rows, the same place of the screen (`stay`) or the first row
function L:put(rows, stay)
  local at, top = self.at, self.top
  self:set(rows, true)
  if stay then self:back(at, top) end
end

-- Row `at` is chosen, those before `top` are not seen, as it was once
function L:back(at, top)
  local rows = self.rows
  if #rows == 0 then return end
  self:go(math.min(at, #rows))
  self.top = math.max(self.at - self.look.rows.count, math.min(top, self.at - 1, self:most()))
  self.shown = rows[self.at]
end

function L:current() return self.rows[self.at] end

-- Chooses a row and brings it into view
function L:go(i)
  local count = self.look.rows.count
  self.at, self.still = i, 0
  self.top = math.max(i - count, math.min(self.top, i - 1, math.max(0, #self.rows - count)))
end

function L:step(by)
  local n = #self.rows
  if n == 0 then return end
  self.page:sound("move")
  self:go((self.at - 1 + by) % n + 1)
end

-- The next six rows, of which the last is chosen, or the six before, of which the first is; not around
function L:turn(by)
  local n, count = #self.rows, self.look.rows.count
  if n == 0 then return end
  self.page:sound("move")
  self.top = math.max(0, math.min(math.max(0, n - count), self.top + by * count))
  self:go(by > 0 and math.min(n, self.top + count) or self.top + 1)
end

-- The upper screen follows a little later: `shown`
function L:move()
  Pen.follow(self.page)
  self.still = self.still + 1
  if self.still >= self.look.plate.slow then self.shown = self.rows[self.at] end
end

-- A button for the list. Returns whether it was one
function L:act(a)
  if a == "up" or a == "down" then
    self:step(a == "up" and -1 or 1)
  elseif a == "left" or a == "right" then
    self:turn(a == "left" and -1 or 1)
  else
    return false
  end
  return true
end

-- The stylus -----------------------------------------------------------------------------------------------------------
-- A page with a list calls L.stylus(K) for its kind K; its touch(x, y) hands what is not for itself to down(x, y) here,
-- its ask() is called when the chosen row is tapped.
function L.stylus(K)
  K.pointer, K.dragged = Pen.pointer, Pen.dragged
  function K:down(x, y)
    self.list.grip, self.list.touched = nil, nil
    self:touch(x, y)
  end
  function K:held(x, y) self.list:held(x, y) end
  function K:up(x, y)
    if self.list:up(x, y) then self:ask() end
  end
end

function L:most() return math.max(0, #self.rows - self.look.rows.count) end

-- Moves the rows; the chosen place of the screen stays
function L:roll(top)
  top = math.max(0, math.min(self:most(), top))
  if top == self.top then return false end
  self.at, self.top, self.still = self.at + top - self.top, top, 0
  return true
end

local function on(o, touch, x, y) return x >= o.x and x < o.x + touch.size and y >= o.y and y < o.y + touch.size end

function L:rowAt(x, y)
  local rows = self.look.rows
  local i = math.floor((y - rows.first) / rows.h) + 1
  if i < 1 or i > rows.count or x < rows.x or x >= rows.x + rows.w then return end
  return self.rows[i + self.top] and i + self.top, i
end

function L:down(x, y)
  local look = self.look
  local s = look.touch.slider
  self.since = 0
  self.touched = select(2, self:rowAt(x, y)) -- also under an arrow
  if x >= s.x then
    if y < s.from or y > s.to then return end
    self.grip, self.touched = "slider", nil
    self:slide(y)
  elseif self.top > 0 and on(look.up, look.touch, x, y) then
    self.grip, self.way, self.second = "arrow", -1, look.touch.second.up
  elseif self.top < self:most() and on(look.down, look.touch, x, y) then
    self.grip, self.way, self.second = "arrow", 1, look.touch.second.down
  end
end

function L:slide(y)
  local s = self.look.touch.slider
  self:roll(math.floor((y - s.y) * self:most() / s.h + 0.5))
end

function L:held(_, y)
  if self.grip == "slider" then return self:slide(y) end
  local n = self.since or 0
  self.since = n + 1
  if self.grip ~= "arrow" then return end
  local goes = n == 0 or n == self.look.touch.first or n >= self.second
  if goes and self:roll(self.top + self.way) then self.page:sound("move") end
end

-- Returns true when the row that is chosen was tapped
function L:up(x, y)
  local i, place = self:rowAt(x, y)
  local tapped = i and place == self.touched and (self.since or 0) <= self.look.touch.tap
  self.grip, self.touched = nil, nil
  if not tapped then return end
  if i == self.at then return true end
  self.page:sound("move")
  self:go(i)
end

-- A number in cells of one width, the last digit at x
function L.number(n, x, y, w, ink)
  repeat
    Two.text(0, Page.wide(n % 10), { x = x, y = y, ink = ink })
    n, x = math.floor(n / 10), x - w
  until n == 0
end

-- The chosen row gets brighter and darker: a step every two frames, the ends stay for four
function L.glow(t)
  local i = math.floor(t / 2) % 34
  return 15 + (i < 17 and i or 33 - i)
end

function L:drawRow(row, y)
  local list, r, c, ink = self.look, self.look.rows, self.look.count, Page.inks.row
  Two.sprite(list.icon.sprite, row.icon, 0, list.icon.x, y + r.h)
  local most = (row.n and c.x or r.x + r.w) - list.name - 4
  Two.text(0, row.name, { x = list.name, y = y, w = most, ink = ink })
  if not row.n then return end
  Two.text(0, "×", { x = c.x, y = y, ink = ink })
  L.number(row.n, row.n < 10 and c.one or c.one + c.w - 2, y, c.w, ink)
end

function L:draw()
  local list, inks, page = self.look, Page.inks, self.page
  local r, head = list.rows, list.head
  Two.sheet(head.sheet, 0, head.y, head.part)
  local words = Page.text("lab", self.head)
  local _, more = words:gsub("\n", "")
  Two.text(0, words, { x = 8, y = head.words - 8 * more, w = 240, align = "center", ink = inks.plain })
  Two.sheet(r.sheet, 0, r.y, r.part)
  if self.sign then Two.sprite(list.sign.sprite, self.sign, 0, list.sign.x, list.sign.y) end
  local d = list.dark
  for i = 1, r.count do
    local k = i % 2 == 1 and 0 or 3
    love.graphics.setColor(d[k + 1] / 255, d[k + 2] / 255, d[k + 3] / 255)
    love.graphics.rectangle("fill", r.x, r.first + r.h * (i - 1), r.w, r.h)
  end
  if #self.rows == 0 then
    local e = list.empty
    return Two.text(0, Page.text("lab", self.empty or e.text), { x = e.x, y = e.y, w = 176, ink = inks.row })
  end
  for i = 1, math.min(r.count, #self.rows - self.top) do
    local row, y = self.rows[self.top + i], r.first + r.h * (i - 1)
    if self.top + i == self.at then
      local v = L.glow(page.t)
      Page.fill(r.x, y, r.w, r.h, v, v, 31)
    end
    if self.paint then
      self.paint(row, y)
    else
      self:drawRow(row, y)
    end
  end
  if #self.rows <= r.count then return end
  local knob = list.knob
  local share = self.top / (#self.rows - r.count)
  Two.sprite(knob.sprite, 0, page.t, knob.x, math.floor(knob.from + share * (knob.to - knob.from)))
  if self.top > 0 then page:put(list.up) end
  if self.top < #self.rows - r.count then page:put(list.down) end
end

return L
