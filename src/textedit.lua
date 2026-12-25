-- A line of text that is edited: cursor, selection, clipboard, undo. It draws nothing; the launcher
-- (src/ui/channelpage.lua) and the app that fetches the game (loader/textedit.lua, see tools/release.py) show it.
--   local e = Edit.new("text")
--   e:key(key, ctrl, shift)     a key of the keyboard; true when it was one for the text. Edit.held() finds ctrl and shift
--   e:insert(text)              what is typed; takes the place of the selection
--   e:press(x, wide, time), e:drag(x, wide)    a click or tap, x px from where the text begins; wide(text) is its width
-- cursor and anchor count the bytes before them; what lies between the two is selected.
local E = {}
E.__index = E
local DOUBLE = 0.4 -- s between two clicks that belong together
local STEPS = 100 -- that can be undone

function E.new(text)
  local self = setmetatable({ text = "", past = {}, future = {}, clicks = 0 }, E)
  self.text = text or ""
  self.cursor, self.anchor = #self.text, #self.text
  return self
end

-- Places --------------------------------------------------------------------

local function inside(text, at) -- in the middle of a letter
  local b = text:byte(at + 1)
  return b and b >= 0x80 and b < 0xC0
end

local function step(text, at, by)
  repeat
    at = at + by
  until at <= 0 or at >= #text or not inside(text, at)
  return math.max(0, math.min(#text, at))
end

local function isWord(text, at) return (text:byte(at + 1) or 32) >= 0x80 or text:sub(at + 1, at + 1):match("%w") ~= nil end

-- To the beginning of the word before, or behind the one that follows
local function word(text, at, by)
  local function beside(p) return isWord(text, by < 0 and p - 1 or p) end
  local last = by < 0 and 0 or #text
  while at ~= last and not beside(at) do
    at = at + by
  end
  while at ~= last and beside(at) do
    at = at + by
  end
  return at
end

function E:range() return math.min(self.cursor, self.anchor), math.max(self.cursor, self.anchor) end
function E:selected()
  local from, to = self:range()
  return self.text:sub(from + 1, to)
end

function E:go(at, keep)
  self.cursor = at
  if not keep then self.anchor = at end
end

function E:selectAll()
  self.anchor, self.cursor = 0, #self.text
end

-- Changes --------------------------------------------------------------------

local function state(self) return { self.text, self.cursor, self.anchor } end
local function restore(self, s)
  self.text, self.cursor, self.anchor, self.run = s[1], s[2], s[3], nil
end

-- kind: changes of the same kind that follow each other are undone together
local function change(self, kind, text, cursor)
  if text == self.text then return end
  if not kind or self.run ~= kind or self.runAt ~= self.cursor or self.cursor ~= self.anchor then
    self.past[#self.past + 1] = state(self)
    if #self.past > STEPS then table.remove(self.past, 1) end
  end
  self.future = {}
  self.text, self.cursor, self.anchor = text, cursor, cursor
  self.run, self.runAt = kind, cursor
end

local function replace(self, kind, from, to, with)
  change(self, kind, self.text:sub(1, from) .. with .. self.text:sub(to + 1), from + #with)
end

function E:insert(text, kind)
  text = text:gsub("%c", "")
  if text == "" then return end
  local from, to = self:range()
  if kind == nil then kind = "typing" end
  replace(self, kind, from, to, text)
end

-- All of it, as one step
function E:set(text)
  change(self, nil, text, #text)
  self.anchor = self.cursor
end

function E:erase(by, whole)
  local from, to = self:range()
  if from == to then
    local at = (whole and word or step)(self.text, self.cursor, by)
    from, to = math.min(at, from), math.max(at, to)
  end
  replace(self, not whole and "erase" .. by or nil, from, to, "")
end

function E:undo()
  if #self.past == 0 then return end
  self.future[#self.future + 1] = state(self)
  restore(self, table.remove(self.past))
end

function E:redo()
  if #self.future == 0 then return end
  self.past[#self.past + 1] = state(self)
  restore(self, table.remove(self.future))
end

-- Clipboard ------------------------------------------------------------------

function E:copy(all)
  local text = self:selected()
  if text == "" and all then text = self.text end
  if text ~= "" then love.system.setClipboardText(text) end
  return text ~= ""
end

function E:cut()
  if self:copy() then self:erase(-1) end
end

function E:paste()
  local ok, text = pcall(love.system.getClipboardText)
  if not ok or type(text) ~= "string" then return end
  self:insert(text:gsub("^%s+", ""):gsub("%s+$", ""), false)
end

-- Keyboard -------------------------------------------------------------------

-- ctrl, shift. AltGr counts as Ctrl and Alt on Windows, but writes letters. On a Mac it is the command key.
function E.held()
  local down = love.keyboard.isDown
  return (down("lctrl", "rctrl") and not down("ralt")) or down("lgui", "rgui"), down("lshift", "rshift")
end

local WITH_CTRL = { a = "selectAll", c = "copy", x = "cut", v = "paste", z = "undo", y = "redo" }
function E:key(key, ctrl, shift)
  if key == "left" or key == "right" then
    local by, from, to = key == "left" and -1 or 1, self:range()
    if from ~= to and not shift and not ctrl then
      self:go(by < 0 and from or to) -- to that end of the selection
    else
      self:go((ctrl and word or step)(self.text, self.cursor, by), shift)
    end
  elseif key == "home" or key == "end" then
    self:go(key == "home" and 0 or #self.text, shift)
  elseif key == "backspace" then
    self:erase(-1, ctrl)
  elseif key == "delete" and shift then
    self:cut()
  elseif key == "delete" then
    self:erase(1, ctrl)
  elseif key == "insert" and shift then
    self:paste()
  elseif key == "insert" and ctrl then
    self:copy()
  elseif ctrl and shift and key == "z" then
    self:redo()
  elseif ctrl and WITH_CTRL[key] then
    self[WITH_CTRL[key]](self)
  else
    return false
  end
  return true
end

-- Mouse and finger -------------------------------------------------------------

-- The place between two letters that is nearest to x
function E:at(x, wide)
  local best, near, at = 0, math.abs(x), 0
  while at < #self.text do
    at = step(self.text, at, 1)
    local off = math.abs(wide(self.text:sub(1, at)) - x)
    if off >= near then break end
    best, near = at, off
  end
  return best
end

-- One click sets the cursor, two choose a word, three all of it.
function E:press(x, wide, time, keep)
  local at = self:at(x, wide)
  self.clicks = self.clickAt and time - self.clickAt < DOUBLE and math.abs(x - self.clickX) < 12 and self.clicks + 1
    or 1
  self.clickAt, self.clickX = time, x
  if self.clicks == 2 then
    self.anchor = isWord(self.text, at - 1) and at > 0 and word(self.text, at, -1) or at
    self.cursor = isWord(self.text, at) and word(self.text, at, 1) or at
  elseif self.clicks > 2 then
    self:selectAll()
  else
    self:go(at, keep)
  end
end

function E:drag(x, wide)
  if self.clicks < 2 then self:go(self:at(x, wide), true) end
end

-- How far the text moves to the left so that the cursor stays in a field that is `room` wide
function E:scroll(room, wide)
  local x, all = wide(self.text:sub(1, self.cursor)), wide(self.text)
  local s = self.shift or 0
  if x - s > room then s = x - room end
  if x < s then s = x end
  self.shift = math.max(0, math.min(s, all - room))
  return self.shift
end

return E
