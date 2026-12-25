-- Shop: buy and sell. The rules are in src/items.lua; this only shows them.
local T = require("src.lang").text
local Input = require("src.core.input")
local Sound = require("src.sound")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local App = require("src.app")
local Items = require("src.items")
local List = require("src.ui.list")
local Icons = require("src.ui.icons")
local Text = require("src.ui.itemtext")

local Shop = {}
Shop.__index = Shop
local TABS = { "shop.buy", "shop.sell" }
local WHY = { money = "shop.money", room = "shop.room", none = "shop.none", price = "shop.price" }

-- done() is called when the player leaves. Returns nil for a shop without goods.
function Shop.new(kind, done)
  local stock = Items.stock(App.state, App.content, kind, love.math.random)
  if not stock or stock.goods then return nil end -- farm goods: counter.lua
  local self = setmetatable({
    name = App.content.shops[kind].name,
    stock = stock,
    done = done,
    tab = 1,
    lists = { List.new(nil, true), List.new(nil, true) },
  }, Shop)
  self:refresh()
  return self
end

function Shop:enter()
  Input.padVisible = false
  Sound.scene("counter")
end

function Shop:refresh()
  local st, content, rows = App.state, App.content, {}
  local function add(ids)
    for _, id in ipairs(ids) do
      local it = content.items[id]
      if it then
        rows[#rows + 1] =
          { label = it.name, right = tostring(it.price), id = id, dim = it.price > st.money, icon = Icons.item(id) }
      end
    end
  end
  if self.stock.weapons then
    if self.stock.items then
      rows[#rows + 1] = { title = T("items.use") }
      add(self.stock.items)
    end
    for _, p in ipairs({ { "weapons", T("items.weapon") }, { "armor", T("items.armor") }, { "rings", T("items.ring") } }) do
      if #self.stock[p[1]] > 0 then
        rows[#rows + 1] = { title = p[2] }
        add(self.stock[p[1]])
      end
    end
  else
    add(self.stock)
  end
  self.lists[1]:set(rows)
  self.lists[2]:set(
    Text.bag(
      st,
      content,
      { use = true, weapon = true, armor = true, ring = true, bug = true, plate = true },
      function(id, it) return ("x%d   %d"):format(Items.free(st, id), it.sell or 0) end,
      function(id) return Items.free(st, id) < 1 end
    )
  )
end

function Shop:most(id)
  local st, it = App.state, App.content.items[id]
  if self.tab == 2 then return Items.free(st, id) end
  return math.min(Items.room(st, App.content, id), it.price > 0 and math.floor(st.money / it.price) or 99)
end

function Shop:confirm()
  local row = self.lists[self.tab]:current()
  if not row then return end
  if not self.amount then
    self.note = nil
    if self:most(row.id) < 1 then
      self.note =
        T(self.tab == 2 and WHY.none or (Items.room(App.state, App.content, row.id) < 1 and WHY.room or WHY.money))
      Sound.answer("no")
    else
      self.amount = 1
    end
    return
  end
  local ok, why = Items[self.tab == 1 and "buy" or "sell"](App.state, App.content, row.id, self.amount)
  self.note = ok and T(self.tab == 1 and "shop.bought" or "shop.sold", self.amount, row.label) or T(WHY[why])
  Sound.answer(ok and "pay" or "no")
  self.amount = nil
  self:refresh()
end

function Shop:leave()
  Scenes.pop()
  if self.done then self.done() end
end

function Shop:pressed(a, isRepeat)
  if self.amount then
    local most = self:most(self.lists[self.tab]:current().id)
    local by = ({ left = -1, right = 1, down = -10, up = 10 })[a]
    if by then
      -- one more than the most goes round to 1, and back
      if math.abs(by) == 1 then
        self.amount = (self.amount - 1 + by) % most + 1
      else
        self.amount = Layout.clamp(self.amount + by, 1, most)
      end
    elseif isRepeat then
      return
    elseif a == "primary" then
      self:confirm()
    elseif a == "secondary" or a == "menu" then
      self.amount = nil
    end
    return
  end
  if a == "up" or a == "down" then
    self.lists[self.tab]:move(a == "up" and -1 or 1)
    self.note = nil
  elseif isRepeat then
    return
  elseif a == "left" or a == "right" or a == "tab_prev" or a == "tab_next" then
    self.tab, self.note = 3 - self.tab, nil
    Sound.answer("turn")
  elseif a == "primary" then
    self:confirm()
  elseif a == "secondary" or a == "menu" then
    self:leave()
  end
end

function Shop:pointer(x, y)
  for _, r in ipairs(self.rects or {}) do
    if Layout.holds(r, x, y) then return self[r.call](self, r.arg) end
  end
  if self.amount then return end
  if self.lists[self.tab]:click(x, y) then self:confirm() end
end

function Shop:choose(tab)
  self.tab, self.amount, self.note = tab, nil, nil
end

function Shop:button(label, x, y, w, on, call, arg)
  local r = Skin.reach(x, y, w, 22)
  r.call, r.arg = call, arg
  self.rects[#self.rects + 1] = r
  Skin.button(label, x, y, w, on)
end

-- How a piece of equipment would change the stats of those who can wear it, as far as there is room above `bottom`
function Shop:drawWearers(it, x, y, w, bottom)
  local st, content, small = App.state, App.content, App.fonts.small
  for _, l in ipairs({ st.party, st.reserve }) do
    for _, m in ipairs(l) do
      if y + 14 > bottom then return end
      local ok, why = Items.canWear(content, m, it.id)
      local text
      local color = { 0.55, 0.6, 0.68 }
      if ok then
        local worn = m.equip and m.equip[it.category] and content.items[m.equip[it.category]]
        if worn == it then
          text, color = T("shop.wears"), { 0.6, 1, 0.7 }
        else
          local parts = {}
          for i = 1, 4 do
            local key, name = Text.STATS[i][1], T(Text.STATS[i][2])
            local d = (it.bonus[key] or 0) - (worn and worn.bonus[key] or 0)
            if d ~= 0 then parts[#parts + 1] = name .. " " .. (d > 0 and "+" or "") .. d end
          end
          text, color = #parts > 0 and table.concat(parts, "  ") or T("shop.can"), { 1, 1, 1 }
        end
      else
        text = why == "level" and T("shop.level") or T("shop.race")
      end
      G.text(m.name, x, y, color, small)
      love.graphics.setColor(color)
      love.graphics.printf(text, x, y, w, "right")
      y = y + 14
    end
  end
end

function Shop:draw()
  self.t = (self.t or 0) + love.timer.getDelta()
  local hint = self.amount and T("shop.amount")
    or T(self.tab == 1 and "shop.hintbuy" or "shop.hintsell")
      .. "\n"
      .. Skin.keys("primary", self.tab == 1 and "buy" or "sell", "secondary", "leave")
  local px, py, pw, ph, back = Skin.page(T("shop.title"), hint, self.note, self.name, self.t)
  local x, y, w, h = px - 10, py - 8, pw + 20, ph + 44
  self.rects = { { back[1], back[2], back[3], back[4], call = "leave" } }
  for i, t in ipairs(TABS) do
    self:button(T(t), x + 10 + (i - 1) * 76, y + 8, 70, i == self.tab, "choose", i)
  end
  local turns = Skin.turns("") -- the buttons that change the tab
  G.text(turns, x + 10 + #TABS * 76, Layout.middle(y + 8, 22, App.fonts.normal), nil, App.fonts.normal)
  love.graphics.setFont(App.fonts.normal)
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf(T("bit", App.state.money), x, y + 12, w - 12, "right")

  local list, lw = self.lists[self.tab], math.min(270, math.floor(w * 0.42))
  list:draw(x + 10, y + 40, lw, h - 76, not self.amount)
  if #list.rows == 0 then G.text(T("shop.nothing"), x + 20, y + 48, nil, App.fonts.normal) end
  local row, dx = list:current(), x + lw + 22
  local dw = x + w - dx - 12
  if row then
    local it = App.content.items[row.id]
    local ch = it.category == "use" and 100 or 122
    Text.card(it, dx, y + 40, dw, ch)
    local yy = y + 40 + ch + 8
    G.text(T("shop.have", Items.count(App.state, row.id)), dx, yy, { 1, 0.9, 0.5 }, App.fonts.small)
    if it.category ~= "use" then self:drawWearers(it, dx, yy + 20, dw, self.amount and y + h - 108 or y + h - 36) end
    if self.amount then
      local by = y + h - 106
      Skin.card("blue", dx, by, dw, 66)
      local price = (self.tab == 1 and it.price or it.sell) * self.amount
      G.text(
        T(self.tab == 1 and "shop.buyask" or "shop.sellask", self.amount, price),
        dx + 10,
        by + 8,
        nil,
        App.fonts.normal
      )
      local bw = math.floor((dw - 30) / 4)
      self:button("-", dx + 10, by + 34, bw, false, "pressed", "left")
      self:button("+", dx + 13 + bw, by + 34, bw, false, "pressed", "right")
      self:button(T("shop.ok"), dx + 16 + 2 * bw, by + 34, bw, true, "pressed", "primary")
      self:button(T("shop.cancel"), dx + 19 + 3 * bw, by + 34, bw, false, "pressed", "secondary")
    end
  end
end

return Shop
