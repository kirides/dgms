-- A line of text to edit in the launcher, with keyboard, mouse, finger or controller: the update channel, or a folder
-- (src/ui/syncbox.lua). It takes the place of the games, like the version history (src/ui/history.lua), which leads to
-- the update channel.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local App = require("src.app")
local Channel = require("src.channel")
local Edit = require("src.textedit")
local Update = require("src.update")
local Layout = require("src.ui.layout")
local Keys = require("src.ui.vitakeys")
local D = require("src.ui.launch")
local C, color = D.C, D.color
local lg = love.graphics

local P = {}
P.__index = P
local BACK, PAD = 64, 8
local BUTTONS = { "save", "paste", "copy", "all", "default" }

-- What is edited: title, text, default; save(text): true, or nil and the id of the sentence why not; saved(title): after
-- the page is gone; asks(text): what follows from the text, or nil when it is wrong; about: below all
local function channel()
  local about = T("channel.about", Channel.DEFAULT)
  if not Update.running() then about = about .. "\n\n" .. T("channel.checkout") end
  return {
    title = "channel.title",
    text = Update.get(),
    default = Channel.DEFAULT,
    save = Update.set,
    saved = function(title)
      if not Update.running() then return title:say(T("channel.saved")) end
      title:ask(T("channel.title"), T("channel.restart"), {
        { label = T("channel.now"), act = function() love.event.quit("restart") end },
      })
    end,
    asks = function(text)
      local index = Channel.index(text)
      return index and T("channel.asks", index:gsub("//[^/@]+@", "//"))
    end,
    about = about,
  }
end

-- title: the launcher (src/scenes/title.lua); back(): shows the page before this one; what: see above
function P.new(title, back, what)
  what = what or channel()
  local self = setmetatable({ title = title, back = back, what = what, edit = Edit.new(what.text), spots = {} }, P)
  self.edit:selectAll()
  self.keyboard = love.keyboard.hasTextInput()
  self.repeats = love.keyboard.hasKeyRepeat()
  love.keyboard.setKeyRepeat(true)
  Input.typing = true
  title.dragged = function(_, kind, x) self:dragged(kind, x) end
  self:focus(Input.device == "pad" and not Keys.here() and 1 or 0)
  return self
end

function P:refresh() end
function P:close()
  if not self.edit then return end
  self.edit, self.title.dragged = nil, nil
  Input.typing, Input.editor = false, nil
  love.keyboard.setKeyRepeat(self.repeats)
  if love.keyboard.hasTextInput() ~= self.keyboard then love.keyboard.setTextInput(self.keyboard) end
end

function P:leave()
  self:close()
  self.back()
end

-- at: 0 for the text, -1 for "back", or the number of a button. Letters always go to the text; the keys that move the
-- cursor only while it is the text's turn. A phone shows its keyboard then, the Vita only when the text is pressed.
function P:focus(at)
  self.at = at
  Input.editor = at == 0 and function(key) return self.edit:key(key, Edit.held()) end or nil
  if at == 0 and not Keys.here() and not love.keyboard.hasTextInput() then love.keyboard.setTextInput(true) end
end

function P:ask()
  self.title:say(nil)
  local ok, why = Keys.ask(T(self.what.title), self.edit.text, function(text)
    if self.edit then self.edit:set(text) end
    self.wrong = nil
  end)
  if not ok then self.title:say(T("channel.nokeys", why), true) end
end

function P:typed(text)
  if self.at ~= 0 then self:focus(0) end
  self.wrong = nil
  self.edit:insert(text)
end

local ACT = {}
function ACT:paste() self.edit:paste() end
function ACT:copy()
  if self.edit:copy(true) then self.title:say(T("channel.copied")) end
end
function ACT:all() self.edit:selectAll() end
function ACT:default() self.edit:set(self.what.default) end
function ACT:save()
  local title = self.title
  local ok, why = self.what.save(self.edit.text)
  if not ok then
    self.wrong = why
    return
  end
  self:leave()
  self.what.saved(title)
end

function P:act(name)
  self.wrong = nil
  self.title:say(nil)
  ACT[name](self)
end

function P:pressed(a)
  if a == "secondary" then return self:leave() end
  if a == "primary" and self.at == 0 and Keys.here() then return self:ask() end
  if a == "finish" or a == "primary" then
    if self.at == -1 then return self:leave() end
    return self:act(BUTTONS[self.at] or "save")
  end
  if a == "delete" then return self.edit:erase(-1) end -- while it is not the text's turn
  if a == "menu" then return self:focus(self.at < #BUTTONS and self.at + 1 or -1) end
  if self.at == 0 and (a == "left" or a == "right") then -- a controller; keys go to Input.editor
    self.edit:key(a, false, false)
  elseif a == "up" then
    self:focus(self.at > 0 and 0 or -1)
  elseif a == "down" then
    self:focus(self.at < 0 and 0 or math.max(1, self.at))
  elseif a == "left" or a == "right" then
    if self.at > 0 then self:focus(Layout.clamp(self.at + (a == "left" and -1 or 1), 1, #BUTTONS)) end
  end
end

function P:pointer(x, y)
  for _, s in ipairs(self.spots) do
    if Layout.holds(s.box, x, y) then
      if s.at == -1 then return self:leave() end
      if s.at > 0 then return self:act(BUTTONS[s.at]) end
      self:focus(0)
      if Keys.here() then return self:ask() end
      local _, shift = Edit.held()
      self.edit:press(x - self.from, self.wide, love.timer.getTime(), shift)
      self.held = love.mouse.isDown(1) and Input.device ~= "touch"
      return
    end
  end
end

-- A finger that goes over the text selects
function P:dragged(kind, x)
  if not self.from then return end
  if kind == "start" then
    self:focus(0)
    self.edit:press(x - self.from, self.wide, love.timer.getTime())
  elseif kind == "move" then
    self.edit:drag(x - self.from, self.wide)
  end
end

function P:drawField(x, y, w, h)
  local edit, font, on = self.edit, App.fonts.normal, self.at == 0
  self.wide = function(text) return font:getWidth(text) end
  lg.setColor(0.02, 0.05, 0.11)
  lg.rectangle("fill", x, y, w, h, 4, 4)
  color(self.wrong and C.red or on and C.orange or C.line)
  lg.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 4, 4)
  local room, tall = w - 2 * PAD - 2, font:getHeight()
  self.from = x + PAD - edit:scroll(room, self.wide)
  if self.held then -- the mouse goes on selecting, also beside the field
    self.held = love.mouse.isDown(1)
    local mx = View.toVirtual(love.mouse.getPosition())
    if self.held then edit:drag(mx - self.from, self.wide) end
  end
  local top = y + math.floor((h - tall) / 2)
  View.scissor(x + PAD - 2, y + 1, room + 4, h - 2)
  local from, to = edit:range()
  if from ~= to then
    local a, b = self.wide(edit.text:sub(1, from)), self.wide(edit.text:sub(1, to))
    color(C.cyan, on and 0.4 or 0.2)
    lg.rectangle("fill", self.from + a, top - 1, b - a, tall + 2)
  end
  lg.setFont(font)
  color(C.text)
  lg.print(edit.text, self.from, top)
  if on and love.timer.getTime() % 1 < 0.6 then
    color(C.orange)
    lg.rectangle("fill", self.from + self.wide(edit.text:sub(1, edit.cursor)), top - 1, 1.5, tall + 2)
  end
  View.scissor()
end

-- Between the y of the launcher's head and `bottom`. What is needed stands above, where the keyboard of a phone leaves
-- it to be seen.
function P:draw(top, bottom)
  local w, small = math.min(620, View.w - 24), App.fonts.small
  local x, y, tall = math.floor((View.w - w) / 2), top + 32, Input.touchMode and 30 or 26
  self.spots = { { at = -1, box = { x, top, BACK + 10, 32 } }, { at = 0, box = { x, y, w, tall } } }
  D.button(T("report.back"), x, top + 6, BACK, 20, self.at == -1)
  lg.setFont(App.fonts.normal)
  color(C.text)
  lg.print(T(self.what.title), x + BACK + 12, top + 8)
  self:drawField(x, y, w, tall)
  y = y + tall + 8
  local n = #BUTTONS
  local bw = math.floor((w - (n - 1) * 8) / n)
  for i, name in ipairs(BUTTONS) do
    local bx = x + (i - 1) * (bw + 8)
    self.spots[#self.spots + 1] = { at = i, box = { bx, y, bw, tall } }
    D.button(T("channel." .. name), bx, y, bw, tall, self.at == i, name == "save")
  end
  y = y + tall + 8
  lg.setFont(small)
  local asks = self.what.asks(self.edit.text)
  local said = self.title:message()
  local text = self.wrong and T(self.wrong) or said or asks or T("channel.wrong")
  color((self.wrong or not asks) and C.red or said and C.green or C.cyan)
  lg.printf(text, x, y, w)
  local _, lines = small:getWrap(text, w)
  y = y + #lines * small:getHeight() + 8
  color(C.mute)
  View.scissor(x, y, w, math.max(0, bottom + 38 - y))
  local keys = Keys.here() and T("channel.keys", Input.tell("primary")) .. "\n\n" or ""
  lg.printf(keys .. self.what.about, x, y, w)
  View.scissor()
end

return P
