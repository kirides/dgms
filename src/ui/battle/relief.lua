-- The cursor on the page "Relief Digimon", without drawing (every rule seen in an emulator): the team stands in its five
-- places above, those who wait in the places 3 to 5 below. In Lost Evolution one picks somebody in either row, then
-- somebody in the other one, and the two trade places. In World DS, Dawn and Dusk one picks who leaves first, and then the
-- cursor only goes to those who may come in.
local R = {}
R.__index = R
R.FIRST, R.LAST = { 1, 3 }, 5 -- the places of the two rows

-- at: the place in the upper row where it begins; may(m): World DS, Dawn and Dusk, can this one come in?
function R.new(party, reserve, at, may)
  return setmetatable({ party = party, reserve = reserve, row = 1, col = at, may = may }, R)
end

-- Who stands there?
function R:who(row, col)
  if row == 2 then return self.reserve[col - R.FIRST[2] + 1] end
  for _, m in ipairs(self.party) do
    if m.place == col then return m end
  end
end

-- The nearest one of a row, of two the left one
local function nearest(self, row, col)
  local best
  for i = R.FIRST[row], R.LAST do
    if self:who(row, i) and (not best or math.abs(i - col) < math.abs(best - col)) then best = i end
  end
  return best
end

-- The first one that may come in
local function able(self)
  for i = R.FIRST[2], R.LAST do
    local m = self:who(2, i)
    if m and self.may(m) then return i end
  end
end

-- Free, it goes from one to the next and between the rows; once one is picked, through all places of the other row, the
-- empty ones as well.
function R:move(way)
  if way == "left" or way == "right" then
    local by, col = way == "left" and -1 or 1, self.col
    local function halts()
      local m = self:who(self.row, col)
      if self.may and self.row == 2 then return m and self.may(m) end
      return self.picked or m
    end
    repeat
      col = col + by
    until col < R.FIRST[self.row] or col > R.LAST or halts()
    if col >= R.FIRST[self.row] and col <= R.LAST then self.col = col end
  elseif not self.picked and not self.may and (way == "down") == (self.row == 1) then
    local to = nearest(self, 3 - self.row, self.col)
    if to then
      self.row, self.col = 3 - self.row, to
    end
  end
end

-- Picks the first one, or answers who leaves and who comes in; an empty place answers nothing.
function R:pick()
  local m = self:who(self.row, self.col)
  if not m then return end
  if not self.picked then
    local to = self.may and able(self)
    if self.may and not to then return end -- nobody could take over
    self.picked = { row = self.row, col = self.col }
    if to then
      self.row, self.col = 2, to
      return
    end
    self.row = 3 - self.row
    self.col = math.max(R.FIRST[self.row], self.col)
    return
  end
  local other = self:who(self.picked.row, self.picked.col)
  if self.row == 1 then return m, other end
  return other, m
end

-- Nobody is picked any more. Answers false when nobody was.
function R:back()
  local p = self.picked
  if not p then return false end
  self.row, self.col, self.picked = p.row, p.col, nil
  return true
end

return R
