-- The quest counter of a Tamer Union (Dawn and Dusk): take a quest, give it up, report it. The rules are in
-- src/union.lua.
local T = require("src.lang").text
local Input = require("src.core.input")
local Sound = require("src.sound")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local App = require("src.app")
local Union = function() return require("src.union").of(App.content) end
local Page = require("src.ui.unionpage")

local C = {}
C.__index = C
local ASK = { begin = "union.begin", cancel = "union.cancel", report = "union.report" }

-- kind: whose quests they are; done() is called when the player leaves
function C.new(kind, done)
  local self = setmetatable({ done = done, page = Page.new(kind), answer = 1 }, C)
  self.page:refresh()
  return self
end

function C:enter()
  Input.padVisible = false
  Sound.scene("counter")
end

-- What can be done with the chosen one: "begin", "cancel", "report", or nil and why not
function C:act()
  local row = self.page.list:current()
  if not row then return nil end
  if row.q.state == "active" then
    if row.q.ready then return "report" end
    if Union().isMain(App.content, row.q.quest) then return nil, T("union.main") end
    return "cancel"
  elseif row.q.state == "open" then
    if Union().active(App.state, App.content) then return nil, T("union.one") end
    return "begin"
  end
  return nil, row.q.state == "done" and T("union.isdone") or T("union.nobody")
end

function C:confirm()
  local act, why = self:act()
  if not self.asking then
    self.note, self.asking, self.answer = why, act, 1
    return
  end
  self.asking = nil
  if self.answer == 2 or not act then return end
  local st, content, q = App.state, App.content, self.page.list:current().q.quest
  if act == "begin" then
    Union().begin(st, content, q.id)
    self.note = T("union.accepted")
  elseif act == "cancel" then
    Union().cancel(st, content)
    self.note = T("union.cancelled")
  elseif Union().report(st, content) then
    self.note = T("union.complete")
  end
  self.page:refresh()
end

function C:leave()
  Scenes.pop()
  if self.done then self.done() end
end

function C:pressed(a, isRepeat)
  if self.asking then
    if a == "left" or a == "right" or a == "up" or a == "down" then
      self.answer = 3 - self.answer
    elseif isRepeat then
      return
    elseif a == "primary" then
      self:confirm()
    elseif a == "secondary" or a == "menu" then
      self.asking = nil
    end
    return
  end
  if a == "up" or a == "down" then
    self.page:pressed(a)
    self.note = nil
  elseif isRepeat then
    return
  elseif a == "primary" then
    self:confirm()
  elseif a == "secondary" or a == "menu" then
    self:leave()
  end
end

function C:choose(i)
  self.answer = i
  self:confirm()
end

function C:pointer(x, y)
  for _, r in ipairs(self.rects or {}) do
    if Layout.holds(r, x, y) then return self[r.call](self, r.arg) end
  end
  if not self.asking and self.page:pointer(x, y) then self:confirm() end
end

function C:button(label, x, y, w, on, call, arg)
  self.rects[#self.rects + 1] = { x, y, w, 22, call = call, arg = arg }
  Skin.button(label, x, y, w, on)
end

function C:draw()
  self.t = (self.t or 0) + love.timer.getDelta()
  local x, y, w, h, back = Skin.page(
    T("menu.quests"),
    Skin.keys("primary", "choose", "secondary", "leave"),
    self.note,
    T("union.title"),
    self.t
  )
  self.rects = { { back[1], back[2], back[3], back[4], call = "leave" } }
  self.page:draw(x, y, w, h, not self.asking)
  if self.asking then
    local bw, bx, by = 300, x + (w - 300) / 2, y + h / 2 - 34
    Skin.card("blue", bx, by, bw, 68)
    G.text(T(ASK[self.asking]), bx + 10, by + 8, nil, App.fonts.small)
    self:button(T("yes"), bx + 10, by + 36, 136, self.answer == 1, "choose", 1)
    self:button(T("no"), bx + 154, by + 36, 136, self.answer == 2, "choose", 2)
  end
end

return C
