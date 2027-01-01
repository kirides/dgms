-- The menu, after that of the original: the main page with the team and eight signs, and a page behind each. The look:
-- src/ui/skin.lua.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local Sound = require("src.sound")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Parts = require("src.ui.parts")
local Ahead = require("src.ahead")
local Native = require("src.native")
local Layout = require("src.ui.layout")
local Theme = require("src.ui.theme")
local Digimon = require("src.ui.digimonpage")
local DexPage = require("src.ui.dexpage")
local Route = require("src.ui.routepage")
local List = require("src.ui.list")
local App = require("src.app")
local St = require("src.state")
local Rules = require("data.rules")
local Pages = require("src.ui.bag")
local Quests = require("src.quests")
local Reuse = require("src.reuse")

local Menu = {}
Menu.__index = Menu
local TABS = { "digimon", "items", "equip", "quests", "digifarm", "digidex", "system" }
local HINTS = {
  "menu.hint.digimon",
  "menu.hint.items",
  "menu.hint.equip",
  "menu.hint.quests",
  "menu.hint.digifarm",
  "menu.hint.digidex",
  "menu.hint.system",
  "menu.hint.save",
}
local SIGNS = {
  "menu.digimon",
  "menu.items",
  "menu.equip",
  "menu.quests",
  "menu.digifarm",
  "menu.digidex",
  "menu.system",
  "menu.save",
} -- ids of lang/

-- Makes the parts of the main page that come from the pictures of the game, for src/ahead.lua
function Menu.prepare()
  local names = { "ground", "back", "place", "member", "card.blue", "sign", "sign.on", "hint" }
  for _, s in ipairs(SIGNS) do
    local own = "sign." .. s:match("%w+$")
    names[#names + 1], names[#names + 2] = own, own .. ".on"
  end
  for _, name in ipairs(names) do
    Parts.get(name)
    Native.pause()
  end
end

-- And those of all other pages, of the shops and reports
function Menu.prepareRest()
  local names = {}
  for name in pairs(App.content.game.menu or {}) do
    names[#names + 1] = name
  end
  table.sort(names)
  for _, name in ipairs(names) do
    Parts.get(name)
    Native.pause()
  end
end

-- place: the name of where one is, field: its scene. tab: the page shown, 0 is the main page; at: the chosen sign
-- there; sub: the page about a Digimon
function Menu.new(place, field)
  local self = setmetatable({ tab = 0, at = 1, sub = 1, sel = 1, t = 0, note = nil, place = place }, Menu)
  self.pages = {
    items = Pages.Bag.new(field),
    equip = Pages.Gear.new(),
    digifarm = require(App.content.game.farm and App.content.game.farm.page or "src.ui.farmpage").new(),
    quests = (App.content.union and require("src.ui.unionpage") or require("src.ui.questlog")).new(),
    system = require("src.ui.systempage").new(),
  }
  self.dex = List.new(nil, true)
  self.dexOrder, self.dexPage = 1, 1 -- of src/ui/dexpage.lua, in the games that have it
  self.eggs = App.content.gallery and require("src.ui.eggpage").new() -- the second page of the DigiDex
  return self
end

-- The DigiDex: a dot marks those the player had, as in the original; those never met have no name.
function Menu:fillDex()
  local gallery, met, had = Quests.gallery(App.state, App.content)
  local rows, known = {}, {}
  if App.content.habitats then DexPage.sort(gallery, self.dexOrder, App.state, App.content) end
  for i, g in ipairs(gallery) do
    local scan = App.state.scan[g.id] or 0
    known[g.id] = g.met
    rows[i] = {
      label = g.met and ("%03d %s"):format(g.number, App.content.species[g.id].name) or Digimon.UNKNOWN,
      right = scan > 0 and scan .. "%" or nil,
      mark = g.had,
      dim = not g.met,
      id = g.id,
    }
  end
  self.dex:set(rows)
  self.known, self.counts = known, T("digidex.met", met, #rows) .. "\n" .. T("digidex.had", had, #rows)
end

local STEP = 0.006 -- seconds of a frame for what is prepared; there is less to do than in a place
function Menu:update(dt)
  self.t = self.t + dt
  Ahead.step(STEP)
end
function Menu:enter()
  Input.padVisible = false
  Sound.scene("page")
end

function Menu:resume()
  Sound.scene("page")
  self:open()
end

-- Entering a page: things may have changed since it was made.
function Menu:open()
  local page = self.pages[TABS[self.tab]]
  if page and page.refresh then page:refresh() end
  if TABS[self.tab] == "digidex" then self:fillDex() end
  self.way, self.gallery = nil, false
end

-- The next order of the DigiDex; as in the original it begins at the top again
function Menu:turnOrder(by)
  self.dexOrder = (self.dexOrder - 1 + by) % #DexPage.ORDERS + 1
  self:fillDex()
  self.dex.sel, self.dex.top, self.dex.free = 1, 0, nil
  Sound.answer("turn")
end

function Menu:turnPage(to)
  self.dexPage = (to - 1) % #DexPage.PAGES + 1
  Sound.answer("turn")
end

-- Turns between the DigiDex and the gallery of the DigiEggs.
function Menu:turnDex()
  self.gallery = not self.gallery
  Sound.answer("turn")
end

-- The way of the chosen Digimon through its forms, for the page "Digivolution".
function Menu:route()
  if self.tab ~= 1 or self.sub ~= #Digimon.PAGES or not App.content.game.evolve then
    self.way = nil
    return nil
  end
  local row = self:members()[self.sel]
  local m = self.held or row and row.m
  if not m then
    self.way = nil
  elseif not self.way or self.way.m ~= m or self.way.species ~= m.id then
    self.way = Route.new(m)
  end
  return self.way
end

local GROUPS = {
  { list = "party", title = "menu.fighting", size = "front" },
  { list = "reserve", title = "menu.reserve", size = "reserve" },
}

-- How many rows members() has
function Menu:listLen()
  local n = 0
  for _, g in ipairs(GROUPS) do
    local list = App.state[g.list] or {}
    n = n + #list + (#list < Rules.partySize[g.size] and 1 or 0)
  end
  return n
end

function Menu:show(tab)
  self.tab, self.sel, self.held, self.asking, self.note = tab, 1, nil, nil, nil
  if tab > 0 then self.at = tab end
  self:open()
end

-- Chooses sign i of the main page.
function Menu:choose(i)
  self.at = i
  if TABS[i] then
    self:show(i)
  else
    self.note = require("src.saves").write(App.state, App.content) and T("saved") or T("notsaved")
  end
end

function Menu:back()
  if self.tab > 0 then
    self:show(0)
  else
    Scenes.pop()
  end
end

function Menu:pressed(a, isRepeat)
  if self.tab == 0 then
    local look = Theme.look()
    local far = look and look.ring and -1 or 4 -- on a ring the next sign stands above the chosen one
    local by = ({ left = -1, right = 1, up = -far, down = far })[a]
    if by then
      self.at, self.note = (self.at - 1 + by) % #SIGNS + 1, nil
    elseif isRepeat then
      return
    elseif a == "primary" then
      self:choose(self.at)
    elseif a == "secondary" or a == "menu" then
      self:back()
    end
    return
  end
  local way = not self.held and not self.asking and self:route()
  if way and way:pressed(a, isRepeat) then return end
  if self.tab == 1 and self:arranging(a) then return end
  local page = self.pages[TABS[self.tab]]
  if a ~= "tab_prev" and a ~= "tab_next" and page and page:pressed(a, isRepeat) then return end
  if self.gallery and a == "secondary" then return self:turnDex() end
  if self.gallery and self.eggs:pressed(a) then return end
  if self.eggs and TABS[self.tab] == "digidex" and (a == "primary" or a == "left" or a == "right") then
    return self:turnDex()
  end
  if App.content.habitats and TABS[self.tab] == "digidex" then
    if a == "left" or a == "right" then return self:turnOrder(a == "left" and -1 or 1) end
    if a == "primary" then return isRepeat or self:turnPage(self.dexPage + 1) end
  end
  if a == "secondary" then
    self:back()
  elseif a == "menu" then
    Scenes.pop()
  elseif a == "tab_prev" then
    self:show((self.tab - 2) % #TABS + 1)
  elseif a == "tab_next" then
    self:show(self.tab % #TABS + 1)
  elseif self.tab == 1 and (a == "left" or a == "right") then
    self.sub = (self.sub - 1 + (a == "left" and -1 or 1)) % Digimon.count() + 1
  elseif a == "up" or a == "down" then
    local by = a == "up" and -1 or 1
    if self.tab == 1 then
      self.sel = Layout.clamp(self.sel + by, 1, self:listLen())
    else
      self.dex:move(by)
    end
  end
end

-- The page of the team --------------------------------------------------------
-- Primary asks what to do with a Digimon: digivolve or degenerate it, which is done on the page "Digivolution"
-- (src/ui/routepage.lua; there primary leads to it at once), or pick it up. Left and right then move it between the
-- battle places, up and down choose another one or a free row, and primary trades with that. Primary on itself or
-- secondary puts it down. The farm has its own screen.

-- The rows of the list: { m = Digimon or nil for a free row, list = "party" or "reserve" }. The same list
-- each time, filled anew.
function Menu:members()
  local rows = Reuse.clear(self.memberRows)
  self.memberRows = rows
  for _, g in ipairs(GROUPS) do
    local list = App.state[g.list]
    for i = 1, list and #list or 0 do
      local row = Reuse.add(rows)
      row.m, row.list = list[i], g.list
    end
    if not list or #list < Rules.partySize[g.size] then
      local row = Reuse.add(rows)
      row.m, row.list = nil, g.list
    end
  end
  return rows
end

function Menu:select(m)
  for i, row in ipairs(self:members()) do
    if row.m == m then self.sel = i end
  end
end

function Menu:trade(row)
  local m, ok = self.held, true
  if row.m ~= m then
    if row.m then
      ok = St.swap(App.state, m, row.m, nil, App.content)
    else
      ok = row.list == self:listOf(m) or St.swap(App.state, m, nil, row.list, App.content)
    end
  end
  self.note = not ok and T("menu.fighter") or nil
  if not ok then Sound.answer("no") end
  self.held = nil
  self:select(m)
end

function Menu:listOf(m)
  for _, row in ipairs(self:members()) do
    if row.m == m then return row.list end
  end
end

function Menu:arranging(a)
  local row = self:members()[self.sel]
  if not self.held then
    if not (row and row.m) then
      self.asking = nil
      return false
    end
    if a == "primary" and not self.asking and self:route() then
      self:route():open()
      return true
    end
    if a == "primary" and not self.asking then
      if App.content.game.evolve then
        self.asking, self.note = 1, nil
      else
        self.held = row.m -- moving is all there is
      end
      return true
    end
    if not self.asking then return false end
    if a == "up" or a == "down" then
      self.asking = 3 - self.asking
    elseif a == "primary" then
      if self.asking == 1 then
        self.held = row.m
      else
        self.sub = #Digimon.PAGES
        self:route():open()
      end
      self.asking = nil
    else
      self.asking = nil
    end
    return true
  end
  if a == "up" or a == "down" then return false end
  if a == "left" or a == "right" then
    if self:listOf(self.held) == "party" then
      St.shift(App.state.party, self.held, a == "left" and -1 or 1)
      self:select(self.held)
    end
  elseif a == "primary" then
    self:trade(row)
  elseif a == "secondary" or a == "menu" then
    self:select(self.held)
    self.held = nil
  end
  return true
end

function Menu:pointer(x, y)
  if self.tab == 1 and self.asking then
    for i, r in ipairs(self.askRects or {}) do
      if Layout.holds(r, x, y) then
        self.asking = i
        self:arranging("primary")
        return
      end
    end
    self.asking = nil
    return
  end
  local function on(r) return r and Layout.holds(r, x, y) end
  local way = not self.held and self:route()
  if way and way.on and on(self.backRect) then return way:back() end
  if way and way:pointer(x, y) then return end
  if way then way.on = false end
  -- a click on one of the five places moves the picked or selected fighter there
  for _, r in ipairs(self.tab == 1 and self.placeRects or {}) do
    if Layout.holds(r, x, y) then
      local row = self:members()[self.sel]
      local m = self.held or row and row.m
      if m and self:listOf(m) == "party" and m.place ~= r.place then
        for _, o in ipairs(App.state.party) do
          if o.place == r.place then o.place = m.place end
        end
        m.place = r.place
        St.arrange(App.state.party)
      end
      if m then self:select(m) end
      self.held = nil
      return
    end
  end
  if on(self.backRect) then return self:back() end
  if self.tab == 0 then
    for i, r in ipairs(self.signRects or {}) do
      if on(r) then return self:choose(i) end
    end
    for _, r in ipairs(self.teamRects or {}) do
      if on(r) then
        self:show(1)
        return self:select(r.m)
      end
    end
    return
  end
  local page = self.pages[TABS[self.tab]]
  if page then return page:pointer(x, y) end
  if self.gallery then return self.eggs:pointer(x, y) end
  if self.tab > 1 then
    if self.turnRect and Layout.holds(self.turnRect, x, y) then
      if self.eggs then return self:turnDex() end
      return self:turnOrder(1)
    end
    for i, r in ipairs(self.pageRects or {}) do
      if on(r) then return self:turnPage(i) end
    end
    return self.dex:click(x, y)
  end
  for i, r in ipairs(self.subRects or {}) do
    if on(r) then
      self.sub = i
      return
    end
  end
  for _, r in ipairs(self.rowRects or {}) do
    if on(r) then
      if self.held or self.sel == r.i then
        self.sel = r.i
        self:arranging("primary")
      else
        self.sel = r.i
      end -- the second click asks
      return
    end
  end
end

-- Drawing ---------------------------------------------------------------------
local C, lg = Skin.colours, love.graphics

-- The five places the party fights in.
function Menu:drawPlaces(x, y, w)
  local cell, row = math.floor(w / 5), self:members()[self.sel]
  local chosen = row and row.m
  self.placeRects = Layout.row(5, x, y + 16, cell - 3, 34, 3)
  Skin.label(T("menu.places"), x, y)
  for p, r in ipairs(self.placeRects) do
    r.place = p
    local who
    for _, m in ipairs(App.state.party) do
      if m.place == p then who = m end
    end
    local lit = who and who == (self.held or chosen)
    lg.setColor(lit and (self.held and { 1, 0.7, 0.2 } or { 1, 1, 1 }) or C.slot.edge)
    lg.rectangle("fill", r[1], r[2], r[3], r[4], 5, 5)
    lg.setColor(C.slot.fill)
    lg.rectangle("fill", r[1] + 1.5, r[2] + 1.5, r[3] - 3, r[4] - 3, 4, 4)
    if who then G.digimon(App.content, who.id, r[1] + r[3] / 2, r[2] + 31, math.min(26, r[3] - 5)) end
  end
end

-- What to do with the chosen Digimon, next to its row.
function Menu:drawAsking()
  local at
  for _, r in ipairs(self.rowRects) do
    if r.i == self.sel then at = r end
  end
  if not at then return end
  local x, y = at[1] + at[3] + 4, at[2]
  local high, wide = Input.touchMode and 32 or 20, Input.touchMode and 120 or 90
  if at[2] + 2 * high + 10 > View.h - 30 then y = View.h - 40 - 2 * high end
  Skin.popup(x, y, wide + 10, 2 * high + 10)
  self.askRects = Layout.column(2, x + 5, y + 5, wide, high, 0)
  for i, label in ipairs({ T("menu.move"), T("menu.digivolve") }) do
    local r = self.askRects[i]
    if i == self.asking then Skin.chosen(r[1], r[2], r[3], r[4]) end
    G.text(label, r[1] + 6, Layout.middle(r[2], r[4], App.fonts.small), nil, App.fonts.small)
  end
end

-- room: the height there is for them
function Menu:drawMembers(x, y, w, room)
  local small, last = App.fonts.small, nil
  self.sel, self.rowRects = math.min(self.sel, self:listLen()), Reuse.clear(self.rowRects)
  local rows = self:members()
  local high = Input.touchMode and math.min(28, math.floor((room - 42) / #rows)) or 18
  Skin.card("list", x, y, w, #rows * high + 42)
  x, y, w = x + 5, y + 4, w - 10
  for i, row in ipairs(rows) do
    if row.list ~= last then
      if last then y = y + 3 end
      last = row.list
      for _, g in ipairs(GROUPS) do
        if g.list == last then G.text(T(g.title), x + 1, y, C.title, small) end
      end
      y = y + 15
    end
    Reuse.box(self.rowRects, x, y, w, high - 1).i = i
    local held = self.held and row.m == self.held
    if i == self.sel and not held then
      Skin.chosen(x, y, w, high - 1)
    else
      lg.setColor(held and C.marked or C.row)
      lg.rectangle("fill", x, y, w, high - 1, 3, 3)
    end
    lg.setFont(small)
    if row.m then
      local level = T("lv", row.m.level)
      local name, f = Layout.fit(row.m.name, w - 16 - small:getWidth(level), small, App.fonts.tiny)
      G.text(name, x + 5, Layout.middle(y, high - 1, f), nil, f)
      G.text(level, x + w - 5 - small:getWidth(level), Layout.middle(y, high - 1, small), nil, small)
    else
      G.text(T("menu.free"), x + 5, Layout.middle(y, high - 1, small), C.dim, small)
    end
    y = y + high
  end
end

-- The main page of our own look, in parts. `o` says how much room there is: { short = a phone, where things stand
-- closer together, more = how much higher than usual the window is, step = what of it goes between two lines }
local function room()
  local more = math.max(0, View.h - 360)
  return { more = more, step = math.floor(more / 8), short = View.h < 330 }
end

-- The lines around the title at the top
local function drawTop()
  local W, mid = View.w, View.w / 2
  lg.setColor(C.deviceLine)
  lg.setLineWidth(1.5)
  lg.line(0, 9, mid - 92, 9, mid - 76, 3, mid + 76, 3, mid + 92, 9, W, 9)
  lg.line(0, 25, mid - 72, 25, mid - 60, 31, mid + 60, 31, mid + 72, 25, W, 25)
  lg.setLineWidth(1)
  Skin.fancy(T("menu.digivice"), 0, 9, C.device, App.fonts.talk, "center", W)
end

-- A card for each of the team, below each other
function Menu:drawTeam(o, x, w)
  local small = App.fonts.small
  for i, m in ipairs(App.state.party) do
    local y = o.short and 36 + (i - 1) * 40 or 40 + (i - 1) * (42 + o.step)
    Reuse.box(self.teamRects, x, y, w, 40).m = m
    local own = Parts.draw("member", x, y, w)
    if not own then
      lg.setColor(C.strip)
      lg.polygon("fill", x + 16, y, x + w - 12, y, x + w, y + 38, x + 16, y + 38)
      lg.setColor(C.rule)
      lg.rectangle("fill", x + 14, y + 38, w - 14, 1.5)
    end
    Skin.face(m.id, x + 19, y + 19, own and 15 or 19, m.hp > 0)
    G.text(m.name, x + 44, y + 3, nil, App.fonts.normal)
    local level = T("lv", m.level)
    G.text(level, x + w - 16 - small:getWidth(level), y + 4, { 0.75, 0.95, 1 }, small)
    require("src.ui.badges").draw("race", m.id, x + w - 35 - small:getWidth(level), y + 2)
    local gauge, gy = (w - 72) / 2, y + (own and 17 or 19) -- inside the card of the original
    Skin.gauge(T("stat.hp"), m.hp, m.stats.hp, x + 44, gy, gauge, C.hp)
    Skin.gauge(T("stat.sp"), m.sp, m.stats.sp, x + 54 + gauge, gy, gauge, C.mp)
  end
end

-- One card for those who wait
function Menu:drawReserve(o, x, w)
  local small, y = App.fonts.small, o.short and 50 or 56
  Skin.fancy(T("menu.reserve"), x + 2, y - 16, C.reserve, small)
  Skin.card("blue", x, y, w, 106 + 2 * o.step)
  for i, m in ipairs(App.state.reserve) do
    local ry = y + 4 + (i - 1) * 33
    Reuse.box(self.teamRects, x, ry, w, 32).m = m
    Skin.face(m.id, x + 20, ry + 16, 14, m.hp > 0)
    G.text(m.name, x + 39, ry + 3, nil, small:getWidth(m.name) <= w - 44 and small or App.fonts.tiny)
    G.text(T("lv", m.level), x + 39, ry + 16, { 0.85, 0.95, 1 }, small)
  end
end

-- Money, food and the place
function Menu:drawInfo(o, x, w)
  local st, small = App.state, App.fonts.small
  local y = Input.touchMode and 48 or 44
  local function info(label, value, unit)
    Skin.label(label, x, y)
    local f = small:getWidth(value .. " " .. unit) <= w and App.fonts.normal or small
    if f:getWidth(value .. " " .. unit) > w then f = small end
    G.text(value, x + w - f:getWidth(unit == "" and value or value .. " " .. unit), y + 13, nil, f)
    if unit ~= "" then G.text(unit, x + w - f:getWidth(unit), y + 13, { 0.6, 1, 0.3 }, f) end
    lg.setColor(C.rule)
    lg.rectangle("fill", x, y + 29, w, 1.5)
    y = y + (o.short and 35 or 40) + o.step
  end
  info(T("menu.money"), tostring(st.money or 0), T("menu.bit"))
  if not (App.content.farm and App.content.farm.music) then
    info(T("menu.food"), tostring(st.food or 0), T("menu.kg"))
  end
  if self.place and self.place ~= "" then info(T("menu.location"), self.place, "") end
end

-- The pages one can go to, four in a row
function Menu:drawSigns(o)
  self.signRects = Reuse.clear(self.signRects)
  local w, top = math.floor((View.w - 20) / 4), o.short and 160 or 178 + math.floor(o.more * 0.42)
  local high = o.short and 47 or 54 + o.step
  for i, s in ipairs(SIGNS) do
    local x, y = 10 + (i - 1) % 4 * w, top + math.floor((i - 1) / 4) * high
    Reuse.box(self.signRects, x, y, w - 10, 44)
    local icon = s:match("equip") and require("src.ui.icons").category("weapon")
    Skin.sign(T(s), x, y, w - 10, 44, i == self.at, self.t, s:match("%w+$"), icon)
  end
end

-- The line at the bottom: what the chosen page is for, or what has just happened
function Menu:drawHint(o)
  if o.short then -- no room for the hint, only for what has happened
    if self.note then require("src.ui.hud").toast(self.note, 1) end
    return
  end
  local W, y, look, small = View.w, 288 + math.floor(o.more * 0.75), Theme.look(), App.fonts.small
  if look then
    look.hint(26, y, W - 52, 30)
  elseif not Parts.draw("hint", 26, y + 4, W - 52) then
    lg.setColor(C.hint)
    lg.rectangle("fill", 26, y, W - 52, 30)
    lg.setColor(C.hintDot) -- a pattern of squares that runs out from both ends
    for k = 0, 9 do
      for r = 0, 4 do
        if (k + r) % 2 == 0 and k < 5 - r % 3 then
          lg.rectangle("fill", 26 + k * 6, y + r * 6, 6, 6)
          lg.rectangle("fill", W - 32 - k * 6, y + r * 6, 6, 6)
        end
      end
    end
  end
  lg.setFont(small)
  local hint = self.note or T(HINTS[self.at])
  local x = math.floor((W - small:getWidth(hint)) / 2)
  G.text(hint, x, Layout.middle(y - 1, 30, small), self.note and C.note or nil, small)
end

function Menu:drawMain()
  local look = Theme.look()
  if look and look.main then
    look.main(self, SIGNS, HINTS)
    return Skin.cross(math.floor(View.w * 0.42))
  end
  local o, W = room(), View.w
  Skin.background(self.t)
  self.backRect = Skin.footer(Input.device == "pad" and Skin.keys("primary", "choose") or T("menu.main"))
  drawTop()
  Skin.cross()

  self.teamRects = Reuse.clear(self.teamRects)
  local team = math.min(270, math.floor((W - 30) * 0.44))
  local waiting = math.floor((W - team - 44) * 0.46)
  local info = team + waiting + 38
  self:drawTeam(o, 10, team)
  self:drawReserve(o, team + 24, waiting)
  self:drawInfo(o, info, W - info - 10)
  self:drawSigns(o)
  self:drawHint(o)
end

function Menu:hint()
  local page = self.pages[TABS[self.tab]]
  if page then return page.hint and page:hint() or T(HINTS[self.tab]), page.note end
  if self.gallery then return self.eggs:hint() end
  if self.tab > 1 then return self.counts end
  if self.held then return T("menu.hint.trade") .. "\n" .. Skin.keys("primary", "trade", "secondary", "cancel") end
  local way = self:route()
  if way then return way:hint(), way.note or self.note end
  local key = App.content.game.evolve and "move" or "choose"
  return Skin.keys("primary", key) .. (Input.touchMode and "" or "\n" .. T("menu.hint.more")), self.note
end

function Menu:draw()
  G.patient = true
  self:drawPage()
  G.patient = false
end

function Menu:drawPage()
  if self.tab == 0 then return self:drawMain() end
  local name = TABS[self.tab]
  local hint, note = self:hint()
  local title = self.gallery and T("eggs.title") or T("menu." .. name)
  local x, y, w, h, back = Skin.page(title, hint, note, self.gallery and title or Skin.turns(title), self.t)
  self.backRect = back
  if self.pages[name] then return self.pages[name]:draw(x, y, w, h) end
  if self.tab == 1 then
    local lw = math.max(124, math.floor(w * 0.25))
    local under = h >= 262 and 68 or 50 -- on a phone without the line about the farm
    self:drawMembers(x, y, lw, h - under - 2)
    self:drawPlaces(x, y + h - under, lw)
    if under == 68 then
      G.text(T("menu.onfarm", #(App.state.farm or {})), x, y + h - 13, { 0.8, 0.9, 1 }, App.fonts.small)
    end
    local row = self:members()[self.sel]
    local m = self.held or row and row.m
    self.subRects = m and Digimon.draw(m, self.sub, x + lw + 12, y, w - lw - 12, h, self:route()) or nil
    if self.asking then self:drawAsking() end
    return
  end
  if self.gallery then return self.eggs:draw(x, y, w, h) end
  local lw, row = math.max(150, math.floor(w * 0.3)), self.dex:current()
  local more = App.content.habitats
  if self.eggs or more then
    self.turnRect = { x, y + h - 24, lw, 24 }
    Skin.button(
      more and T("digidex.sort", T(DexPage.ORDERS[self.dexOrder])) or T("eggs.title"),
      x,
      y + h - 24,
      lw,
      false
    )
  end
  self.dex:draw(x, y, lw, h - ((self.eggs or more) and 30 or 0))
  if more then
    self.pageRects = DexPage.tabs(self.dexPage, x + lw + 12, y, w - lw - 12, 22)
    y, h = y + 28, h - 28
  end
  if more and self.dexPage == 3 then
    DexPage.tamer(x + lw + 12, y, w - lw - 12, h)
  elseif more and row and self.dexPage == 2 then
    DexPage.scan(row.id, x + lw + 12, y, w - lw - 12, h, self.known)
  elseif row then
    Digimon.species(row.id, x + lw + 12, y, w - lw - 12, h, self.known)
  else
    G.text(T("nothing"), x + 8, y + 8, nil, App.fonts.normal)
  end
end

return Menu
