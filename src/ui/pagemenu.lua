-- The small menu over the lower screen of the DigiLab's pages (src/ui/page.lua): a title and some rows, the chosen one
-- glows. Numbers: `choice` of data/games/lostevo/digilab.lua.
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")

local M = {}
M.__index = M
local SHUTS = 16 -- steps from the last button until it is gone
local SORTS = 19 -- the same of one that sorts

-- Red and green of the chosen row, in 32nds: one after the other, two steps each
-- stylua: ignore
local BLINK = {
  { 2, 16 }, { 4, 18 }, { 6, 20 }, { 8, 22 }, { 10, 24 }, { 12, 26 }, { 14, 28 }, { 16, 30 }, { 18, 31 }, { 20, 31 },
  { 22, 31 }, { 24, 31 }, { 26, 31 }, { 28, 31 }, { 30, 31 }, { 31, 31 }, { 29, 29 }, { 27, 27 }, { 25, 25 },
  { 23, 23 }, { 21, 21 }, { 19, 19 }, { 17, 17 }, { 15, 15 }, { 13, 14 }, { 11, 14 }, { 9, 14 }, { 7, 14 }, { 5, 14 },
  { 3, 14 }, { 1, 14 }, { 0, 14 },
}

-- rows: { text, grey = cannot be chosen, act = what happens then; without it the menu only goes away }. gone(i) is called
-- when the menu has gone away, i: the row that was chosen; at: which one is chosen first. ends: up and down stop there,
-- shuts: so many steps until it is gone.
function M.new(page, title, rows, gone, at)
  page:sound("box")
  return setmetatable({ page = page, title = title, rows = rows, gone = gone, at = at or 1, t = 0 }, M)
end

-- The menu for the order of a list. o: numbers of its texts in `file`; chosen(i): the order is another one, or nil
function M.sorts(page, file, o, at, chosen)
  local rows = {}
  for i, text in ipairs(o.rows) do
    rows[i] = { text = Page.text(file, text) }
  end
  rows[#rows + 1] = { text = Page.text(file, o.close) }
  local self = M.new(page, Page.text(file, o.title), rows, function(i) chosen(i and i <= #o.rows and i or nil) end, at)
  self.ends, self.shuts = true, SORTS
  return self
end

function M:move() self.t = self.t + 1 end

function M:shut(name, i)
  local page = self.page
  page:sound(name)
  page.busy = true
  page:after(self.shuts or SHUTS, function()
    page.busy = false
    self.gone(i)
  end)
end

function M:decide()
  local row = self.rows[self.at]
  if row.grey then return self.page:sound("no") end
  if not row.act then return self:shut("yes", self.at) end
  self.page:sound("yes")
  row.act()
end

function M:choose(i)
  self.at, self.t = i, 0
  self.page:sound("move")
end

function M:act(a)
  local n = #self.rows
  if a == "up" or a == "down" then
    local to = self.at + (a == "up" and -1 or 1)
    if not self.ends then
      self:choose((to - 1) % n + 1)
    elseif to >= 1 and to <= n then
      self:choose(to)
    end
  elseif a == "primary" then
    self:decide()
  elseif a == "secondary" then
    self:shut("no")
  end
end

function M:box() return self.page.look.choice.boxes[#self.rows] end

function M:touch(x, y)
  local o = self.page.look.choice
  local i = math.floor((y - self:box().first) / o.h)
  if i < 1 or i > #self.rows or x < o.fill.x or x >= o.fill.x + o.fill.w then return end
  if i == self.at then return self:decide() end
  self:choose(i)
end

function M:draw()
  local o, box, inks = self.page.look.choice, self:box(), Page.inks
  Two.sheet(o.sheet, o.x, box.y, box.part)
  local place = { x = o.fill.x, y = box.first, w = o.fill.w, align = "center", ink = inks.choice }
  Two.text(0, self.title, place)
  for i, row in ipairs(self.rows) do
    place.y = box.first + o.h * i
    if i == self.at then
      local c = BLINK[math.floor(self.t / 2) % #BLINK + 1]
      Page.fill(o.fill.x, place.y, o.fill.w, o.h, c[1], c[2], 31)
    end
    place.ink = row.grey and inks.missing or inks.choice
    Two.text(0, row.text, place)
  end
end

return M
