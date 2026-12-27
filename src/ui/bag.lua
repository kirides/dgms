-- Menu pages for items: the bag (use things) and equipment. A page has pressed(action) -> true when it used the action,
-- pointer(x, y), draw(x, y, w, h) and, for the header, hint() and note; src/scenes/menu.lua shows it.
local T = require("src.lang").text
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local G = require("src.gfx")
local App = require("src.app")
local St = require("src.state")
local Scenes = require("src.core.scenes")
local Items = require("src.items")
local Combat = require("src.combat")
local List = require("src.ui.list")
local Icons = require("src.ui.icons")
local Text = require("src.ui.itemtext")

local function everyone()
  local out = {}
  for _, l in ipairs({ App.state.party, App.state.reserve }) do
    for _, m in ipairs(l) do
      out[#out + 1] = m
    end
  end
  return out
end

-- A Digimon with HP and MP, as a row of h px; marked: lit up. In a narrow row of 33 px or more the name stands above
-- the bars, else to the left.
local function drawMember(m, x, y, w, h, marked)
  local c = marked and Skin.colours.memberOn or Skin.colours.member
  love.graphics.setColor(c.edge)
  love.graphics.rectangle("fill", x, y, w, h, 4, 4)
  love.graphics.setColor(c.fill)
  love.graphics.rectangle("fill", x + 1.5, y + 1.5, w - 3, h - 3, 3, 3)
  Skin.face(m.id, x + 16, y + h / 2, 12, m.hp > 0)
  local side = w >= 320 or h < 33
  local gw = side and math.min(80, math.floor((w - 126) / 2)) or (w - 44) / 2
  local small, tiny = App.fonts.small, App.fonts.tiny
  local name, f = Layout.fit(m.name, side and w - 2 * gw - 50 or w - 38, side and small or tiny, tiny)
  G.text(name, x + 33, y + (side and Layout.middle(0, h, f) or h < 36 and 1 or 2.5), nil, f)
  local gx, gy = side and x + w - 2 * gw - 12 or x + 33, y + (side and 6 or h < 36 and 13.5 or 16)
  Skin.gauge(T("stat.hp"), m.hp, m.stats.hp, gx, gy, gw, Skin.colours.hp)
  Skin.gauge(T("stat.sp"), m.sp, m.stats.sp, gx + gw + 6, gy, gw - 2, Skin.colours.mp)
end

local inside = Layout.holds

-- The bag ---------------------------------------------------------------------
local Bag = {}
Bag.__index = Bag
-- field: the scene one is in, for the things that lead somewhere
function Bag.new(field)
  local self = setmetatable({ list = List.new(nil, true), who = 1, field = field }, Bag)
  self:refresh()
  return self
end

function Bag:refresh()
  local st = App.state
  self.list:set(Text.bag(st, App.content, nil, nil, function(id, it)
    if it.plate then return false end
    if it.category ~= "use" then return true end
    if it.effect == "gate" then return not self:canGate() end
    for _, m in ipairs(everyone()) do
      if Items.helps(it, m) then return false end
    end
    return true
  end))
end

function Bag:canGate() return self.field ~= nil and self.field:canGate() end
local function isGate(row) return row and App.content.items[row.id].effect == "gate" end

-- Those the item reaches when it is aimed at m: neighbours only among the fighters, who stand in places.
local function reached(it, m)
  if not m.place then return { m } end
  return Combat.reach(App.state.party, it, m)
end

function Bag:use()
  local row, m = self.list:current(), everyone()[self.who]
  local it = App.content.items[row.id]
  local results = m and Items.use(App.state, App.content, row.id, reached(it, m))
  self.note = results and T("bag.used", row.label) or T("bag.useless")
  self:refresh()
  if Items.count(App.state, row.id) < 1 then self.aiming = false end
end

-- A Bug Plate: by hand where the game has that, else with one press
function Bag:repair(id)
  local content, Special = App.content, require(App.content.game.special)
  local by = content.restoration
  local hand = by and not by.instant and by.plates[id]
  if hand and Special.cleanable(App.state, content, id) then
    return Scenes.push(require("src.scenes.restore").new(id, function(percent, points)
      local ok, what, better = Special.repaired(App.state, content, id, percent)
      Items.points(App.state, points)
      self.note = ok and T(better and "bag.better" or "bag.cleaned", content.items[what].name) or T("bag.broken")
      self:refresh()
    end))
  end
  local ok, what = Special.clean(App.state, content, id)
  self.note = ok and T("bag.cleaned", content.items[what].name) or T("bag.notool")
  self:refresh()
end

function Bag:pressed(a)
  local row = self.list:current()
  if self.aiming and isGate(row) then -- nobody to choose, only yes or no
    if a == "primary" then
      self.aiming = false
      Scenes.pop()
      self.field:gate(row.id)
    elseif a == "secondary" or a == "menu" then
      self.aiming = false
    end
    return true
  end
  if self.aiming then
    local n = #everyone()
    if a == "up" then
      self.who = (self.who - 2) % n + 1
    elseif a == "down" then
      self.who = self.who % n + 1
    elseif a == "primary" then
      self:use()
    elseif a == "secondary" or a == "menu" then
      self.aiming, self.note = false, nil
    end
    return true
  end
  if a == "up" or a == "down" then
    self.list:move(a == "up" and -1 or 1)
    self.note = nil
    return true
  end
  if a == "primary" then
    if isGate(row) then
      if self:canGate() then
        self.aiming, self.note = true, nil
      else
        self.note = T(App.content.game.gate and "bag.town" or "bag.useless")
      end
    elseif row and App.content.items[row.id].category == "use" and #everyone() > 0 then
      self.aiming, self.note, self.who = true, nil, math.min(self.who, #everyone())
    elseif row and App.content.items[row.id].plate then
      self:repair(row.id)
    end
    return true
  end
  return false
end

function Bag:pointer(x, y)
  for i, r in ipairs(self.rects or {}) do
    if inside(r, x, y) then
      self.who = i
      if self.aiming then self:use() end
      return
    end
  end
  local again = self.list:click(x, y)
  if again == false then
    self.aiming, self.note = false, nil
  elseif again then
    self:pressed("primary")
  end
end

function Bag:hint()
  local row = self.list:current()
  if self.aiming and isGate(row) then
    return T("bag.gate") .. "\n" .. Skin.keys("primary", "use", "secondary", "back")
  end
  if self.aiming then return T("bag.who") .. "\n" .. Skin.keys("primary", "use", "secondary", "back") end
  return row and App.content.items[row.id].category == "use" and T("bag.select") .. "\n" .. Skin.keys("primary", "use")
    or T("bag.select")
end

function Bag:draw(x, y, w, h)
  local lw = math.min(260, math.floor(w * 0.42))
  self.list:draw(x, y, lw, h, not self.aiming)
  self.rects = {}
  local row, dx = self.list:current(), x + lw + 12
  if not row then
    G.text(T("bag.empty"), x + 10, y + 8, nil, App.fonts.normal)
    return
  end
  local it = App.content.items[row.id]
  local use, all = it.category == "use" and it.effect ~= "gate", everyone()
  local pair = h < 262 and #all > 3 and x + w - dx > 320 -- on a phone two beside each other
  local step = (pair or use and x + w - dx < 320 and h >= 114 + #all * 39) and 39 or 30
  local rows = use and (pair and math.ceil(#all / 2) or #all) * step or 0
  local ch = math.min(h - rows - (use and 6 or 0), use and 100 or 160)
  Text.card(it, dx, y, x + w - dx, ch)
  if use then
    local lit = {}
    if self.aiming and all[self.who] then
      for _, m in ipairs(reached(it, all[self.who])) do
        lit[m] = true
      end
    end
    for i, m in ipairs(all) do
      local r = { dx, y + ch + 8 + (i - 1) * step, x + w - dx, step - (step > 30 and 3 or 2) }
      if pair then
        local half = math.floor((r[3] + 6) / 2)
        r = { dx + (i - 1) % 2 * half, y + ch + 8 + math.floor((i - 1) / 2) * step, half - 6, r[4] }
      end
      self.rects[i] = r
      drawMember(m, r[1], r[2], r[3], r[4], lit[m])
    end
  end
end

-- Equipment -------------------------------------------------------------------
local Gear = {}
Gear.__index = Gear
local VALUES = { { "atk", "stat.atk" }, { "def", "stat.def" }, { "spirit", "stat.spirit" }, { "spd", "stat.spd" } }
local SLOTS = { { "weapon", "gear.weapon" }, { "armor", "gear.armor" }, { "ring", "gear.ring" } }
function Gear.new() return setmetatable({ who = 1, list = List.new(nil, true) }, Gear) end

-- Three steps: choose who, then the slot, then the piece.
function Gear:slots()
  local m, rows = everyone()[self.who], {}
  local none = nil
  if App.content.itemIcon then none = false end -- keeps the room of an icon
  for i = 1, #(App.content.game.slots or SLOTS) do
    local s = SLOTS[i]
    local id = m and m.equip and m.equip[s[1]]
    rows[#rows + 1] = {
      label = T(s[2]),
      right = id and App.content.items[id].name or "-",
      slot = s[1],
      id = id,
      icon = Icons.item(id) or Icons.category(s[1]) or none,
    }
  end
  if App.content.game.autoGear then
    rows[#rows + 1] = { label = T("gear.auto"), icon = none, all = "auto" }
    rows[#rows + 1] =
      { label = T("gear.clear"), icon = none, all = "clear", dim = not (m and m.equip and next(m.equip)) }
  end
  return rows
end

-- Puts on the best there is, or takes everything off
function Gear:whole(how)
  local m, slots = everyone()[self.who], App.content.game.slots
  if how == "auto" then
    Items.strongest(App.state, App.content, m, slots, St.refresh)
  else
    for _, slot in ipairs(slots) do
      Items.wear(App.state, App.content, m, slot, nil, St.refresh)
    end
  end
  m.hp, m.sp = math.min(m.hp, m.stats.hp), math.min(m.sp, m.stats.sp)
  self:enter(2)
end

function Gear:pieces()
  local m, st, rows =
    everyone()[self.who], App.state, { { label = T("gear.off"), icon = App.content.itemIcon and false } }
  for _, r in ipairs(Text.bag(st, App.content, { [self.slot] = true })) do
    if
      r.id
      and Items.canWear(App.content, m, r.id)
      and (Items.free(st, r.id) > 0 or m.equip and m.equip[self.slot] == r.id)
    then
      r.right = "x" .. Items.free(st, r.id)
      rows[#rows + 1] = r
    end
  end
  return rows
end

function Gear:enter(step)
  self.step = step
  if step == 2 then
    self.list:set(self:slots())
  elseif step == 3 then
    self.pick = List.new(self:pieces(), true)
    self.pick.sel = #self.pick.rows > 1 and 2 or 1
  end
end

function Gear:pressed(a)
  local n = #everyone()
  if n == 0 or not App.content.items then return false end
  if a == "up" or a == "down" then
    local by = a == "up" and -1 or 1
    if self.step == 3 then
      self.pick:move(by)
    elseif self.step == 2 then
      self.list:move(by)
    else
      self.who = (self.who - 1 + by) % n + 1
    end
    return true
  elseif a == "primary" then
    if not self.step then
      self:enter(2)
    elseif self.step == 2 then
      local row = self.list:current()
      if row.all then
        self:whole(row.all)
      else
        self.slot = row.slot
        self:enter(3)
      end
    else
      local m = everyone()[self.who]
      Items.wear(App.state, App.content, m, self.slot, self.pick:current().id, St.refresh)
      m.hp, m.sp = math.min(m.hp, m.stats.hp), math.min(m.sp, m.stats.sp)
      self:enter(2)
    end
    return true
  elseif (a == "secondary" or a == "menu") and self.step then
    if self.step == 3 then
      self:enter(2)
    else
      self.step = nil
    end
    return true
  end
  return self.step ~= nil -- left and right change the page only from the first step
end

function Gear:pointer(x, y)
  for i, r in ipairs(self.rects or {}) do
    if inside(r, x, y) then
      self.who = i
      self:enter(2)
      return
    end
  end
  if self.step == 3 then
    local again = self.pick:click(x, y)
    if again then
      self:pressed("primary")
    elseif again == nil then
      self:enter(2)
    end
  elseif self.list:click(x, y) ~= nil then
    self:enter(2)
    self:pressed("primary")
  end
end

function Gear:hint()
  return T(self.step == 3 and "gear.wear" or self.step and "gear.change" or "gear.check")
    .. "\n"
    .. Skin.keys("primary", self.step == 3 and "wear" or "choose", "secondary", "back")
end

function Gear:draw(x, y, w, h)
  local all, lw = everyone(), math.min(210, math.floor(w * 0.34))
  self.rects = {}
  if #all == 0 then
    G.text(T("nothing"), x, y, nil, App.fonts.normal)
    return
  end
  self.who = math.min(self.who, #all)
  local step = math.min(39, math.floor((h + 3) / #all))
  self.rects = Layout.column(#all, x, y, lw, step - 3, 3)
  for i, m in ipairs(all) do
    local r = self.rects[i]
    drawMember(m, r[1], r[2], r[3], r[4], i == self.who)
  end
  local m, dx = all[self.who], x + lw + 12
  local dw = x + w - dx
  if self.step ~= 3 then self.list:set(self:slots()) end
  local slots = #self.list.rows * List.row() + 2 * List.FRAME
  self.list:draw(dx, y, dw, slots, self.step == 2)
  local yy, cell = y + slots + 6, math.floor(dw / 4)
  if App.content.game.autoGear then
    yy = self:compare(m, dx, yy, dw)
  else
    self:values(m, dx, yy, cell)
    yy = yy + 19
  end
  local shown, room = self.list:current(), y + h - yy
  if self.step == 3 then
    local ph = math.min(5 * List.row() + 2 * List.FRAME, math.floor(room * 0.5))
    self.pick:draw(dx, yy, dw, ph, true)
    yy, room = yy + ph + 6, room - ph - 6
    shown = self.pick:current()
  end
  local it = shown and shown.id and App.content.items[shown.id]
  if it then Text.card(it, dx, yy, dw, math.min(room, 130)) end
end

-- The values as they are, and as they would be with the piece the cursor is on
function Gear:compare(m, x, y, w)
  local small, own = App.fonts.small, App.known(VALUES)
  local step, first = math.floor((w - 100) / #own), x + 100
  local at = self.step == 3 and self.pick:current()
  local new = at and Items.try(App.content, m, self.slot, at.id)
  Skin.card("green", x, y, w, new and 58 or 42)
  G.text(T("gear.now"), x + 9, y + 22, nil, small)
  if new then G.text(T("gear.then"), x + 9, y + 38, nil, small) end
  for i, s in ipairs(own) do
    local rx, now = first + (i - 1) * step, m.stats[s[1]] or 0
    local function right(text, ry, color) G.text(text, rx + step - 12 - small:getWidth(text), ry, color, small) end
    right(T(s[2]), y + 6, Skin.colours.title)
    right(tostring(now), y + 22)
    if new then
      local v = new[s[1]] or 0
      right(tostring(v), y + 38, v > now and Skin.colours.bonus or v < now and Skin.colours.worse or nil)
    end
  end
  return y + (new and 64 or 48)
end

function Gear:values(m, dx, yy, cell)
  for i, s in ipairs(App.known(VALUES)) do
    local tx = dx + 2 + (i - 1) * cell
    Skin.label(T(s[2]), tx, yy)
    local more = m.gear and m.gear[s[1]] or 0
    G.text(tostring((m.stats[s[1]] or 0) - more), tx + 28, yy, nil, App.fonts.small)
    if more ~= 0 and cell >= 84 then G.text(("%+d"):format(more), tx + 52, yy, Skin.colours.bonus, App.fonts.small) end
  end
end

return { Bag = Bag, Gear = Gear }
