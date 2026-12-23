-- The saves of one game in the launcher: a card for each with name, place, time and team, and what can be done with it.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local G = require("src.gfx")
local App = require("src.app")
local Library = require("src.library")
local Saves = require("src.saves")
local Pick = require("src.ui.filepick")
local D = require("src.ui.launch")
local C, color, button = D.C, D.color, D.button
local lg = love.graphics

local S = {}
S.__index = S
local CARD, GAP = 55, 6

-- title: the launcher (src/scenes/title.lua); g: { game, saves }; slot: the one to begin with
function S.new(title, g, slot)
  local self = setmetatable({ title = title, g = g, sel = 1, act = 1, top = 0, spots = {} }, S)
  local ok, content = pcall(Library.open, g.game)        -- for the names and pictures of the team
  if ok then self.content = content end
  local newest = slot or g.save and g.save.slot
  self:refresh()
  for i, s in ipairs(self.g.saves) do if s.slot == newest then self.sel = i end end
  return self
end
function S:close()
  if self.content and self.content.close then self.content.close() end
  self.content = nil
end
function S:refresh() self.sel = math.max(1, math.min(self.sel, #self.g.saves + 1)) end

function S:current() return self.g.saves[self.sel] end

local function clock(seconds) return ("%d:%02d"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60) end

function S:export(save)
  local t = self.title
  local bytes, name = Saves.export(save)
  local ok = Pick.save(T("slots.exporttitle"), T("slots.exporttype"), Saves.ENDING, name, function(path, why)
    if not path then return t:say(T("slots.exportfailed", tostring(why)), true) end
    if not path:match("%.[%w]+$") then path = path .. "." .. Saves.ENDING end
    local fine, wrong = Library.writeFile(path, bytes)
    if fine then t:say(T("slots.exported", (path:match("[^/\\]+$") or path))) else t:say(T("slots.exportfailed", tostring(wrong)), true) end
  end)
  if ok then return end
  love.filesystem.createDirectory("exports")             -- no dialog here: into the save folder, and show it
  if not love.filesystem.write("exports/" .. name, bytes) then return t:say(T("slots.exportfailed2"), true) end
  t:say(T("slots.exportedto", love.filesystem.getSaveDirectory()) .. "/exports/" .. name)
  pcall(love.system.openURL, "file://" .. love.filesystem.getSaveDirectory() .. "/exports")
end

function S:showBackups(slot)
  local t, rows = self.title, {}
  for _, b in ipairs(Saves.backups(self.g.game.id)) do
    if not slot or b.slot == slot then
      rows[#rows + 1] = { label = ("%s  %s, %s"):format(b.made, b.name, clock(b.time)), right = T("slots.slot", b.slot), act = function()
        local n = Saves.duplicate(b)
        t:refresh(); self:select(n)
        t:say(n and T("slots.restored", n) or T("slots.notrestored"), not n)
      end }
    end
  end
  if #rows == 0 then return t:say(T("slots.nobackups")) end
  t:ask(T("slots.backups"), T("slots.restore"), rows)
end

function S:select(slot) for i, s in ipairs(self.g.saves) do if s.slot == slot then self.sel = i end end end

-- What can be done with the chosen card
function S:actions()
  local t, g, save = self.title, self.g, self:current()
  if not save then
    return { { T("slots.newgame"), function() t:play(g.game, true) end }, { T("launch.importsave"), function() t:askSave() end },
      { T("slots.backups"), function() self:showBackups() end }, { T("slots.readagain"), function() t:readAgain(g.game) end } }
  end
  return {
    { T("launch.continue"), function() t:play(g.game, false, save.slot) end },
    { T("slots.export"), function() self:export(save) end },
    { T("slots.backup"), function() local ok = Saves.keep(g.game.id, save.slot); t:say(ok and T("slots.backedup") or T("slots.notbackedup"), not ok) end },
    { T("slots.backups"), function() self:showBackups(save.slot) end },
    { T("slots.copy"), function() local n = Saves.duplicate(save); t:refresh(); self:select(n); t:say(n and T("slots.copied", n) or T("slots.notcopied"), not n) end },
    { T("slots.delete"), function()
      t:ask(T("slots.deletetitle", save.slot), T("slots.deleteask", save.name, clock(save.time)), { { label = T("slots.delete"), act = function()
        local ok = Saves.remove(save); t:refresh(); t:say(ok and T("slots.deleted") or T("slots.notdeleted"), not ok)
      end } })
    end } }
end

function S:back() self:close(); self.title.slots = nil end

function S:pressed(a)
  local list = self:actions()
  if a == "secondary" or a == "menu" then
    if self.inside then self.inside = nil else self:back() end
  elseif a == "left" then self.inside = nil
  elseif a == "right" then if not self.inside then self.inside, self.act = true, 1 end
  elseif a == "up" or a == "down" then
    local by = a == "up" and -1 or 1
    if self.inside then self.act = (self.act - 1 + by) % #list + 1
    else self.sel, self.act = (self.sel - 1 + by) % (#self.g.saves + 1) + 1, 1 end
    self.title:say(nil)
  elseif a == "primary" then self.title:say(nil); list[self.act][2]() end
end

function S:pointer(x, y)
  for _, r in ipairs(self.spots) do
    if x >= r[1] and x < r[1] + r[3] and y >= r[2] and y < r[2] + r[4] then
      if r.back then return self:back() end
      if r.sel then self.sel, self.act, self.inside = r.sel, 1, nil; return self.title:say(nil) end
      self.act, self.inside = r.act, true
      return self:pressed("primary")
    end
  end
end

function S:card(i, x, y, w)
  local save, on, small = self.g.saves[i], i == self.sel, App.fonts.small
  local tint = D.vivid(self.g.game.tint or C.line)
  if on then color(self.inside and tint or C.orange, 0.5); lg.rectangle("fill", x - 2, y - 2, w + 4, CARD + 4, 8, 8) end
  color(C.card); lg.rectangle("fill", x, y, w, CARD, 6, 6)
  color(tint, on and 0.4 or 0.2); lg.rectangle("fill", x, y, w, CARD, 6, 6)
  color(on and C.text or C.line); lg.rectangle("line", x + 0.5, y + 0.5, w - 1, CARD - 1, 6, 6)
  if not save then
    lg.setFont(App.fonts.normal); color(C.text); lg.printf(T("slots.new"), x, y + 19, w, "center")
    return
  end
  color(tint); D.hexagon("fill", x + 18, y + 18, 11)
  lg.setFont(small); lg.setColor(0.05, 0.06, 0.1); lg.printf(save.slot, x + 6, y + 12, 25, "center")
  local spots = math.min(3, #save.team)
  local tw = spots * 44 + 6                              -- the team at the right, each over its level
  for k = 1, spots do
    local m, c = save.team[k], self.content
    local cx = x + w - tw + (k - 0.5) * 44
    lg.setColor(0, 0, 0, 0.3); lg.ellipse("fill", cx, y + 40, 13, 4)
    local species = c and c.species[m.id]
    if species then
      local walker = species.walker and c.fieldSprite and c.fieldSprite(species.walker)
      if walker then
        local s = math.min(1, 38 / walker.h)
        lg.push(); lg.translate(cx, y + 41); lg.scale(s); G.fieldSprite(walker, on and 15 or 7, self.title.t * 60, 0, 0); lg.pop()
      else G.digimon(c, m.id, cx, y + 41, 32) end
    end
    lg.setFont(App.fonts.tiny); color(C.mute); lg.printf(T("lv", (m.level or "?")), cx - 22, y + 43.5, 44, "center")
  end
  local free = w - tw - 40
  local font = App.fonts.normal:getWidth(save.name) <= free - 50 and App.fonts.normal or small
  G.text(save.name, x + 34, y + 6, C.text, font)
  G.text(clock(save.time), x + 34 + free - small:getWidth(clock(save.time)), y + 8, C.gold, small)
  lg.setFont(small); color(C.text, 0.85); lg.print(small:getWrap(save.place or "", free) <= free and save.place or "", x + 34, y + 24)
  color(C.mute); lg.print(save.saved and os.date("%Y-%m-%d %H:%M", save.saved) or "", x + 34, y + 38)
end

-- Between the y of the launcher's head and `bottom`
function S:draw(top, bottom)
  local W, small, t = View.w, App.fonts.small, self.title
  local w = math.min(760, W - 24)
  local x, aw = math.floor((W - w) / 2), math.min(170, math.floor(w * 0.3))
  local lw, y = w - aw - 14, top + 32
  self.spots = {}
  local bw = 64
  self.spots[1] = { x, top, bw + 10, 32, back = true }
  button(T("slots.games"), x, top + 6, bw, 20, false, true)
  lg.setFont(App.fonts.normal); color(D.mix(D.vivid(self.g.game.tint or C.line), { 1, 1, 1 }, 0.45)); lg.print(self.g.game.title, x + bw + 12, top + 8)
  local n, fit = #self.g.saves + 1, math.floor((bottom - y + GAP) / (CARD + GAP))
  self.top = math.max(0, self.sel - fit, math.min(self.top, self.sel - 1, n - fit))
  for i = self.top + 1, math.min(n, self.top + fit) do
    local cy = y + (i - self.top - 1) * (CARD + GAP)
    self.spots[#self.spots + 1] = { x, cy, lw, CARD, sel = i }
    self:card(i, x, cy, lw)
  end
  if n > fit then
    local h = fit * (CARD + GAP) - GAP
    color(C.cyan, 0.6); lg.rectangle("fill", x + lw + 4, y + h * self.top / n, 3, h * fit / n, 1, 1)
  end
  local list = self:actions()
  local step = Input.touchMode and math.min(38, math.floor((bottom - y) / #list)) or 28
  for i, a in ipairs(list) do
    local ay = y + (i - 1) * step
    self.spots[#self.spots + 1] = { x + lw + 14, ay, aw, step - 4, act = i }
    button(a[1], x + lw + 14, ay, aw, step - 5, i == self.act and (self.inside or i == 1), true)
  end
  lg.setFont(small)
  local text = t.work and t.work.label .. " ..." or t.note
  color(t.work and C.cyan or not t.note and C.mute or t.bad and C.red or C.green)
  lg.printf(text or Input.device ~= "touch" and T("slots.hint") or "", x, bottom + 10, w, "center")
end

return S
