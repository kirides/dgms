-- Calumon's report after a day on the farms, as in the original: how the Digimon grew, what they did, the goods, the
-- food. Left the list, right more about the chosen row (two screens there). Right shoulder or left/right: the next
-- farm. Reads the report of Farm.day.
local Sound = require("src.sound")
local T = require("src.lang").text
local App = require("src.app")
local View = require("src.core.view")
local Scenes = require("src.core.scenes")
local Farm = require("src.farm")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local Parts = require("src.ui.parts")
local Icons = require("src.ui.icons")
local List = require("src.ui.list")
local Text = require("src.ui.farmtext")
local ItemText = require("src.ui.itemtext")
local U = require("data.ui.report")
local Theme = require("src.ui.theme")
local lg = love.graphics

local R = {}
R.__index = R
local PAGES = { "growth", "events", "goods", "food" } -- or those of the game: content.game.farm.report
local function pages() return App.content.game.farm.report or PAGES end
local function last() return #pages() - (App.content.farm.foodless and pages() == PAGES and 1 or 0) end
local OUTCOME = { "bad", [3] = "good", [4] = "good" } -- else four small circles

function R.new(report, onClose, farm)
  local self =
    setmetatable({ report = report, onClose = onClose, page = 1, farm = farm or 1, t = 0, list = List.new() }, R)
  report.unread = nil -- the sign on the farm view stops calling
  self:refresh()
  return self
end

function R:refresh()
  local r, st, content, rows = self.report, App.state, App.content, {}
  local page = pages()[self.page]
  if page == "growth" then
    for _, d in ipairs(r.digimon) do
      if (d.farm or d.m.away and 0 or 1) == self.farm then rows[#rows + 1] = { d = d, label = d.m.name } end
    end
  elseif page == "events" then
    for _, d in ipairs(r.deeds or {}) do
      if (d.farm or 1) == self.farm then
        local g = d.good and content.farm.goods[d.good]
        rows[#rows + 1] = { deed = d, label = g and g.name or "", right = d.m.name }
      end
    end
  elseif page == "work" or page == "search" then -- what was made on this farm, what the Expedition Team found
    for _, d in ipairs(page == "work" and r.made or page == "search" and r.found or {}) do
      if not d.farm or d.farm == self.farm then
        local label = d.melody and T("report.melody", content.species[d.melody].name) or content.items[d.item].name
        rows[#rows + 1] = { got = d, label = label, right = d.m.name }
      end
    end
  elseif page == "goods" then
    local up = {}
    for _, g in ipairs(r.goods) do
      up[g.good] = g.from
    end
    for _, g in ipairs(Farm.goods(st, self.farm)) do
      rows[#rows + 1] = { good = g, from = up[g], label = content.farm.goods[g.kind].name }
    end
  end
  self.list = List.new(rows)
end

function R:turn(by) -- the page; after the last one it is over
  local to = self.page + by
  if to < 1 or to > last() then return self:close() end
  self.page = to
  self:refresh()
end

function R:close()
  Scenes.pop()
  if self.onClose then self.onClose() end
end

function R:switch(by)
  local n = #App.state.farms
  if n > 1 then
    Sound.answer("turn")
    self.farm = (self.farm - 1 + by) % n + 1
    self:refresh()
  end
end

function R:update(dt) self.t = self.t + dt end

function R:pressed(a)
  if a == "up" or a == "down" then
    self.list:move(a == "up" and -1 or 1)
  elseif a == "left" or a == "right" then
    self:switch(a == "left" and -1 or 1)
  elseif a == "primary" then
    self:turn(1)
  elseif a == "secondary" then
    self:turn(-1)
  end
end

function R:pointer(x, y)
  for _, r in ipairs(self.rects or {}) do
    if Layout.holds(r, x, y) then return r.act() end
  end
  self.list:click(x, y)
end

-- Drawing ---------------------------------------------------------------------
local function put(text, x, y, color, font, align, w)
  font = font or App.fonts.small
  lg.setFont(font)
  lg.setColor(color or U.ink)
  text = tostring(text)
  if align == "right" then
    x = x + w - font:getWidth(text)
  elseif align == "center" then
    x = x + math.floor((w - font:getWidth(text)) / 2)
  end
  lg.print(text, x, y)
end
local look -- of the theme, nil in "classic"
local function board(name, x, y, w, h)
  if look then return look.card("list", x, y, w, h) end
  if not Parts.draw(name, x, y, w, h) then Skin.card("pale", x, y, w, h) end
end

local function sprite(name, x, y)
  local p = Parts.get(name)
  if p then
    Parts.draw(name, x, y)
    return p.w
  end
end

local function lines(list, x, y, w)
  for _, l in ipairs(list) do
    local _, rows = App.fonts.small:getWrap(type(l) == "table" and l.text or l, w)
    for _, s in ipairs(rows) do
      put(s, x, y, type(l) == "table" and U.good or nil)
      y = y + 14
    end
  end
  return y
end

local function ground(W, H)
  if look then return look.background(R.now) end
  local p = Parts.get("calumon.ground")
  lg.setColor(U.ground)
  lg.rectangle("fill", 0, 0, W, H)
  if p then
    for y = 0, H, p.h do
      for x = 0, W, p.w do
        Parts.draw("calumon.ground", x, y)
      end
    end
    return
  end
  lg.setColor(U.lines)
  for x = 0, W, U.every do
    lg.rectangle("fill", x, 0, 1, H)
  end
  for y = 0, H, U.every do
    lg.rectangle("fill", 0, y, W, 1)
  end
end

-- The values of a Digimon before or after the day; was: those before, to mark what rose
local VALUES =
  { { "atk", "digimon.atk" }, { "def", "digimon.def" }, { "spirit", "digimon.spirit" }, { "spd", "digimon.spd" } }
local function values(d, x, y, w, was)
  local s = d
  local function row(label, value, before, top)
    put(label, x, top)
    local rose = before and value > before
    put(value, x, top, rose and U.good or U.name, nil, "right", w - 12)
    if rose then
      local up = top + 9 + math.floor(math.sin(R.now * 6) + 0.5)
      lg.setColor(U.bad)
      lg.polygon("fill", x + w - 9, up, x + w - 1, up, x + w - 5, up - 5)
    end
  end
  put(s.name, x, y, U.name, (select(2, Layout.fit(s.name, w - 4, App.fonts.normal, App.fonts.small))))
  y = y + 20
  row(T("report.level"), s.level, was and was.level, y)
  row(T("stat.hp"), s.stats.hp, was and was.stats.hp, y + 16)
  row(T("stat.sp"), s.stats.sp, was and was.stats.sp, y + 32)
  for i, v in ipairs(App.known(VALUES)) do
    row(T(v[2]), s.stats[v[1]] or 0, was and (was.stats[v[1]] or 0), y + 32 + 16 * i)
  end
  if s.aptitude then row(T("digimon.aptitude"), s.aptitude, was and was.aptitude, y + 112) end
end

local detail = {}
function detail.growth(row, x, y, w)
  local d = row.d
  if not d.was then return lines({ T("farm.exp", 0, d.m.level) }, x, y, w) end
  local half = math.floor((w - 22) / 2)
  values(d.was, x, y, half)
  values(d.now, x + half + 22, y, half, d.was)
  local ax = x + half + 6 + math.floor(math.sin(R.now * 4) + 0.5)
  lg.setColor(U.name)
  lg.polygon("fill", ax, y + 66, ax + 9, y + 75, ax, y + 84)
  local sum = 0
  for _, n in pairs(d.exp or {}) do
    sum = sum + n
  end
  local out = { T(d.levels > 0 and "farm.explevel" or "farm.exp", sum, d.now.level) }
  for _, c in ipairs(d.changes) do
    out[#out + 1] = Text.change(c)
  end
  lines(out, x, y + 158, w)
end

function detail.events(row, x, y, w)
  local d = row.deed
  put(row.label, x, y, U.name, App.fonts.normal)
  local out = { d.m.name .. ": " .. (Text.said(d) or T(Text.WAYS[d.outcome or 2])), "" }
  for _, c in ipairs(d.changes or {}) do
    out[#out + 1] = { text = Text.change(c) }
  end
  lines(out, x, y + 22, w)
end

function detail.goods(row, x, y, w)
  local g = row.good
  put(row.label, x, y, U.name, App.fonts.normal)
  Icons.draw(Icons.good(g.kind, g.level), x + w - 40, y, 40)
  put(T("report.goodlevel", g.level), x, y + 22)
  put(T("report.days", g.age or 0), x, y + 38)
  local below = lines(Text.goods(g.kind, g.level, g.left), x, y + 62, w)
  if row.from then lines({ { text = T("farm.lvfrom", row.from, g.level) } }, x, below + 4, w) end
end

-- A thing somebody made or found
function detail.work(row, x, y, w)
  local it = App.content.items[row.got.item]
  put(T("report." .. (row.got.farm and "made" or "found")), x, y, U.good)
  if not it then return put(row.label, x, y + 18, U.name, App.fonts.normal) end -- a part of a melody
  put(it.name, x, y + 18, U.name, App.fonts.normal)
  if Icons.item(it.id) then Icons.draw(Icons.itemPicture(it.id) or Icons.item(it.id), x + w - 40, y, 36) end
  lines(ItemText.lines(it), x, y + 46, w)
end
detail.search = detail.work

-- The food: all of it, and what this farm gave and took
function R:food(x, y, w, h, x2, w2)
  local r, st, content = self.report, App.state, App.content
  local function row(label, value, bx, by, bw, color)
    put(label, bx, by)
    put(value, bx, by, color or U.name, nil, "right", bw)
  end
  local kg = T("menu.kg")
  local function amount(n, sign) return (sign and n ~= 0 and "%+d %s" or "%d %s"):format(n, kg) end
  board("calumon.board", x, y, w, h)
  board("calumon.board", x2, y, w2, h)
  local ix, iw = x + 12, w - 24
  if content.farm.music then -- the islands have no store of food
    row(T("report.grown"), amount(r.yield), ix, y + 12, iw)
    row(T("report.eaten"), amount(r.eaten), ix, y + 30, iw)
  else
    row(T("report.before"), amount(r.before or 0), ix, y + 12, iw)
    lg.setColor(U.line)
    lg.rectangle("fill", ix, y + 32, iw, 2)
    row(T("report.grown"), amount(r.yield, true), ix, y + 42, iw, U.good)
    row(T("report.eaten"), amount(-r.eaten, true), ix, y + 60, iw, U.bad)
    lg.setColor(U.line)
    lg.rectangle("fill", ix, y + 80, iw, 2)
    row(T("report.now"), amount(r.stored), ix, y + 90, iw)
  end
  lines({ r.hungry and T("farm.hungry") or T("farm.enough") }, ix, y + 116, iw)
  local f = r.farms and r.farms[self.farm]
  if not f then return end
  local jx, jw = x2 + 12, w2 - 24
  put(Farm.name(st, content, self.farm), jx, y + 10, U.name, App.fonts.normal)
  row(T("report.grown"), amount(f.yield, true), jx, y + 32, jw, U.good)
  lg.setColor(U.line)
  lg.rectangle("fill", jx, y + 52, jw, 2)
  for s = 0, 5 do
    if s ~= 5 or f.stages[5] then
      row(
        T("stage." .. s),
        amount(-(f.stages[s] or 0), true),
        jx,
        y + 60 + s * 17,
        jw,
        (f.stages[s] or 0) > 0 and U.bad or nil
      )
    end
  end
end

function R:press(x, y, w, h, act) self.rects[#self.rects + 1] = { x, y, w, h, act = act } end

-- The strip above: the title and the farm
function R:drawStrip(page, top)
  local W, fonts, m = View.w, App.fonts, U.margin
  local title = T("report." .. page)
  if look then
    look.header(title)
  else
    if not Parts.draw("calumon.strip", 0, top, W) then
      lg.setColor(U.band)
      lg.rectangle("fill", 0, top, W, U.strip - 2)
      lg.setColor(U.plate)
      lg.rectangle("fill", W - 118, top + 6, 84, 14, 5, 5)
    end
    if
      not (
        title == U.titles[page]
        and Parts.get("calumon." .. page .. ".title")
        and Parts.draw("calumon." .. page .. ".title", U.titleAt[1], top + U.titleAt[2])
      )
    then
      Skin.fancy(title, m + 4, Layout.middle(top + 3, U.strip - 4, fonts.big), U.gold, fonts.big)
    end
  end
  local name, f = Layout.fit(Farm.name(App.state, App.content, self.farm), 80, fonts.small, fonts.tiny)
  put(name, W - 118, Layout.middle(top + 6, 15, f), U.ink, f, "center", 84)
  if #App.state.farms > 1 then
    for k, by in ipairs({ -1, 1 }) do
      local x = k == 1 and W - 142 or W - 32
      if not sprite(k == 1 and "calumon.left" or "calumon.right", x + 2, top + 5) then
        Skin.button(k == 1 and "<" or ">", x, top + 1, 22, false)
      end
      self:press(x - 4, top - 4, 30, U.strip + 8, function() self:switch(by) end)
    end
  end
end

-- A row of the list: a kind of goods, a Digimon or what one of them has done
function R:drawRow(r, x, ry, room, rh)
  local fonts = App.fonts
  local ty = Layout.middle(ry, rh, fonts.small)
  if r.good then
    Icons.draw(Icons.good(r.good.kind, r.good.level), x, ry + 1, 16)
    x, room = x + 20, room - 20
  end
  if r.got then
    if Icons.item(r.got.item) then
      Icons.draw(Icons.item(r.got.item), x, ry + 1, 16)
      x, room = x + 20, room - 20
    end
    local half = math.floor(room * 0.56)
    local a, fa = Layout.fit(r.label, half, fonts.small, fonts.tiny)
    local b, fb = Layout.fit(r.right, room - half - 6, fonts.small, fonts.tiny)
    put(a, x, Layout.middle(ry, rh, fa), U.name, fa)
    put(b, x + half + 6, Layout.middle(ry, rh, fb), U.ink, fb)
  elseif r.d then
    put(r.label, x, ty, U.name)
    put(
      T("lv", r.d.now and r.d.now.level or r.d.m.level),
      x,
      ty,
      r.d.levels > 0 and U.good or U.ink,
      nil,
      "right",
      room - 44
    )
    if r.d.rate then put(("%d%%"):format(r.d.rate), x, ty, U.ink, nil, "right", room) end
  elseif r.deed then
    local third = math.floor(room * 0.36)
    local a, fa = Layout.fit(r.label, third, fonts.small, fonts.tiny)
    local b, fb = Layout.fit(r.right, third, fonts.small, fonts.tiny)
    put(a, x, Layout.middle(ry, rh, fa), U.name, fa)
    put(b, x + room - third, Layout.middle(ry, rh, fb), U.ink, fb)
    local how = OUTCOME[r.deed.outcome or 1]
    local mx = x + third + math.floor((room - 2 * third - 46) / 2)
    local word = how and T("report." .. how) or "o o o o"
    if how and word ~= U.titles[how] or not sprite("calumon." .. (how or "so"), mx, ry + 2) then
      Skin.fancy(word, mx, ty, how == "bad" and U.back or U.next, fonts.small, "center", 46)
    end
  else
    put(r.label, x, ty, U.name)
    put(T("lv", r.good.level), x, ty, r.from and U.good or U.ink, nil, "right", room)
  end
end

-- The list at the left, what its chosen row means at the right
function R:drawList(page, m, y, lw, h, x2, w2)
  local list, rh = self.list, List.row()
  board("calumon.list", m, y, lw, h)
  local bar = Parts.get("calumon.list") and 16 or 0
  local lx, ly, liw, lh = m + 8, y + 8, lw - 16 - bar, h - 16
  local off = list:scroll(lx, ly, liw, lh)
  local last, cut = list:last(off)
  for i = list.top + 1, last do
    local r, ry = list.rows[i], ly + (i - list.top - 1) * rh - off
    if cut then View.scissor(lx, ly, liw, lh) end
    if i == list.sel then
      if look then
        look.chosen(lx, ry, liw, rh)
      else
        lg.setColor(U.chosen)
        lg.rectangle("fill", lx, ry, liw, rh)
      end
    end
    self:drawRow(r, lx + 4, ry, liw - 8, rh)
  end
  if cut then View.scissor() end
  local thumb, part = list:thumb(off)
  if thumb then
    lg.setColor(U.chosen)
    lg.rectangle("fill", m + lw - (bar > 0 and 9 or 5), thumb, 3, part)
  end
  board("calumon.board", x2, y, w2, h)
  local row = list:current()
  if row then
    detail[page](row, x2 + 12, y + 10, w2 - 24)
  else
    put(T("report." .. page .. "none"), lx + 4, ly + 2)
  end
end

-- The foot: how many days it has been, the way on
function R:drawFoot()
  local W, H, fonts = View.w, View.h, App.fonts
  local fy = H - U.foot
  if look then
    look.panel(-6, fy + 1, W + 12, U.foot + 6, 0.95)
  elseif not Parts.draw("calumon.foot", 0, fy, W) then
    lg.setColor(U.wood)
    if U.today then
      lg.rectangle("fill", 0, H - 16, W, 16)
      lg.rectangle("fill", 0, fy + 6, 124, 42, 4, 4)
    end
    lg.setColor(U.flag)
    lg.rectangle("fill", U.daysAt - 4, fy + 4, 50, 22, U.today and 0 or 4)
  end
  if self.report.day then
    local text, df = Layout.fit(T("report.day", self.report.day), 42, fonts.small, fonts.tiny)
    put(text, U.daysAt, Layout.middle(fy + 5, 20, df), U.days, df, "center", 42)
  end
  if not U.today then return self:drawWays(fy) end
  local today = T("report.today")
  if not (today == U.titles.today and Parts.get("calumon.today") and Parts.draw("calumon.today", W - 128, fy + 25)) then
    Skin.fancy(today, 0, H - 21, U.today, fonts.big, "right", W - 8)
  end
  self:drawWays(fy)
end

function R:drawWays(fy)
  local W, fonts = View.w, App.fonts
  local function way(id, x, style, act) -- one of the words to press; returns where the next one ends
    local text = T(id)
    local w = Skin.fancy(text, x, fy + 3, style, fonts.normal, "right", 0)
    self:press(x - w - 8, fy - 2, w + 16, 26, act)
    return x - w - 18
  end
  local x = way(self.page < last() and "report.next" or "report.close", W - 10, U.next, function() self:turn(1) end)
  if self.page > 1 then way("report.back", x, U.back, function() self:turn(-1) end) end
end

function R:draw()
  R.now, look = self.t, Skin.dress()
  if look then
    Theme.apply(U, Theme.get().report or nil)
  else
    Theme.apply(U, App.content.game.report) -- a game may have its own colours
  end
  local W, H, page = View.w, View.h, pages()[self.page]
  local m, top = U.margin, 6
  self.rects = {}
  ground(W, H)
  self:drawStrip(page, top)
  local y = top + U.strip + 6
  local h = H - U.foot - y - 6
  local lw = math.floor((W - 2 * m - U.gap) * (page == "food" and 0.5 or 0.47))
  local x2 = m + lw + U.gap
  if page == "food" then
    self:food(m, y, lw, h, x2, W - m - x2)
  else
    self:drawList(page, m, y, lw, h, x2, W - m - x2)
  end
  self:drawFoot()
end

return R
