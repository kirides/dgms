-- Menu page: save, tamer card, settings and controls; same form as the pages in src/ui/bag.lua.
local T = require("src.lang").text
local Input = require("src.core.input")
local Skin = require("src.ui.skin")
local Theme = require("src.ui.theme")
local Layout = require("src.ui.layout")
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

-- The two parts of the page; left and right change between them
local TABS = { "system.tab.game", "system.tab.speed" }
local STRIP = 22 -- px for their names

function P.new() return setmetatable({ list = List.new(nil, true), tab = 1, tabRects = {} }, P) end

local function labels(action)
  local out = {}
  for _, b in ipairs(Input.bindings[action]) do
    out[#out + 1] = Input.label(b)
  end
  return #out > 0 and table.concat(out, ", ") or T("system.nothing")
end

-- The settings of the game that is loaded have changed.
local function adjust()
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

-- The switches for speed: they count after a restart
local function speedRows(self)
  local rows = { { title = T("system.speed") } }
  for _, item in ipairs(Settings.list) do
    if item.restart then
      local text = T(item.label .. ".text")
      if Settings.waits(item) then text = text .. "\n\n" .. T("system.waits", Settings.label(item)) end
      rows[#rows + 1] = {
        label = T(item.label),
        right = Settings.label(item) .. (Settings.waits(item) and " *" or ""),
        about = { T(item.label), text },
        act = function() Settings.cycle(item) end,
      }
    end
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

function P:show(tab)
  self.tab, self.note, self.leave = tab, nil, nil
  self.list = List.new(nil, true)
  self:refresh()
end

function P:refresh()
  self.had = nil
  if self.tab == 2 then return self.list:set(speedRows(self)) end
  local rows = {
    {
      label = T("system.save"),
      act = function() self.note = Saves.write(App.state, App.content) and T("saved") or T("notsaved") end,
    },
    { title = T("system.settings") },
  }
  if not App.content.demo then
    table.insert(rows, 2, {
      label = T("system.newslot"),
      act = function()
        local before = App.content.slot
        App.content.slot = Saves.free(App.content.game.id)
        if St.save(App.state, App.content) then
          self.note = T("system.inslot", App.content.slot)
        else
          App.content.slot, self.note = before, T("notsaved")
        end
      end,
    })
  end
  for _, item in ipairs(Settings.list) do
    if not item.restart then
      rows[#rows + 1] =
        { label = T(item.label), right = Settings.label(item), act = function() Settings.cycle(item) end }
    end
  end
  local game = App.content.game
  if #(game.fixes or {}) > 0 then rows[#rows + 1] = { title = T("system.fixes", game.title) } end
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
  rows[#rows + 1] = { title = T("system.controls") }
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
    label = T("system.list"),
    act = function()
      if not self.leave then
        self.leave, self.note = true, T("system.lost")
        return
      end
      require("src.core.scenes").switch(require("src.scenes.title").new())
    end,
  }
  rows[#rows + 1] = {
    label = T("system.reset"),
    act = function()
      Input.reset()
      Input.save()
      self.note = T("system.isreset")
    end,
  }
  for _, r in ipairs(reportRows(self)) do
    rows[#rows + 1] = r
  end
  self.list:set(rows)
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

function P:pressed(a)
  if a == "left" or a == "right" then
    self:show(self.tab % #TABS + 1)
    return true
  end
  if a == "up" or a == "down" then
    self.list:move(a == "up" and -1 or 1)
    self.note, self.leave = nil, nil
    return true
  end
  if a == "primary" then
    local row = self.list:current()
    if row then
      self.note = nil
      row.act()
      if App.content then self:refresh() end -- not on the way to the launcher
    end
    return true
  end
  return false
end

function P:pointer(x, y)
  for i, r in ipairs(self.tabRects) do
    if Layout.holds(r, x, y) then return i ~= self.tab and self:show(i) end
  end
  if self.list:click(x, y) ~= nil then self:pressed("primary") end
end

function P:hint() return T("menu.hint.system") .. "\n" .. Skin.keys("primary", "change", "right", "part") end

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

-- The names of the parts, over the whole width of the list
function P:drawTabs(x, y, w)
  local lg, font, wide = love.graphics, App.fonts.small, math.floor(w / #TABS)
  for i, id in ipairs(TABS) do
    local tx = x + (i - 1) * wide
    if i == self.tab then
      Skin.chosen(tx, y, wide - 3, STRIP - 5)
    else
      lg.setColor(Skin.colours.row or { 0, 0, 0, 0.3 })
      lg.rectangle("fill", tx, y, wide - 3, STRIP - 5, 3, 3)
    end
    local text = T(id) .. (i == 2 and Settings.waits() and " *" or "")
    G.text(
      text,
      tx + math.floor((wide - 3 - font:getWidth(text)) / 2),
      Layout.middle(y, STRIP - 5, font),
      i ~= self.tab and Skin.colours.dim or nil,
      font
    )
    self.tabRects[i] = { tx, y - 4, wide, STRIP }
  end
end

-- The list at the left; at the right what a fix does, or the tamer card and the keys of the chosen action
function P:draw(x, y, w, h)
  local st, content, small = App.state, App.content, App.fonts.small
  local lw = math.min(290, math.floor(w * 0.5))
  if self.device ~= Input.device or self.pad ~= Input.pad then -- the rows name keys or buttons
    self.device, self.pad = Input.device, Input.pad
    self:refresh()
  end
  self:drawTabs(x, y, lw)
  self.list:draw(x, y + STRIP, lw, h - STRIP)
  local row, dx = self.list:current(), x + lw + 16
  local dw, yy = x + w - dx, y + 2
  if row and (row.fix or row.about) then
    local title, text =
      row.fix and Fixes.title(row.fix) or row.about[1], row.fix and Fixes.describe(content, row.fix) or row.about[2]
    local top = Skin.card("green", dx, yy, dw - 6, h - 4, title)
    love.graphics.setFont(small)
    love.graphics.setColor(1, 1, 1)
    love.graphics.printf(text, dx + 7, top + 2, dw - 20)
    return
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
  local progress = content.game.progress
  if progress then
    local rank = st.rank
    for i, flag in ipairs(progress.flags or {}) do -- Lost Evolution: each won examination
      if st.flags[flag] then rank = i end
    end
    line(T("system.rank"), progress.ranks[rank or 0] or rank)
    line(T("system.points"), st.points or 0)
    local goal = progress.tiers and progress.tiers[St.count(st, content, "tier") + 1]
    if goal then line(T("system.next"), goal) end
  end
  if faces then
    if not self.had then -- counted once each time the page is opened: there are hundreds of species
      local gallery, _, had = Quests.gallery(st, content)
      self.had = math.floor(100 * had / math.max(1, #gallery)) .. "%"
    end
    line(T("system.gender"), T(girl and "system.girl" or "system.boy"))
    line(T("system.collected"), self.had)
  end
  local t = math.floor(st.time or 0)
  line(T("system.time"), ("%d:%02d"):format(math.floor(t / 3600), math.floor(t / 60) % 60))
  line(T("system.digimon"), #st.party + #st.reserve + #st.farm)
  if content.quests then
    line(
      T("system.quests"),
      content.union and (require("src.union").of(content).count(st, content)) or Quests.count(st, content)
    )
  end
  if faces then
    line(T("system.saves"), st.vars.saves or 0)
    line(T("system.fled"), st.vars.fled or 0)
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
