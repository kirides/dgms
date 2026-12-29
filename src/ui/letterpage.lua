-- The letters of a translated ROM (src/langrom.lua) in the launcher: every picture its font has, and which letter it is.
-- Those nobody knows stand first; one types what one sees. It takes the place of the games, as src/ui/channelpage.lua.
local Lang = require("src.lang")
local T = Lang.text
local View = require("src.core.view")
local Input = require("src.core.input")
local App = require("src.app")
local Edit = require("src.textedit")
local Layout = require("src.ui.layout")
local Keys = require("src.ui.vitakeys")
local LangRom = require("src.langrom")
local Log = require("src.log")
local Settings = require("src.settings")
local Web = require("src.web")
local D = require("src.ui.launch")
local C, color = D.C, D.color
local lg = love.graphics

local P = {}
P.__index = P
local BACK, W, H, GAP = 64, 38, 46, 4 -- the button, a cell and the room between two
local EVERY = "[%z\1-\127\194-\244][\128-\191]*"

-- The pictures of the font in white, their edge dark: the value beside what is clear most often is the edge
local function image(font)
  local beside, all = {}, {}
  for i = 0, math.min(font.given, 200) - 1 do
    for y = 0, font.h - 1 do
      for x = 0, font.w - 1 do
        local v = font.value(i, x, y)
        if v ~= 0 then
          all[v] = (all[v] or 0) + 1
          if x + 1 < font.w and font.value(i, x + 1, y) == 0 then beside[v] = (beside[v] or 0) + 1 end
        end
      end
    end
  end
  local edge, most, values = nil, -1, 0
  for v, n in pairs(all) do
    values = values + 1
    if (beside[v] or 0) / n > most then
      edge, most = v, (beside[v] or 0) / n
    end
  end
  local colours = {}
  for v in pairs(all) do
    colours[v] = values > 1 and v == edge and { 0.12, 0.3, 0.5 } or { 1, 1, 1 }
  end
  local data = love.image.newImageData(font.width, font.height, "rgba8", font.rgba(colours))
  local out = lg.newImage(data)
  data:release()
  out:setFilter("nearest", "nearest")
  return out
end

function P.new(title, job, code, name)
  local self = setmetatable({ title = title, job = job, code = code, name = name, quads = {}, spots = {}, top = 0 }, P)
  local list = LangRom.listPath(job, code)
  if love.filesystem.getInfo(list) then LangRom.useList(job, love.filesystem.read(list)) end
  self.image = image(job.font)
  self.letters = {} -- a letter without a picture can only be told by the list
  for _, l in ipairs(job.letters) do
    if l.cell and l.letter ~= " " then self.letters[#self.letters + 1] = l end
    local f = job.font
    if l.cell and not self.quads[l] then -- one each: drawing may be put off, see src/core/batch.lua
      self.quads[l] = lg.newQuad(l.cell % 32 * f.w, math.floor(l.cell / 32) * f.h, f.w, f.h, f.width, f.height)
    end
  end
  self.keyboard, self.repeats = love.keyboard.hasTextInput(), love.keyboard.hasKeyRepeat()
  love.keyboard.setKeyRepeat(true)
  Input.typing = true
  Input.editor = function(key) return self:key(key) end
  title.dragged = function(_, kind, x, y, dy) self:dragged(kind, x, y, dy) end
  self:focus(self:left() > 0 and 1 or 0)
  return self
end

function P:refresh() end
function P:close()
  if not self.image then return end
  self.image:release()
  self.image, self.title.dragged = nil, nil
  Input.typing, Input.editor = false, nil
  love.keyboard.setKeyRepeat(self.repeats)
  if love.keyboard.hasTextInput() ~= self.keyboard then love.keyboard.setTextInput(self.keyboard) end
end

function P:leave()
  self:close()
  self.title.slots = nil
end

-- How many are still to be told
function P:left()
  local n = 0
  for _, l in ipairs(self.letters) do
    if not l.sure then n = n + 1 end
  end
  return n
end

-- at: number of a letter, 0 for "Import", -1 for "back"
function P:focus(at)
  self.at, self.show = at, true
  if at > 0 and not Keys.here() and not love.keyboard.hasTextInput() then love.keyboard.setTextInput(true) end
end

-- The Vita: as many letters as one likes, for this one and those after it
function P:ask()
  local ok, why = Keys.ask(T("langrom.type"), "", function(text)
    for letter in text:gmatch(EVERY) do
      if self.image and self.at > 0 then self:typed(letter) end
    end
  end)
  if not ok then self.title:say(T("channel.nokeys", why), true) end
end

function P:typed(text)
  local l = self.letters[self.at]
  local letter = l and text:match(EVERY)
  if not letter or not letter:find("[^%s%c]") then return end
  l.letter, l.sure = letter, true
  for i = 1, #self.letters do -- on to the next one nobody has told
    local k = (self.at + i - 1) % #self.letters + 1
    if not self.letters[k].sure then return self:focus(k) end
  end
  self:focus(0)
end

-- Arrows and Backspace; everything else is a letter
function P:key(key)
  if key == "backspace" and self.at > 0 then
    self.letters[self.at].sure = nil
  elseif key == "v" and Edit.held() then
    local ok, text = pcall(love.system.getClipboardText)
    if ok and type(text) == "string" then self:typed(text) end
  else
    return false
  end
  return true
end

function P:import()
  local title, job, code = self.title, self.job, self.code
  self:leave()
  title:soon(T("launch.importing"), function()
    local ok, count = Log.try("langrom", LangRom.save, job, code)
    if not ok then return title:say(tostring(count), true) end
    Settings.languages()
    Settings.set("language", code)
    Lang.use(code)
    local where = love.filesystem.getSaveDirectory() .. "/" .. LangRom.listPath(job, code)
    title:say(T("langrom.saved", count) .. (Web.on and "" or " " .. T("langrom.files", where)))
  end)
end

function P:pressed(a)
  local n, per = #self.letters, self.per or 1
  if a == "secondary" then return self:leave() end
  if a == "primary" or a == "finish" then
    if self.at == -1 then return self:leave() end
    if self.at == 0 then return self:import() end
    if Keys.here() then return self:ask() end
    return self:focus(self.at % n + 1)
  end
  if self.at < 1 then
    if a == "left" or a == "right" then
      self:focus(a == "left" and -1 or 0)
    elseif a == "down" and n > 0 then
      self:focus(1)
    end
  elseif a == "left" or a == "right" then
    self:focus(Layout.clamp(self.at + (a == "left" and -1 or 1), 1, n))
  elseif a == "up" then
    self:focus(self.at > per and self.at - per or 0)
  elseif a == "down" then
    self:focus(math.min(self.at + per, n))
  end
end

function P:pointer(x, y)
  for _, s in ipairs(self.spots) do
    if Layout.holds(s.box, x, y) then
      if s.at < 1 then
        self:focus(s.at)
        return self:pressed("primary")
      end
      self:focus(s.at)
      return Keys.here() and self:ask() or nil
    end
  end
end

function P:dragged(kind, _, _, dy)
  if kind == "move" then self.top = self.top - (dy or 0) end
end

function P:picture(l, x, y, k)
  local f = self.job.font
  lg.draw(self.image, self.quads[l], x, y, 0, k)
  return (f.advance[l.cell] or f.w) * k
end

-- A line of the text as the ROM shows it, the chosen letter on a ground of its own
function P:line(l, x, y, w, k)
  local f, X = self.job.font, x
  local first
  for s in l.example:gmatch("[^\n]+") do
    if s:find(l.token, 1, true) then
      first = s
      break
    end
  end
  for token in (first or ""):gmatch(EVERY) do
    local o = self.job.of[token]
    local wide = o and o.cell and (f.advance[o.cell] or f.w) * k or 3 * k
    if X + wide > x + w then break end
    if o and o.cell then
      if o == l then
        color(C.orange, 0.55)
        lg.rectangle("fill", X - 1, y, wide + 1, f.h * k)
      end
      lg.setColor(1, 1, 1)
      self:picture(o, X, y, k)
    end
    X = X + wide
  end
  return first or ""
end

-- Between the y of the launcher's head and the bottom. What is needed stands above the keyboard of a phone.
function P:draw(top, height)
  local w = math.min(620, View.w - 24)
  local x, bottom, f = math.floor((View.w - w) / 2), top + height, self.job.font
  local left, l = self:left(), self.letters[self.at]
  self.spots = {
    { at = -1, box = { x, top, BACK + 10, 32 } },
    { at = 0, box = { x + w - 110, top, 110, 32 } },
  }
  D.button(T("report.back"), x, top + 6, BACK, 20, self.at == -1)
  D.button(T("langrom.import"), x + w - 100, top + 6, 100, 20, self.at == 0, true)
  local room = w - BACK - 124
  local head, font =
    Layout.fit(T("langrom.letters", self.name, self.job.game.title), room, App.fonts.normal, App.fonts.small)
  lg.setFont(font)
  color(C.text)
  lg.print(head, x + BACK + 12, top + 8)
  local y = top + 34

  -- The chosen one: large, in a line of the ROM, and what is read there
  color(C.card)
  lg.rectangle("fill", x, y, w, 62, 5, 5)
  lg.setFont(App.fonts.small)
  if l then
    lg.setColor(1, 1, 1)
    local big = math.floor(54 / f.h)
    self:picture(l, x + 8, y + math.floor((62 - f.h * big) / 2), big)
    local tx = x + 16 + f.w * big
    color(left > 0 and C.orange or C.mute)
    lg.print((Layout.fit(T("langrom.type"), x + w - tx - 6, App.fonts.small)), tx, y + 3)
    local text = self:line(l, tx, y + 18, x + w - tx - 6, 1.5)
    color(C.mute)
    local reads = T("langrom.reads") .. ": " .. LangRom.say(self.job, text, "_")
    lg.print((Layout.fit(reads, x + w - tx - 6, App.fonts.small)), tx, y + 45)
  else
    color(C.text)
    lg.printf(left > 0 and T("langrom.check", left) or T("langrom.done"), x + 10, y + 22, w - 20)
  end
  y = y + 68
  color(left > 0 and C.orange or C.green)
  lg.print((Layout.fit(left > 0 and T("langrom.check", left) or T("langrom.done"), w, App.fonts.small)), x, y)
  y = y + 17

  -- All of them
  local seen = bottom - y - 4
  self.per = math.floor((w + GAP) / (W + GAP))
  local rows = math.ceil(#self.letters / self.per)
  if self.show and l then
    local ly = math.floor((self.at - 1) / self.per) * (H + GAP)
    self.top, self.show = Layout.clamp(self.top, ly + H - seen, ly), false
  end
  self.top = Layout.clamp(self.top, 0, math.max(0, rows * (H + GAP) - GAP - seen))
  View.scissor(x - 2, y, w + 4, seen)
  for i, o in ipairs(self.letters) do
    local cx = x + (i - 1) % self.per * (W + GAP)
    local cy = y + math.floor((i - 1) / self.per) * (H + GAP) - self.top
    if cy + H > y and cy < y + seen then
      local from, to = math.max(cy, y), math.min(cy + H, y + seen)
      self.spots[#self.spots + 1] = { at = i, box = { cx, from, W, to - from } }
      color(C.card)
      lg.rectangle("fill", cx, cy, W, H, 4, 4)
      color(i == self.at and C.orange or C.line)
      lg.rectangle("line", cx + 0.5, cy + 0.5, W - 1, H - 1, 4, 4)
      lg.setColor(1, 1, 1)
      local k = f.h > 14 and 1.5 or 2
      self:picture(o, cx + (W - (f.advance[o.cell] or f.w) * k) / 2, cy + 2, k)
      color(o.sure and C.mute or C.orange)
      lg.setFont(App.fonts.normal)
      lg.printf(o.sure and o.letter or "?", cx, cy + H - 18, W, "center")
    end
  end
  View.scissor()
end

return P
