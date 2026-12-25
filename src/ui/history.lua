-- The version history in the launcher: every version and what has changed in it, and where new ones come from. It takes the place of the games,
-- like the saves of a game (src/ui/slots.lua).
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local App = require("src.app")
local Version = require("src.version")
local Update = require("src.update")
local ChannelPage = require("src.ui.channelpage")
local Layout = require("src.ui.layout")
local D = require("src.ui.launch")
local C, color = D.C, D.color
local lg = love.graphics

local H = {}
H.__index = H
local STEP, PAD, BACK, CHANNEL = 24, 12, 64, 130

-- title: the launcher (src/scenes/title.lua)
function H.new(title)
  local self = setmetatable({ title = title, pos = 0, most = 0, now = Version.now() }, H)
  self.channel = Update.available() and Update.get() or nil
  return self
end

function H:openChannel()
  local title = self.title
  title:say(nil)
  title.slots = ChannelPage.new(title, function()
    title.slots = H.new(title)
    title.slots.onChannel = true
  end)
end

function H:close() end
function H:refresh() end

function H:pressed(a)
  if a == "up" or a == "down" then
    self.pos = Layout.clamp(self.pos + (a == "up" and -STEP or STEP), 0, self.most)
  elseif self.channel and (a == "left" or a == "right") then
    self.onChannel = a == "right"
  elseif a == "primary" and self.onChannel then
    self:openChannel()
  elseif a == "primary" or a == "secondary" or a == "menu" then
    self.title.slots = nil
  end
end

function H:pointer(x, y)
  if self.back and Layout.holds(self.back, x, y) then self.title.slots = nil end
  if self.way and Layout.holds(self.way, x, y) then self:openChannel() end
end

-- All versions from x, y on, w wide. Returns how high that is.
function H:drawList(x, y, w)
  local from, normal, small = y, App.fonts.normal, App.fonts.small
  for i, v in ipairs(Version.list) do
    if i > 1 then
      color(C.line, 0.6)
      lg.rectangle("fill", x, y + 2, w, 1)
      y = y + 10
    end
    lg.setFont(normal)
    color(i == 1 and C.orange or C.cyan)
    local version = v.version or self.now
    lg.print(version and T("history.version", version) or T("history.open"), x, y)
    lg.setFont(small)
    color(C.mute)
    y = y + normal:getHeight() + 4
    local changes = Version.changes(v)
    if #changes == 0 then
      lg.printf(T("history.empty"), x, y, w)
      y = y + small:getHeight() + 6
    end
    for _, text in ipairs(changes) do
      local _, lines = small:getWrap(text, w - 12)
      color(C.cyan)
      lg.rectangle("fill", x + 2, y + math.floor(small:getHeight() / 2) - 1, 3, 3)
      color(C.text)
      lg.printf(text, x + 12, y, w - 12)
      y = y + #lines * small:getHeight() + 4
    end
    y = y + 4
  end
  return y - from
end

-- Between the y of the launcher's head and `bottom`
function H:draw(top, bottom)
  local w, small, t = math.min(620, View.w - 24), App.fonts.small, self.title
  local x, y = math.floor((View.w - w) / 2), top + 32
  local h = bottom - y
  self.back = { x, top, BACK + 10, 32 }
  D.button(T("slots.games"), x, top + 6, BACK, 20, not self.onChannel)
  lg.setFont(App.fonts.normal)
  color(C.text)
  lg.print(T("history.title"), x + BACK + 12, top + 8)
  if self.channel then
    local bx, from = x + w - CHANNEL, x + BACK + 24 + App.fonts.normal:getWidth(T("history.title"))
    self.way = { bx - 6, top, CHANNEL + 6, 32 }
    D.button(T("channel.title"), bx, top + 6, CHANNEL, 20, self.onChannel)
    lg.setFont(small)
    color(C.mute)
    local shown = self.channel:gsub("^https?://", ""):gsub("^[^/@]+@", "") -- without a login
    if bx - from > 60 then
      lg.printf((Layout.fit(shown, bx - from - 10, small)), from, top + 10, bx - from - 10, "right")
    end
  end
  color(C.card)
  lg.rectangle("fill", x, y, w, h, 7, 7)
  color(C.line)
  lg.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 7, 7)
  local k, room = View.zoom(), h - 2 * PAD
  lg.setScissor(math.floor(x * k), math.floor((y + 2) * k), math.ceil(w * k), math.ceil((h - 4) * k))
  local all = self:drawList(x + PAD, y + PAD - self.pos, w - 2 * PAD - 6)
  lg.setScissor()
  self.most = math.max(0, all - room)
  self.pos = math.min(self.pos, self.most)
  if self.most > 0 then
    color(C.cyan, 0.6)
    lg.rectangle("fill", x + w - 7, y + PAD + room * self.pos / all, 3, room * room / all, 1, 1)
  end
  lg.setFont(small)
  local text, tone = t:message()
  color(text and tone or C.mute)
  local hint = Input.hint("secondary")
  lg.printf(text or hint and Input.named(hint, T("key.back")) or "", x, bottom + 10, w, "center")
end

return H
