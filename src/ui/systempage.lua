-- Menu page: save, tamer card, settings and controls; same form as the pages in src/ui/bag.lua.
local T = require("src.lang").text
local Input = require("src.core.input")
local Skin = require("src.ui.skin")
local Theme = require("src.ui.theme")
local Layout = require("src.ui.layout")
local View = require("src.core.view")
local App = require("src.app")
local G = require("src.gfx")
local St = require("src.state")
local Settings = require("src.settings")
local Fixes = require("src.fixes")
local Games = require("src.games")
local Mods = require("src.mods")
local Saves = require("src.saves")
local Quests = require("src.quests")
local List = require("src.ui.list")
local Report = require("src.report")

local P = {}
P.__index = P
local ACTIONS = {
  { "up", "action.up" },
  { "down", "action.down" },
  { "left", "action.left" },
  { "right", "action.right" },
  { "primary", "action.primary" },
  { "secondary", "action.secondary" },
  { "menu", "action.menu" },
  { "tab_prev", "action.tab_prev" },
  { "tab_next", "action.tab_next" },
  { "farm", "action.farm" },
  { "flat", "action.flat" },
  { "fullscreen", "action.fullscreen" },
  { "fast", "action.fast" },
  { "faster", "action.faster" },
  { "slower", "action.slower" },
  { "perf", "action.perf" },
}
if love ~= nil and love._os == "Vita" then -- it is always the whole screen there
  for i = #ACTIONS, 1, -1 do
    if ACTIONS[i][1] == "fullscreen" then table.remove(ACTIONS, i) end
  end
end

-- The parts of the page, below each other at the left, and which settings (keys of Settings.list) stand in each, in
-- groups with a title. One that is named nowhere goes to the end of "performance".
local GENERAL = { { "system.settings", "language", "names", "textSpeed", "music", "effects" } }
local VIDEO = {
  { "system.display", "theme", "font", "transparent", "fullscreen", "uiScale" },
  { "system.inbattle", "battle", "pictures", "smallEnemies", "bossArt", "models" },
  { "system.onmap", "partyCards", "minimap", "mapScale", "farm", "farmScale", "farmEvents", "reflections" },
}
local SPACE = {
  { "system.places3d", "lands", "landView", "landScale", "msaa", "glass", "pfx" },
  { "system.figures3d", "walkers", "outline" },
}
local PERFORMANCE = {
  { "system.pace", "fps", "fastPictures", "saving", "sleep", "perf" },
  { "system.memory", "places", "diskCache", "compress", "direct" },
}
local NAMES = { -- the name of each part, and what stands in it
  general = { "system.tab.general", "system.hint.general" },
  video = { "system.tab.video", "system.hint.video" },
  space = { "system.tab.space", "system.hint.space" },
  input = { "system.tab.input", "system.hint.input" },
  performance = { "system.tab.performance", "system.hint.performance" },
  fixes = { "system.tab.fixes", "system.hint.fixes" },
}
local HIGH = 26 -- px for the name of a part; for a finger it is larger
local WIDE = 560 -- below this width what stands at the right goes under the list
local UNDER = { general = 78, input = 60, performance = 78, fixes = 78 } -- px for it there at least, by part
local STRIP, REST = 24, 6 -- px of its card above and below the text
local KEEP = { finger = 4, keys = 5 } -- rows of the list that stay on show, however long a text is
local WAIT, PACE = 2.5, 14 -- a text that is still too long scrolls: seconds it stands still at both ends, px per second

function P.new() return setmetatable({ list = List.new(nil, true), tab = 1, inside = false, tabRects = {} }, P) end

local function labels(action)
  local out = {}
  for _, b in ipairs(Input.bindings[action]) do
    out[#out + 1] = Input.label(b)
  end
  return #out > 0 and table.concat(out, ", ") or T("system.nothing")
end

-- The settings of the game that is loaded have changed.
local function adjust()
  if App.content.demo then return end -- its content is not that of a game
  Games.adjust(App.content)
  for _, list in ipairs({ App.state.party, App.state.reserve, App.state.farm }) do
    for _, m in ipairs(list) do
      St.refresh(App.content, m)
    end
  end
end

-- A switch for one of the fixes (src/fixes.lua)
local function fixRow(game, f)
  local on = Fixes.on(game, f.id)
  return {
    label = Fixes.title(f),
    right = T(on and "choice.on" or "choice.off"),
    fix = f,
    turns = true,
    act = function()
      Settings.fix(game, f.id, not on)
      adjust()
    end,
  }
end

-- What can be done with a bug report
local function reportRows(self)
  local rows = { { title = T("report.title") } }
  local about = { T("report.title"), T("report.about") }
  for _, r in ipairs(Report.rows(function(text) self.note = text end)) do
    rows[#rows + 1] = { label = r.label, act = r.act, about = about }
  end
  return rows
end

-- The row of a setting. `turns`: left and right change it, act(by) goes to the choice before or after.
local function settingRow(item)
  local about
  if item.restart then
    local text = T(item.label .. ".text")
    local longest = text .. "\n\n" .. T("system.waits", Settings.label(item))
    about = { T(item.label), Settings.waits(item) and longest or text, longest }
  end
  return {
    label = T(item.label),
    right = Settings.label(item) .. (Settings.waits(item) and " *" or ""),
    about = about,
    turns = true,
    act = function(by) Settings.cycle(item, by) end,
  }
end

local function addGroups(rows, groups)
  for _, group in ipairs(groups) do
    rows[#rows + 1] = { title = T(group[1]) }
    for i = 2, #group do
      local item = Settings.item(group[i]) -- some are not there on every device
      if item then rows[#rows + 1] = settingRow(item) end
    end
  end
end

-- The settings that no part names
local function others()
  local named, out = {}, {}
  for _, groups in ipairs({ GENERAL, VIDEO, SPACE, PERFORMANCE }) do
    for _, group in ipairs(groups) do
      for i = 2, #group do
        named[group[i]] = true
      end
    end
  end
  for _, item in ipairs(Settings.list) do
    if not named[item.key] and not item.restart then out[#out + 1] = item end
  end
  return out
end

local ROWS = {}

function ROWS.general(self)
  local rows = {
    {
      label = T("system.save"),
      act = function() self.note = Saves.write(App.state, App.content) and T("saved") or T("notsaved") end,
    },
  }
  if not App.content.demo then
    rows[2] = {
      label = T("system.newslot"),
      act = function()
        local before, play = App.content.slot, App.state.play
        App.content.slot, App.state.play = Saves.free(App.content.game.id), nil -- a playthrough of its own from here on
        if St.save(App.state, App.content) then
          self.note = T("system.inslot", App.content.slot)
        else
          App.content.slot, App.state.play, self.note = before, play, T("notsaved")
        end
      end,
    }
  end
  rows[#rows + 1] = {
    label = T("system.list"),
    act = function()
      if not self.leave then
        self.leave, self.note = true, T("system.lost")
        return
      end
      require("src.core.scenes").switch(require("src.scenes.title").new())
    end,
  }
  addGroups(rows, GENERAL)
  for _, r in ipairs(reportRows(self)) do
    rows[#rows + 1] = r
  end
  return rows
end

function ROWS.video()
  local rows = {}
  addGroups(rows, VIDEO)
  return rows
end

function ROWS.space()
  local rows = {}
  addGroups(rows, SPACE)
  return rows
end

function ROWS.input(self)
  local rows = { { title = T("system.controls") } }
  for _, a in ipairs(ACTIONS) do
    local first = Input.binding(a[1]) or Input.bindings[a[1]][1]
    rows[#rows + 1] = {
      label = T(a[2]),
      right = first and Input.label(first) or "-",
      action = a[1],
      act = function() self:rebind(a[1], T(a[2])) end,
    }
  end
  rows[#rows + 1] = {
    label = T("system.reset"),
    act = function()
      Input.reset()
      Input.save()
      self.note = T("system.isreset")
    end,
  }
  return rows
end

function ROWS.performance(self)
  local rows = {}
  addGroups(rows, PERFORMANCE)
  for _, item in ipairs(others()) do
    rows[#rows + 1] = settingRow(item)
  end
  rows[#rows + 1] = { title = T("system.speed") } -- they count after a restart
  for _, item in ipairs(Settings.list) do
    if item.restart then rows[#rows + 1] = settingRow(item) end
  end
  rows[#rows + 1] = {
    label = T("system.restart"),
    dim = not Settings.waits(),
    about = { T("system.restart"), T("system.restart.text") },
    act = function()
      if self.leave then return love.event.quit("restart") end
      self.leave, self.note = true, T("system.restart.lost")
    end,
  }
  return rows
end

-- What belongs to the game that is loaded: its fixes, and the options of its mods
function ROWS.fixes()
  local rows, game = {}, App.content.game
  if #(game.fixes or {}) > 0 then rows[1] = { title = T("system.fixes", game.title) } end
  for _, f in ipairs(game.fixes or {}) do
    rows[#rows + 1] = fixRow(game, f)
  end
  for _, mod in ipairs(App.content.demo and {} or Mods.list(game)) do -- on or off as a whole: only in the launcher
    if mod.options and Mods.on(mod) and Mods.source(mod, game.id) then
      rows[#rows + 1] = { title = T("system.mod", Mods.title(mod)) }
      for _, o in ipairs(mod.options) do
        local title = Mods.optionTitle(mod, o)
        rows[#rows + 1] = {
          label = title,
          right = Mods.choice(mod, o),
          about = { title, Mods.optionAbout(mod, o) },
          act = function()
            Settings.mod(mod.id .. "." .. o.id, Mods.next(mod, o))
            adjust()
          end,
        }
      end
    end
  end
  return rows
end

-- The parts there are: that of the game only where it has something in it
local function parts()
  local out = { "general", "video", "space", "input", "performance" }
  if #ROWS.fixes() > 0 then out[#out + 1] = "fixes" end
  return out
end

function P:show(tab)
  self.tab, self.note, self.leave = tab, nil, nil
  self.list = List.new(nil, true)
  self:refresh()
end

function P:refresh()
  self.had, self.parts = nil, parts()
  self.tab = math.min(self.tab, #self.parts)
  self.list:set(ROWS[self.parts[self.tab]](self))
end

-- The next key, button or stick direction replaces those of its kind for this action. If another action used it, that
-- one gets the old one in exchange, so that no action is left without.
function P:rebind(action, label)
  self.note = T("system.press", label)
  Input.captureNext(function(new)
    local kind = new:match("^%a+")
    local function same(b) return b:match("^%a+") == kind end
    local old, list = nil, {}
    for _, b in ipairs(Input.bindings[action]) do
      if same(b) then
        old = old or b
      elseif b ~= new then
        list[#list + 1] = b
      end
    end
    table.insert(list, 1, new)
    local other
    for name, l in pairs(Input.bindings) do
      if name ~= action then
        for _, b in ipairs(l) do
          if b == new then other = name end
        end
      end
    end
    Input.bind(action, list)
    if other and old and old ~= new then
      local left = false
      for _, b in ipairs(Input.bindings[other]) do
        left = left or same(b)
      end
      if not left then
        table.insert(Input.bindings[other], 1, old)
        Input.bind(other, Input.bindings[other])
      end
    end
    Input.save()
    self.note = T("system.isnow", label, Input.label(new))
    self:refresh()
  end)
end

-- Does what the chosen row is for; by: -1 for the choice before.
function P:act(by)
  local row = self.list:current()
  if not row then return end
  self.note = nil
  row.act(by)
  if App.content then self:refresh() end -- not on the way to the launcher
end

-- The cursor is either on the names of the parts, or `inside`: in the list of one.
function P:pressed(a, isRepeat)
  local by = (a == "up" or a == "left") and -1 or 1
  if not self.inside then
    if a == "up" or a == "down" then
      self:show((self.tab - 1 + by) % #self.parts + 1)
    elseif a == "right" or a == "primary" then
      self.inside = true
    else
      return a == "left"
    end
    return true
  end
  if a == "up" or a == "down" then
    self.note, self.leave = nil, nil
    -- past the end it goes on at the other one, but not while the button is held
    if not self.list:move(by) and not isRepeat then
      self.list.sel = by < 0 and #self.list.rows or 1
      if not self.list:current() then self.list:move(-by) end
    end
  elseif a == "left" or a == "right" then
    local row = self.list:current()
    if row and row.turns then
      self:act(by)
    elseif a == "left" then
      self:leaveList()
    end
  elseif a == "primary" then
    self:act(1)
  elseif a == "secondary" and not Input.touchMode then -- a finger has the names of the parts at hand all the time
    self:leaveList()
  else
    return false
  end
  return true
end

function P:leaveList()
  self.inside, self.note, self.leave = false, nil, nil
end

function P:pointer(x, y)
  for i, r in ipairs(self.tabRects) do
    if self.parts[i] and Layout.holds(r, x, y) then
      self.inside = false
      return i ~= self.tab and self:show(i)
    end
  end
  local before = self.list.sel
  if self.list:click(x, y) == nil then return end
  if self.list.sel ~= before then self.leave = nil end -- another row does not confirm the last one
  self.inside = true
  self:act(1)
end

function P:hint()
  local row = self.list:current()
  local text = T(self.inside and NAMES[self.parts[self.tab]][2] or "menu.hint.system") .. "\n"
  if Input.touchMode then return text .. Skin.keys("primary", "change", "secondary", "back") end
  if not self.inside then return text .. Skin.keys("primary", "choose", "secondary", "back") end
  if row and row.turns then return text .. Skin.keys("primary", "change", "secondary", "parts") end
  return text .. Skin.keys("primary", "choose", "secondary", "parts")
end

-- The name of the player
local function nameplate(x, y, w)
  local small, normal, r = App.fonts.small, App.fonts.normal, x + w
  if not require("src.ui.parts").draw("name", x, y, w) then
    love.graphics.setColor(Skin.colours.nameplate)
    -- stylua: ignore
    love.graphics.polygon("fill", x, y, r - 10, y, r, y + 10, r, y + 22, x + 10, y + 22, x, y + 12)
  end
  local style = { { 1, 1, 1 }, { 1, 1, 1 }, Skin.colours.nameEdge }
  Skin.fancy(T("system.name"), x + 20, Layout.middle(y, 22, small), style, small)
  local name = App.state.name or App.content.game.playerName or T("tamer")
  G.text(name, x + math.floor(w * 0.4), Layout.middle(y, 22, normal), nil, normal)
end

-- The names of the parts, below each other
function P:drawTabs(x, y, w)
  local lg, font = love.graphics, App.fonts.small
  local high = Input.touchMode and 40 or HIGH
  for i, id in ipairs(self.parts) do
    local ty = y + (i - 1) * high
    if i == self.tab then
      Skin.chosen(x, ty, w, high - 4, self.inside)
    else
      lg.setColor(Skin.colours.row or { 0, 0, 0, 0.3 })
      lg.rectangle("fill", x, ty, w, high - 4, 3, 3)
    end
    local text = T(NAMES[id][1]) .. (id == "performance" and Settings.waits() and " *" or "")
    local name, f = Layout.fit(text, w - 14, font, App.fonts.tiny)
    G.text(name, x + 8, Layout.middle(ty, high - 4, f), nil, f)
    self.tabRects[i] = { x, ty, w, high }
  end
end

function P:drawList(x, y, w, h)
  local row = self.inside and not Input.touchMode and self.list:current()
  local value = row and row.right
  if row and row.turns then row.right = "< " .. value .. " >" end
  self.list:draw(x, y, w, h, self.inside)
  if row then row.right = value end
end

-- What is told about a row: title, text, and the longest the text can get; nil where there is nothing
local function told(row)
  if row and row.fix then
    local text = Fixes.describe(App.content, row.fix)
    return Fixes.title(row.fix), text, text
  elseif row and row.about then
    return row.about[1], row.about[2], row.about[3] or row.about[2]
  end
end

local function tall(text, font, w)
  local _, lines = font:getWrap(text, w)
  return #lines * font:getHeight() * font:getLineHeight()
end

-- Writes a text of any length into a box: where it is too long without empty lines, then in small letters, and if that
-- does not help it scrolls by itself.
function P:explain(text, x, y, w, h)
  local lg, small, now = love.graphics, App.fonts.small, love.timer.getTime()
  local f = self.fitted
  if not f or f.text ~= text or f.w ~= w or f.h ~= h or f.small ~= small then -- worked out once, not in each picture
    f = { text = text, w = w, h = h, small = small, shown = text, font = small, since = now }
    f.high = tall(text, small, w)
    if f.high > h then
      f.shown = text:gsub("\n\n+", "\n")
      f.high = tall(f.shown, small, w)
    end
    if f.high > h then
      f.font = App.fonts.tiny
      f.high = tall(f.shown, f.font, w)
    end
    self.fitted = f
  end
  local off, way = 0, f.high - h
  if way > 0 then off = Layout.clamp(((now - f.since) % (2 * WAIT + way / PACE) - WAIT) * PACE, 0, way) end
  View.scissor(x, y, w, h)
  lg.setFont(f.font)
  lg.setColor(1, 1, 1)
  lg.printf(f.shown, x, y - math.floor(off), w)
  View.scissor()
end

-- Height of the box under the list: enough for the longest text of the part, so that it stays the same from row to row
function P:under(w, h)
  local rows, font = self.list.rows, App.fonts.small
  if self.sized ~= rows or self.sizedFor ~= w or self.sizedFont ~= font then
    self.sized, self.sizedFor, self.sizedFont = rows, w, font
    self.need = UNDER[self.parts[self.tab]] or 0
    for _, row in ipairs(rows) do
      local _, _, text = told(row)
      if text then self.need = math.max(self.need, math.ceil(tall(text, font, w - 14)) + STRIP + REST) end
    end
  end
  local keep = (Input.touchMode and KEEP.finger or KEEP.keys) * List.row() + 2 * List.FRAME
  return math.min(self.need, h - keep - 6)
end

-- What the tamer card tells: { { label, value }, ... }; long: as on the card of Lost Evolution
function P:facts(long, girl)
  local st, content, out = App.state, App.content, {}
  local function add(label, value) out[#out + 1] = { label, tostring(value) } end
  local progress = content.game.progress
  if progress then
    local rank = st.rank
    for i, flag in ipairs(progress.flags or {}) do -- Lost Evolution: each won examination
      if st.flags[flag] then rank = i end
    end
    add(T("system.rank"), progress.ranks[rank or 0] or rank)
    add(T("system.points"), st.points or 0)
    local goal = progress.tiers and progress.tiers[St.count(st, content, "tier") + 1]
    if goal then add(T("system.next"), goal) end
  end
  if long then
    if not self.had then -- counted once each time the page is opened: there are hundreds of species
      local gallery, _, had = Quests.gallery(st, content)
      self.had = math.floor(100 * had / math.max(1, #gallery)) .. "%"
    end
    add(T("system.gender"), T(girl and "system.girl" or "system.boy"))
    add(T("system.collected"), self.had)
  end
  local t = math.floor(st.time or 0)
  add(T("system.time"), ("%d:%02d"):format(math.floor(t / 3600), math.floor(t / 60) % 60))
  add(T("system.digimon"), #st.party + #st.reserve + #st.farm)
  if content.quests then
    add(
      T("system.quests"),
      content.union and (require("src.union").of(content).count(st, content)) or Quests.count(st, content)
    )
  end
  if long then
    add(T("system.saves"), st.vars.saves or 0)
    add(T("system.fled"), st.vars.fled or 0)
  end
  return out
end

-- Under the list, where there is no room beside it: the same in short
function P:drawUnder(x, y, w, h)
  local row, small = self.list:current(), App.fonts.small
  local title, text = told(row)
  if row and row.action then
    title, text = T("system.used"), labels(row.action)
  end
  local name = App.state.name or App.content.game.playerName or T("tamer")
  local top = Skin.card("green", x, y, w, h, title or T("system.info") .. ": " .. name) + 2
  if text then return self:explain(text, x + 7, top, w - 14, y + h - top - 4) end
  local wide = math.floor((w - 14) / 2)
  for i, fact in ipairs(self:facts(false)) do -- in two columns
    local fx, fy = x + 7 + (i - 1) % 2 * wide, top + math.floor((i - 1) / 2) * 17
    if fy + 15 > y + h then break end
    local value = small:getWidth(fact[2])
    local label, f = Layout.fit(fact[1], wide - value - 24, small, App.fonts.tiny)
    G.text(label, fx, fy, nil, f)
    G.text(fact[2], fx + wide - 18 - value, fy, { 0.85, 1, 0.92 }, small)
  end
end

-- The parts, the list of the chosen one, and at the right what a fix does, or the tamer card and the keys of the
-- chosen action
function P:draw(x, y, w, h)
  local st, content, small = App.state, App.content, App.fonts.small
  if self.device ~= Input.device or self.pad ~= Input.pad then -- the rows name keys or buttons
    self.device, self.pad = Input.device, Input.pad
    self:refresh()
  end
  local narrow = w < WIDE
  local tw = narrow and 92 or 108
  self:drawTabs(x, y, tw)
  x, w = x + tw + 8, w - tw - 8
  if narrow then
    local under = self:under(w, h)
    if under == 0 then return self:drawList(x, y, w, h) end
    self:drawList(x, y, w, h - under - 6)
    return self:drawUnder(x, y + h - under, w, under)
  end
  local lw = math.min(300, math.floor(w * 0.56))
  self:drawList(x, y, lw, h)
  local row, dx = self.list:current(), x + lw + 12
  local dw, yy = x + w - dx, y + 2
  local title, text = told(row)
  if text then
    local top = Skin.card("green", dx, yy, dw - 6, h - 4, title) + 2
    return self:explain(text, dx + 7, top, dw - 20, yy + h - 4 - top - 4)
  end
  Skin.fancy(T("system.info"), dx, yy, Skin.colours.gold, App.fonts.big)
  yy = yy + 28
  local faces = not Theme.get() and content.menuSprite and content.game.classic and content.game.classic.tamers
  local girl = content.game.maps and content.game.maps.hero and st.flags[content.game.maps.hero.girlFlag]
  if faces then -- as on the tamer card of Lost Evolution
    Skin.card("tray", dx, yy - 1, dw - 4, 36)
    nameplate(dx + 6, yy + 6, dw - 76)
    G.frame(content.menuSprite(faces[girl and 2 or 1]), 0, dx + dw - 68, yy - 30)
    yy = yy + 41
  else
    nameplate(dx, yy, dw)
    yy = yy + 30
  end
  local bottom = y + h - (row and row.action and 52 or 0)
  local function line(label, value)
    if yy + 15 > bottom then return end
    if faces then
      Skin.label(label, dx + 4, yy)
    else
      G.text(label, dx + 4, yy, nil, small)
    end
    G.text(tostring(value), dx + dw - 10 - small:getWidth(tostring(value)), yy, { 0.85, 1, 0.92 }, small)
    love.graphics.setColor(Skin.colours.rule)
    love.graphics.rectangle("fill", dx, yy + 14, dw - 6, 1)
    yy = yy + 18
  end
  for _, fact in ipairs(self:facts(faces, girl)) do
    line(fact[1], fact[2])
  end
  if row and row.action then
    yy = yy + 6
    local top = Skin.card("green", dx, yy, dw - 6, y + h - yy, T("system.used"))
    love.graphics.setFont(small)
    love.graphics.setColor(1, 1, 1)
    love.graphics.printf(labels(row.action), dx + 7, top, dw - 20)
  end
end

return P
