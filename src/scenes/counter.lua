-- A counter where every row is one deal: farm goods and the farm service. (Shops for things sold in numbers: shop.lua.)
-- def = { name, done, tabs = { { name, empty = text, rows = function() return rows end }, ... } } with rows for
-- src/ui/list.lua and
--   draw(x, y, w)   shows what it is; ask = text of the question; act() does it and returns a note
local T = require("src.lang").text
local Input = require("src.core.input")
local Sound = require("src.sound")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local App = require("src.app")
local List = require("src.ui.list")
local Icons = require("src.ui.icons")
local Farm = require("src.farm")
local Items = require("src.items")
local Text = require("src.ui.farmtext")

local C = {}
C.__index = C

function C.new(def)
  local self = setmetatable({ def = def, tab = 1, list = List.new(nil, true) }, C)
  self:refresh()
  return self
end

function C:enter()
  Input.padVisible = false
  Sound.scene("counter")
end

function C:refresh() self.list:set(self.def.tabs[self.tab].rows()) end
function C:choose(tab)
  Sound.answer("turn")
  self.tab, self.sure, self.note, self.list.sel = tab, nil, nil, 1
  self:refresh()
end

function C:leave()
  Scenes.pop()
  if self.def.done then self.def.done() end
end

function C:confirm()
  local row = self.list:current()
  if not row or not row.act then
    Sound.answer("no")
    return
  end
  if not self.sure then
    self.sure, self.note = true, nil
    return
  end
  self.sure = nil
  local done
  self.note, done = row.act()
  Sound.answer(done and "pay" or "no")
  self:refresh()
end

function C:pressed(a, isRepeat)
  if a == "up" or a == "down" then
    self.list:move(a == "up" and -1 or 1)
    self.sure, self.note = nil, nil
  elseif isRepeat then
    return
  elseif a == "left" or a == "tab_prev" then
    self:choose((self.tab - 2) % #self.def.tabs + 1)
  elseif a == "right" or a == "tab_next" then
    self:choose(self.tab % #self.def.tabs + 1)
  elseif a == "primary" then
    self:confirm()
  elseif a == "secondary" or a == "menu" then
    if self.sure then
      self.sure = nil
    else
      self:leave()
    end
  end
end

function C:pointer(x, y)
  for _, r in ipairs(self.rects or {}) do
    if Layout.holds(r, x, y) then return self[r.call](self, r.arg) end
  end
  if self.list:click(x, y) ~= nil then
    self.sure, self.note = nil, nil
  end
end

function C:button(label, x, y, w, on, call, arg)
  local r = Skin.reach(x, y, w, 22)
  r.call, r.arg = call, arg
  self.rects[#self.rects + 1] = r
  Skin.button(label, x, y, w, on)
end

function C:draw()
  local st = App.state
  self.t = (self.t or 0) + love.timer.getDelta()
  local hint = Skin.keys("primary", self.sure and "yes" or "choose", "secondary", self.sure and "no" or "back")
  local px, py, pw, ph, back = Skin.page(T("counter.title"), hint, self.note, self.def.name, self.t)
  local x, y, w, h = px - 10, py - 8, pw + 20, ph + 8
  self.rects = { { back[1], back[2], back[3], back[4], call = "leave" } }
  for i, t in ipairs(self.def.tabs) do
    self:button(t.name, x + 10 + (i - 1) * 80, y + 8, 74, i == self.tab, "choose", i)
  end
  local turns = Skin.turns("") -- the buttons that change the tab
  G.text(turns, x + 10 + #self.def.tabs * 80, Layout.middle(y + 8, 22, App.fonts.normal), nil, App.fonts.normal)
  love.graphics.setFont(App.fonts.normal)
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf(T("bit", st.money or 0), x, y + 12, w - 12, "right")

  local lw = math.min(270, math.floor(w * 0.42))
  self.list:draw(x + 10, y + 40, lw, h - 40, true)
  local row, dx = self.list:current(), x + lw + 22
  local dw = x + w - dx - 12
  if not row then
    G.text(self.def.tabs[self.tab].empty or T("counter.empty"), x + 20, y + 48, nil, App.fonts.normal)
  else
    local top = Skin.card("green", dx, y + 40, dw, h - 82, row.label, row.icon)
    if row.icon then Icons.draw(row.icon, dx + dw - 46, top + 2, 36) end
    row.draw(dx + 9, top + 2, dw - (row.icon and 60 or 18))
    if row.act then
      if self.sure then G.text(row.ask, dx + 9, y + h - 60, { 1, 0.9, 0.5 }, App.fonts.normal) end
      self:button(self.sure and T("yes") or self.def.tabs[self.tab].name, dx, y + h - 26, 120, true, "confirm")
    end
  end
end

-- The two counters of the farms -----------------------------------------------
local WHY = { money = "counter.money", room = "noroom", best = "counter.best", price = "counter.price" }
-- What can be made better, how much of it a farm has, and the titles above the boards of an island
local KIND = {
  size = "counter.size",
  exp = "counter.exp",
  food = "counter.food",
  digimon = "counter.digimon",
  memory = "counter.memory",
}
local UNIT = {
  memory = "counter.unit.memory",
  digimon = "counter.unit.digimon",
  goods = "counter.unit.goods",
  exp = "counter.unit.exp",
  food = "counter.unit.food",
}
local BOARDS = { terrain = "counter.terrain", music = "counter.music" }

-- Why a deal did not work, in words
local function refusal(why) return T(WHY[why] or "notpossible") end
local function dear(price) return price > (App.state.money or 0) end
local function farmName(i) return ("%d. %s"):format(i, Farm.name(App.state, App.content, i)) end

-- Tab "Buy" of the goods: what the counter has today
local function goodsToBuy(stock)
  local rows = {}
  for _, k in ipairs(stock) do
    local g = App.content.farm.goods[k]
    local price = g.levels[1].price
    rows[#rows + 1] = {
      label = g.name,
      icon = Icons.good(k, 1),
      right = tostring(price),
      dim = dear(price),
      ask = T("counter.buyask", price),
      draw = function(x, y, w) Text.lines(Text.goods(k, 1), x, y, w) end,
      act = function()
        local ok, why = Farm.buyGood(App.state, App.content, k)
        return ok and T("counter.bought", g.name) or refusal(why), ok
      end,
    }
  end
  return rows
end

-- Tab "Sell" of the goods: those in store
local function goodsToSell()
  local rows = {}
  for _, o in ipairs(Farm.goods(App.state)) do
    local g = App.content.farm.goods[o.kind]
    local price = g.levels[o.level].sell
    rows[#rows + 1] = {
      icon = Icons.good(o.kind, o.level),
      label = App.content.farm.music and g.name or T("counter.goodlevel", g.name, o.level),
      right = tostring(price),
      ask = T("counter.sellask", price),
      draw = function(x, y, w) Text.lines(Text.goods(o.kind, o.level, o.left), x, y, w) end,
      act = function()
        Farm.sellGood(App.state, App.content, o)
        return T("counter.sold", g.name), true
      end,
    }
  end
  return rows
end

function C.goods(kind, done)
  local content = App.content
  local stock = Items.stock(App.state, content, kind, love.math.random).goods
  local def = {
    name = content.shops[kind].name,
    done = done,
    tabs = {
      { name = T("counter.buy"), rows = function() return goodsToBuy(stock) end },
      { name = T("counter.sell"), empty = T("counter.nogoods"), rows = goodsToSell },
    },
  }
  if content.game.farm.service then -- one shop for all of it
    for i, t in ipairs(C.service(kind).tabs) do
      def.tabs[#def.tabs + 1] = t
      if i == 2 then t.name = T("counter.island") end
    end
  end
  return C.new(def)
end

-- Tab "Renovate": what can be made better on each farm. o: { kind, now, next, price }, see Farm.renovations
local function renovations()
  local rows = {}
  for i in ipairs(App.state.farms or {}) do
    rows[#rows + 1] = { title = farmName(i) }
    for _, o in ipairs(Farm.renovations(App.state, App.content, i)) do
      rows[#rows + 1] = {
        label = T(KIND[o.kind]),
        right = o.price and tostring(o.price) or T("counter.isbest"),
        dim = not o.price or dear(o.price),
        ask = o.price and T("counter.renovateask", o.price),
        draw = function(x, y, w)
          local lines = { farmName(i) }
          for _, k in ipairs({ "digimon", "goods", "exp", "food" }) do
            if o.now and o.now[k] then
              local after = o.next and o.next[k] and " > " .. o.next[k] or ""
              lines[#lines + 1] = T(UNIT[k], o.now[k] .. after)
            end
          end
          Text.lines(lines, x, y, w)
        end,
        act = o.price and function()
          local ok, why = Farm.renovate(App.state, App.content, i, o.kind)
          return ok and T("counter.done") or refusal(why), ok
        end,
      }
    end
  end
  return rows
end

-- The same for a farm island: more room, and boards for the ground and the music
local function boards()
  local st, content, rows = App.state, App.content, {}
  for i, f in ipairs(st.farms or {}) do
    local before
    for _, o in ipairs(Farm.renovations(st, content, i)) do
      local board = BOARDS[o.kind]
      if o.kind == "digimon" or board and before ~= o.kind then -- a title above each group
        rows[#rows + 1] = { title = board and T(board, farmName(i)) or farmName(i) }
      end
      before = o.kind
      rows[#rows + 1] = {
        label = o.name and o.level and o.name .. " " .. T("lv", o.level) or o.name or T(KIND[o.kind]),
        right = o.set and T("counter.inuse") or o.own and T("counter.yours") or o.price and tostring(o.price) or T(
          "counter.isbest"
        ),
        dim = o.set or not o.price or dear(o.price),
        ask = o.price and (o.own and T("counter.useboard") or T("counter.buyask", o.price)),
        draw = function(x, y, w)
          local lines = { farmName(i) }
          if o.kind == "terrain" then
            lines = Text.farm(o.id, f)
            table.insert(lines, 1, farmName(i))
          elseif o.kind == "music" then
            local tune = content.farm.music[o.id]
            lines[2] = tune.exp and T("effect.expday", Text.rates(tune.exp, "%d"))
              or T("effect.growth", Text.rates(tune.rate, "%+d%%"))
          else
            local after = o.next and " > " .. o.next[o.kind] or ""
            lines[2] = T(UNIT[o.kind], o.now[o.kind] .. after)
          end
          Text.lines(lines, x, y, w)
        end,
        act = o.price
            and not o.set
            and function()
              local ok, why = Farm.renovate(st, content, i, o.kind, o.id)
              return ok and T("counter.done") or why == "room" and T("counter.toomuch") or refusal(why), ok
            end
          or nil,
      }
    end
  end
  return rows
end

-- Tab "Buy": more farms, and food for them
local function farmsToBuy()
  local st, content, rows = App.state, App.content, {}
  for _, o in ipairs(Farm.offers(st, content)) do
    local label = o.food and T("counter.kgfood", o.food) or content.farm.types[o.type].name
    rows[#rows + 1] = {
      label = label,
      right = tostring(o.price),
      dim = dear(o.price),
      ask = T("counter.buyask", o.price),
      draw = function(x, y, w)
        local lines = o.food and { T("counter.havekg", st.food or 0) } or Text.farm(o.type)
        if not o.food then lines[#lines + 1] = T("counter.havefarms", #st.farms, content.game.farm.max) end
        Text.lines(lines, x, y, w)
      end,
      act = function()
        local ok, why = Farm.buy(st, content, o)
        return ok and T("counter.boughtit", label) or refusal(why), ok
      end,
    }
  end
  return rows
end

-- Tab "Sell": the farms one has; the first one stays
local function farmsToSell()
  local st, content, rows = App.state, App.content, {}
  for i, f in ipairs(st.farms or {}) do
    local worth = Farm.worth(st, content, i)
    rows[#rows + 1] = {
      label = farmName(i),
      right = worth and tostring(worth) or T("counter.stays"),
      dim = not worth,
      ask = worth and T("counter.sellask", worth),
      draw = function(x, y, w)
        local lines = Text.farm(f.type, f)
        lines[#lines + 1] = worth and T("counter.move") or T("counter.cant")
        Text.lines(lines, x, y, w)
      end,
      act = worth
        and function()
          local ok, why = Farm.sell(st, content, i)
          return ok and T("counter.soldit") or why == "room" and T("counter.nomove") or refusal(why), ok
        end,
    }
  end
  return rows
end

-- Without done only what it has
function C.service(kind, done)
  local content = App.content
  local islands = content.farm.music
  local def = {
    name = content.shops[kind].name,
    done = done,
    tabs = {
      { name = T("counter.renovate"), empty = T("farmpage.none"), rows = islands and boards or renovations },
      { name = T("counter.buy"), empty = T("counter.most"), rows = farmsToBuy },
    },
  }
  if not islands then -- nobody buys an island back
    def.tabs[3] = { name = T("counter.sell"), empty = T("farmpage.none"), rows = farmsToSell }
  end
  return done and C.new(def) or def
end

return C
