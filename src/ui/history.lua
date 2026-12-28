-- The version history in the launcher: a list of all versions, beside it what has changed in the chosen one, and above
-- where new ones come from. It takes the place of the games, like the saves of a game (src/ui/slots.lua). Only the
-- notes of the chosen version are in memory.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local App = require("src.app")
local Version = require("src.version")
local Update = require("src.update")
local ChannelPage = require("src.ui.channelpage")
local Layout = require("src.ui.layout")
local List = require("src.ui.list")
local Notes = require("src.ui.notes")
local D = require("src.ui.launch")
local C, color = D.C, D.color
local lg = love.graphics

local H = {}
H.__index = H
local STEP, PAD, BACK, CHANNEL, LIST = 36, 12, 64, 130, 104
local REST = 0.15 -- seconds a version is chosen before its notes are read: not those one only passes by

-- title: the launcher (src/scenes/title.lua)
function H.new(title)
  local self = setmetatable({ title = title, at = "list" }, H) -- at: "list", "notes", "channel"
  self.channel = Update.available() and Update.get() or nil
  local now, rows = Version.now(), {}
  for i, v in ipairs(Version.list) do
    rows[i] = { label = v.version or now or T("history.open"), version = v }
  end
  self.list = List.new(rows)
  self:read()
  title.dragged = function(_, kind, _, _, dy)
    if kind == "move" and self.notes then self.notes:scroll(-dy) end
  end
  return self
end

function H:close()
  self.notes, self.title.dragged = nil, nil
end
function H:refresh() end

function H:leave()
  self:close()
  self.title.slots = nil
end

function H:openChannel()
  local title = self.title
  self:close()
  title:say(nil)
  title.slots = ChannelPage.new(title, function()
    title.slots = H.new(title)
    title.slots.at = "channel"
  end)
end

-- The notes of the chosen version
function H:read()
  self.due = nil
  self.notes = Notes.new(Version.notes(self.list:current().version) or T("history.empty"))
end

-- Another version is chosen
function H:chosen()
  self.notes, self.due = nil, self.title.t + REST
end

function H:pressed(a)
  if a == "menu" or a == "secondary" and self.at ~= "notes" then return self:leave() end
  if self.at == "channel" then
    if a == "primary" then return self:openChannel() end
    if a == "down" or a == "left" then self.at = "list" end
  elseif self.at == "notes" then
    if a == "up" or a == "down" then
      if self.notes then self.notes:scroll(a == "up" and -STEP or STEP) end
    elseif a == "left" or a == "secondary" then
      self.at = "list"
    end
  elseif a == "up" or a == "down" then
    if self.list:move(a == "up" and -1 or 1) then
      self:chosen()
    elseif a == "up" and self.channel then
      self.at = "channel"
    end
  elseif a == "right" or a == "primary" then
    self.at = "notes"
  end
end

function H:pointer(x, y)
  if self.back and Layout.holds(self.back, x, y) then return self:leave() end
  if self.way and Layout.holds(self.way, x, y) then return self:openChannel() end
  local again = self.list:click(x, y)
  if again ~= nil then self.at = "list" end
  if again == false then self:chosen() end
end

-- The way back, the title and the update channel, from x on, w wide
function H:drawHead(x, top, w)
  self.back = { x, top, BACK + 10, 32 }
  D.button(T("slots.games"), x, top + 6, BACK, 20)
  lg.setFont(App.fonts.normal)
  color(C.text)
  lg.print(T("history.title"), x + BACK + 12, top + 8)
  if not self.channel then return end
  local bx, from = x + w - CHANNEL, x + BACK + 24 + App.fonts.normal:getWidth(T("history.title"))
  self.way = { bx - 6, top, CHANNEL + 6, 32 }
  D.button(T("channel.title"), bx, top + 6, CHANNEL, 20, self.at == "channel")
  if bx - from <= 60 then return end
  lg.setFont(App.fonts.small)
  color(C.mute)
  local shown = self.channel:gsub("^https?://", ""):gsub("^[^/@]+@", "") -- without a login
  lg.printf((Layout.fit(shown, bx - from - 10, App.fonts.small)), from, top + 10, bx - from - 10, "right")
end

-- Between the y of the launcher's head and `bottom`
function H:draw(top, bottom)
  local w, t = math.min(620, View.w - 24), self.title
  local x, y = math.floor((View.w - w) / 2), top + 32
  local h = bottom - y
  self:drawHead(x, top, w)
  color(C.card)
  lg.rectangle("fill", x, y, w, h, 7, 7)
  color(self.at == "notes" and C.cyan or C.line)
  lg.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 7, 7)
  if self.due and t.t >= self.due then self:read() end
  self.list:draw(x + PAD, y + PAD, LIST, h - 2 * PAD, self.at == "list")
  local nx = x + PAD + LIST + 16
  color(C.line)
  lg.rectangle("fill", nx - 8, y + PAD, 1, h - 2 * PAD)
  if self.notes then self.notes:draw(nx, y + PAD, x + w - PAD - nx, h - 2 * PAD) end
  lg.setFont(App.fonts.small)
  local text, tone = t:message()
  color(text and tone or C.mute)
  local hint = Input.hint("secondary")
  lg.printf(text or hint and Input.named(hint, T("key.back")) or "", x, bottom + 10, w, "center")
end

return H
