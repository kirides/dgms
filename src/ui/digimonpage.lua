-- A Digimon on the menu: the blue card with its values, its picture, and below one of five green pages, as in the
-- original.
local T = require("src.lang").text
local G = require("src.gfx")
local App = require("src.app")
local Mods = require("src.mods")
local Rules = require("data.rules")
local Combat = require("src.combat")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local Parts = require("src.ui.parts")
local Table = require("src.ui.tablepages")
local conditionText = require("src.ui.conditions")
local C = Skin.colours
local D = {}
D.PAGES = { "page.status", "page.techniques", "page.traits", "page.exp", "page.digivolution" }
-- How many of them there are: in Super Xros Wars no Digimon digivolves
function D.count() return App.content.game.evolve and #D.PAGES or #D.PAGES - 1 end
D.UNKNOWN = "---------" -- instead of the name of one that was never met, as in the original

local STATS =
  { { "atk", "digimon.atk" }, { "def", "digimon.def" }, { "spirit", "digimon.spirit" }, { "spd", "digimon.spd" } }

local function wrap(text, w, font) return select(2, (font or App.fonts.small):getWrap(text, w)) end
local function right(text, x, y, w, color, font)
  font = font or App.fonts.small
  G.text(text, x + w - font:getWidth(text), y, color, font)
end

-- The name of the mod a species comes from, nil for those of the game itself
function D.origin(id)
  local from = Mods.owner(id)
  local mod = from and Mods.find(from)
  return mod and Mods.title(mod) or from
end

-- Name, level, HP, MP and values of m, with what equipment and traits add in red. 118 px high
function D.card(m, x, y, w)
  if C.table then return Table.card(m, x, y, w) end
  local level = T("lv", m.level)
  Skin.card("blue", x, y, w, 118, m.name, nil, App.fonts.small:getWidth(level) + 8)
  right(level, x, y + 4, w - 8)
  local half = (w - 20) / 2
  Skin.gauge(T("stat.hp"), m.hp, m.stats.hp, x + 7, y + 23, half, C.hp)
  Skin.gauge(T("stat.sp"), m.sp, m.stats.sp, x + 13 + half, y + 23, half, C.mp)
  local yy = y + 43
  for _, s in ipairs(App.known(STATS)) do
    Skin.label(T(s[2]), x + 8, yy)
    local more = m.gear and m.gear[s[1]] or 0
    right(tostring((m.stats[s[1]] or 0) - more), x, yy, w - 46) -- as the original: without what is added
    if more ~= 0 then right(("%+d"):format(more), x, yy, w - 10, C.bonus) end
    yy = yy + 14
  end
  Skin.label(T("digimon.aptitude"), x + 8, yy)
  right(tostring(m.aptitude or 99), x, yy, w - 46)
end

local pages = {}
pages[1] = function(m, x, y, w, h)
  local game, sp = App.content.game, App.content.species[m.id]
  local base, names = sp.base or {}, game.quests and game.quests.personalities or {}
  local rows = {}
  local function add(label, value)
    if value then rows[#rows + 1] = { label, value } end
  end
  if m.name ~= sp.name then add(T("digimon.form"), sp.name) end
  local origin = D.origin(m.id)
  add(T("mods.origin"), origin and Layout.fit(origin, math.floor(w / 2) - 60, App.fonts.small))
  add(T("digimon.species"), sp.race and game.races and game.races[sp.race])
  add(T("digimon.personality"), names[m.personality])
  add(T("digimon.stattype"), game.statTypes and game.statTypes[base.statType])
  add(T("digimon.growth"), game.growths and game.growths[base.growth])
  add(T("digimon.friendship"), m.loyalty or Rules.loyalty)
  if App.has("stress") and not (App.content.farm and App.content.farm.music) then
    add(T("digimon.stress"), m.stress or 0)
  end
  local cw = math.floor((w - 12) / 2)
  for i, r in ipairs(rows) do
    local cx, cy = x + (i - 1) % 2 * (cw + 12), y + math.floor((i - 1) / 2) * 17
    Skin.label(r[1], cx, cy)
    if r[1] == T("digimon.friendship") then
      Skin.hearts(math.floor(r[2] / 34 + 0.5), cx + cw - 40, cy)
    elseif r[1] == T("digimon.stress") then
      love.graphics.setColor(C.trough)
      love.graphics.rectangle("fill", cx + cw - 50, cy + 3, 50, 7)
      love.graphics.setColor(1, 0.5, 0.2)
      love.graphics.rectangle("fill", cx + cw - 49, cy + 4, 48 * math.min(1, r[2] / 100), 5)
    else
      right(tostring(r[2]), cx, cy, cw)
    end
  end
  local yy = y + math.ceil(#rows / 2) * 17 + 3
  if origin then -- it is only there because of a mod
    for _, l in ipairs(wrap(T("mods.waits", origin), w)) do
      G.text(l, x, yy, { 1, 0.85, 0.45 }, App.fonts.small)
      yy = yy + 13
    end
  end
  for i, l in ipairs(wrap((sp.dex or ""):gsub("%s*\n%s*", " "), w)) do
    if i <= 3 or yy + 13 <= y + h then
      G.text(l, x, yy, { 0.88, 1, 0.92 }, App.fonts.small)
      yy = yy + 13
    end
  end
end

pages[2] = function(m, x, y, w, h)
  local names, tiny, small = App.content.game.elements or {}, App.fonts.tiny, App.fonts.small
  local list = m.skills or {}
  local most = math.floor((h - 10) / 13) -- more than fit below each other: two columns, without the elements
  if #list > most and w > 0 then
    local cw = math.floor((w - 16) / 2)
    local step = math.min(13, (h - 10) / math.ceil(#list / 2))
    for c = 0, 1 do
      local cx = x + c * (cw + 16)
      right(T("stat.sp"), cx, y - 1, cw - 70, C.note, tiny)
      G.text(T("digimon.range"), cx + cw - 66, y - 1, C.note, tiny)
      right(T("digimon.effect"), cx, y - 1, cw, C.note, tiny)
    end
    for i, s in ipairs(list) do
      local cx, yy = x + (i - 1) % 2 * (cw + 16), y + 10 + math.floor((i - 1) / 2) * step
      local name, f = Layout.fit(s.name, cw - 92, small, tiny)
      G.text(name, cx, yy, nil, f)
      right(tostring(Combat.cost(m, s)), cx, yy, cw - 70)
      Skin.range(s, cx + cw - 66, yy + 2)
      local e = s.effects and s.effects[1]
      right(e and e.value and e.value ~= 0 and tostring(e.value) or "-", cx, yy, cw)
    end
    return
  end
  local cols = { w - 150, w - 104, w - 58 }
  right(T("stat.sp"), x, y - 1, cols[1] + 14, C.note, tiny)
  G.text(T("digimon.range"), x + cols[2], y - 1, C.note, tiny)
  right(T("digimon.effect"), x, y - 1, w, C.note, tiny)
  local row = math.min(16, (h - 12) / math.max(1, #list))
  for i, s in ipairs(list) do
    local yy = y + 10 + (i - 1) * row
    G.text(s.name, x, yy, nil, small)
    local el = names[s.element]
    if el and s.element ~= 0 and small:getWidth(s.name) + tiny:getWidth(el) + 40 < cols[1] then
      G.text(el, x + small:getWidth(s.name) + 8, yy + 2, { 0.7, 1, 0.85 }, tiny)
    end
    right(tostring(Combat.cost(m, s)), x, yy, cols[1] + 14)
    Skin.range(s, x + cols[2], yy + 2)
    local e = s.effects and s.effects[1]
    right(e and e.value and e.value ~= 0 and tostring(e.value) or "-", x, yy, w)
  end
  if #list == 0 then G.text(T("digimon.nothing"), x, y + 10, nil, small) end
end

pages[3] = function(m, x, y, w, h)
  local yy, nw, rows = y, math.min(110, w * 0.35), {}
  for _, id in ipairs(m.traits or {}) do
    rows[#rows + 1] = App.content.traits and App.content.traits[id]
  end
  local own = App.content.species[m.id]
  rows[#rows + 1] = App.content.abilities and own and App.content.abilities[own.base.ability]
  local font, line, gap = App.fonts.small, 12, 5
  local function lines(t) return wrap(((t.text or ""):gsub("%s*\n%s*", " ")), w - nw, font) end
  local function height()
    local n = -gap
    for _, t in ipairs(rows) do
      n = n + math.max(1, #lines(t)) * line + gap
    end
    return n
  end
  if height() > h then gap = 1 end
  if height() > h then
    font, line, gap = App.fonts.tiny, 9, 3
  end
  for _, t in ipairs(rows) do
    Skin.label(t.name, x, yy, font)
    local text = lines(t)
    for i, l in ipairs(text) do
      G.text(l, x + nw, yy + (i - 1) * line, nil, font)
    end
    yy = yy + math.max(1, #text) * line + gap
  end
  if yy == y then G.text(T("digimon.notraits"), x, y, nil, App.fonts.small) end
end

pages[4] = function(m, x, y, w)
  local content, half = App.content, math.floor(w * 0.54)
  local races = content.game.races
  if m.raceExp and races then
    local cw = math.floor((half - 8) / 2)
    for i = 0, 7 do
      local cx, cy = x + math.floor(i / 4) * (cw + 8), y + i % 4 * 22
      Skin.label(races[i] or "", cx, cy)
      right(tostring(m.raceExp[i] or 0), cx, cy, cw)
    end
  else
    half = 0
  end
  local px, pw = x + (half > 0 and half + 14 or 0), w - (half > 0 and half + 14 or 0)
  local need = Rules.expPerLevel(m.level, content.species[m.id], content.growth)
  local top = m.level >= (m.aptitude or 99)
  for i, r in ipairs({
    { T("digimon.exphere"), m.exp },
    { T("digimon.expnext"), top and "-" or math.max(0, math.ceil(need - m.exp)) },
    { T("digimon.limit"), T("digimon.upto", (m.aptitude or 99)) },
  }) do
    local cy = y + (i - 1) * 27
    Skin.label(r[1], px, cy)
    right(tostring(r[2]), px, cy + 12, pw)
    love.graphics.setColor(C.rule)
    love.graphics.rectangle("fill", px, cy + 25, pw, 1)
  end
end

-- What it takes to get to a stop, in few words
local function needed(needs)
  local out = {}
  for _, n in ipairs(needs) do
    if n.type ~= 0 then out[#out + 1] = n.type == 1 and T("lv", n.value) or conditionText(n) end
  end
  return table.concat(out, ", ")
end

-- The columns of a species (as of Evolve.columns), whether one has it or not: the one before, itself, and what it can
-- become
function D.columns(id)
  local content = App.content
  local sp, out, next = content.species[id], {}, {}
  if sp.degeneratesTo and content.species[sp.degeneratesTo] then
    out[1] = { forms = { { id = sp.degeneratesTo, text = T("digimon.before") } }, at = 1 }
  end
  out[#out + 1] = { forms = { { id = id, now = true } }, at = 1 }
  for _, e in ipairs(sp.evolutions or {}) do
    if content.species[e.target] then
      next[#next + 1] = { id = e.target, text = needed({ { type = 1, value = e.level }, unpack(e.needs) }) }
    end
  end
  if #next > 0 then out[#out + 1] = { forms = next, at = 1, open = true } end
  return out
end

-- A dotted line around the corner: right, down or up, right
local function dotted(x, y, mx, tx, ty)
  local lg = love.graphics
  lg.setColor(C.branch)
  for px = x, mx, 3 do
    lg.rectangle("fill", px, y, 1.5, 1.5)
  end
  for py = math.min(y, ty), math.max(y, ty), 3 do
    lg.rectangle("fill", mx, py, 1.5, 1.5)
  end
  for px = mx, tx, 3 do
    lg.rectangle("fill", px, ty, 1.5, 1.5)
  end
end

-- The name in at most three lines: "WereGarurumon(Blue)" may break at a space, before a bracket and before a capital
function D.named(name, w, font)
  if font:getWidth(name) <= w then return { name } end
  local out = {}
  for part in name:gsub("(%l)(%u)", "%1\n%2"):gsub("%s*%(", "\n("):gsub(" ", "\n "):gmatch("[^\n]+") do
    local last = out[#out]
    if last and (font:getWidth(last .. part) <= w or #out == 3) then
      out[#out] = last .. part
    else
      out[#out + 1] = part:match("^%s*(.*)$")
    end
  end
  for i, l in ipairs(out) do
    out[i] = (Layout.fit(l, w, font))
  end
  return out
end

local function nameOf(form) return form.unknown and D.UNKNOWN or App.content.species[form.id].name end

-- Which columns of forms are seen and where they stand: { first, fit = how many, widths, lefts, top, high = of a row,
-- place(k, row) -> the middle of a platform in the k-th column that is seen, nil when it is not shown }
local function routePlan(columns, x, y, w, h, at, rows)
  local fit = math.min(#columns, math.max(3, math.floor(w / 100)))
  local focus = at or 1
  rows = rows or 1
  for i, c in ipairs(columns) do
    rows = math.min(3, math.max(rows, #c.forms))
    if not at and c.forms[c.at].now then focus = i end
  end
  local first = Layout.clamp(focus - fit + 2, 1, #columns - fit + 1)
  local fixed, free = 0, 0 -- the width that columns ask for, and how many share the rest
  for k = first, first + fit - 1 do
    if columns[k].w then
      fixed = fixed + columns[k].w
    else
      free = free + 1
    end
  end
  local parts = fixed > 0 and math.max(1, free) or math.max(2, columns[#columns].open and fit or 3, fit)
  local widths, lefts, left = {}, {}, 0
  for k = 1, fit do
    widths[k], lefts[k] = columns[first + k - 1].w or math.floor((w - fixed) / parts), left
    left = left + widths[k]
  end
  local high = math.min(54, math.floor(h / rows))
  local top = y + math.floor((h - rows * high) / 2)
  local function place(k, row)
    local c = columns[first + k - 1]
    local from = Layout.clamp(c.at - 2, 0, #c.forms - rows)
    if row <= from or row > from + rows then return end
    return x + lefts[k] + 26, top + (row - from) * high - 9
  end
  return { first = first, fit = fit, widths = widths, high = high, place = place }
end

-- The lines between the platforms, see D.route
local function routeLines(columns, plan, x, w)
  local lg, place, last = love.graphics, plan.place, plan.first + plan.fit - 1
  local function colour(s) lg.setColor((s.up or s.side) and not s.open and C.branch or C.way) end
  for k = 1, plan.fit do
    local column = plan.first + k - 1
    local c = columns[column]
    local tx, ty = place(k, c.at)
    if k > 1 then
      local px, py = place(k - 1, columns[column - 1].at)
      local mx = tx - 28
      for row = 1, #c.forms do
        local _, by = place(k, row)
        if by and (row ~= c.at or c.open) then dotted(px + 20, py, mx, tx - 20, by) end
      end
      colour(c.forms[c.at])
      if not c.open then
        lg.rectangle("fill", px, py - 1, mx - px + 2, 2)
        lg.rectangle("fill", mx, math.min(py, ty) - 1, 2, math.abs(ty - py) + 2)
        lg.rectangle("fill", mx, ty - 1, tx - mx, 2)
      end
    elseif column > 1 then -- it goes on to the left
      colour(c.forms[c.at])
      lg.rectangle("fill", x - 7, ty - 1, tx - x + 7, 2)
    end
    if column == last and column < #columns then -- and to the right
      local after = columns[column + 1]
      colour(after.forms[after.at])
      lg.rectangle("fill", tx, ty - 1, x + w + 7 - tx, 2)
    end
  end
end

-- A form on its platform, the middle of which is cx, cy
local function routeForm(s, cx, cy, high)
  local lg, content = love.graphics, App.content
  local stand = s.now and "stand.now" or s.ok and "stand.ok" or s.open and "stand.now" or "stand"
  local wide = (Parts.get(stand) or {}).w or 0
  if not Parts.draw(stand, cx - math.floor(wide / 2), cy - (s.now and 7 or 8)) then
    lg.setColor(0.03, 0.12, 0.2)
    lg.ellipse("fill", cx, cy + 2, 20, 7)
    lg.setColor(s.now and { 1, 0.65, 0.15 } or s.ok and { 1, 0.93, 0.35 } or { 0.2, 0.9, 0.55 })
    lg.ellipse("fill", cx, cy, 19, 6.5)
    lg.setColor(0.03, 0.25, 0.25)
    lg.ellipse("fill", cx, cy, 14, 4)
  end
  local walker = content.species[s.id].walker
  local own = walker and content.fieldSprite and content.fieldSprite(walker)
  local function figure()
    if own then
      G.fieldSprite(own, 7, love.timer.getTime() * 60, cx, cy + 2, 1, nil, content.game.shadow ~= nil)
    else
      G.digimon(content, s.id, cx, cy + 2, math.min(30, high - 9))
    end
  end
  if s.unknown then
    G.filled(s.open == false and { 0.25, 0.52, 0.27 } or C.unknown, figure) -- green in Lost Evolution
  else
    figure()
  end
end

-- What is said about a form below its name
local function routeText(s)
  if s.bare or s.unknown and s.needs then return "" end
  return s.now and T("digimon.now")
    or s.ok and T("digimon.ready")
    or s.text
    or s.back and T("digimon.before")
    or needed({ s.needs[1] })
end

-- Forms as round platforms, a column for each stage: a red line joins those it had, a golden one leads on to the chosen
-- ones, dotted ones to the others. columns: of D.columns or Evolve.columns, open = true: none is chosen; at: the column
-- one is in, or nil; rows: how many there is room for at least. When not all fit, those around the chosen one (or the
-- present form) are shown. A column with a w has this width and leaves the rest to the others; a form that is bare has
-- no words beside it. Returns their places { x, y, w, h, column, row, chosen = true for the one one is at }.
function D.route(columns, x, y, w, h, at, rows)
  local tiny, rects = App.fonts.tiny, {}
  local plan = routePlan(columns, x, y, w, h, at, rows)
  local high = plan.high
  routeLines(columns, plan, x, w)
  local function form(s, k, column, row, cx, cy)
    local top, wide = cy + 9 - high, plan.widths[k]
    local r = { cx - 24, top, wide - 5, high, column = column, row = row }
    r.chosen = column == at and row == columns[column].at
    rects[#rects + 1] = r
    if r.chosen then Skin.chosen(r[1], top + 1, r[3], high - 1) end
    routeForm(s, cx, cy, high)
    local tx, tw = cx + 21, wide - 51
    local name = s.bare and {} or D.named(nameOf(s), tw, tiny)
    local ty = top + (#name > 2 and 0 or 2)
    for _, l in ipairs(name) do
      G.text(l, tx, ty, s.now and C.note or nil, tiny)
      ty = ty + 9
    end
    local bottom = column == #columns and top + high or cy - 1 -- the lines to the next column go below
    for _, l in ipairs(wrap(routeText(s), tw, tiny)) do
      if ty + 9 > bottom then break end
      G.text(l, tx, ty, s.ok and C.note or { 0.85, 1, 0.92 }, tiny)
      ty = ty + 9
    end
  end
  for k = 1, plan.fit do
    local column = plan.first + k - 1
    for row, s in ipairs(columns[column].forms) do
      local cx, cy = plan.place(k, row)
      if cx then form(s, k, column, row, cx, cy) end
    end
  end
  return rects
end
pages[5] = function(m, x, y, w, h, route) route:draw(x, y, w, h) end

local function show(page, ...) return (C.table and Table.pages[page] or pages[page])(...) end
-- The card a page lies on
local function kind(page) return page == 5 and "grid" or C.table and Table.kinds[page] or "green" end

-- The tabs of the pages beside each other. Returns their places.
local function tabs(page, x, y, w, h, gap)
  local rects = Layout.row(D.count(), x, y, Layout.split(w, D.count(), gap), h, gap)
  for i, r in ipairs(rects) do
    Skin.bubble(T(D.PAGES[i]), r[1], r[2], r[3], r[4], C.pages[i], i == page)
  end
  return rects
end

-- All of it; returns the places of the five bubbles. route: src/ui/routepage.lua, for the fifth page
function D.draw(m, page, x, y, w, h, route)
  if page == 5 and route.view then
    D.species(route.view, x, y, w, h)
    return {}
  end
  if h < 262 then return D.beside(m, page, x, y, w, h, route) end
  local cw = math.min(190, math.floor(w * 0.5))
  D.card(m, x, y, cw)
  local free = w - cw
  if page == 5 and route.on then
    route:drawCard(x + cw + 8, y, free - 8, 118)
  else
    love.graphics.setColor(0, 0, 0, 0.3)
    love.graphics.ellipse("fill", x + cw + free / 2, y + 113, math.min(50, free * 0.36), 7)
    G.digimon(App.content, m.id, x + cw + free / 2, y + 116, math.min(116, free - 8))
  end
  local rects = tabs(page, x, y + 125, w, 19, 5)
  Skin.card(kind(page), x, y + 151, w, h - 151)
  show(page, m, x + 9, y + 158, w - 18, h - 164, route)
  if page == 5 then route:drawMenu(x, w, y + h) end
  return rects
end

-- Card, picture and, where there is room, the first page without its tabs
function D.brief(m, x, y, w, h)
  local cw = math.min(190, math.floor(w * 0.6))
  D.card(m, x, y, cw)
  local mid = x + cw + (w - cw) / 2
  love.graphics.setColor(0, 0, 0, 0.3)
  love.graphics.ellipse("fill", mid, y + 113, math.min(50, (w - cw) * 0.36), 7)
  G.digimon(App.content, m.id, mid, y + 116, math.min(116, w - cw - 8))
  if h < 200 then return end
  Skin.card("green", x, y + 125, w, h - 125)
  show(1, m, x + 9, y + 132, w - 18, h - 138)
end

-- The same on a phone, where there is more width than height: the page stands at the right of the card
function D.beside(m, page, x, y, w, h, route)
  local cw, top = math.min(180, math.floor(w * 0.4)), 34
  if page == 5 and route.on then
    route:drawCard(x, y, cw, h)
  else
    D.card(m, x, y, cw)
    love.graphics.setColor(0, 0, 0, 0.3)
    love.graphics.ellipse("fill", x + cw / 2, y + h - 8, 45, 7)
    G.digimon(App.content, m.id, x + cw / 2, y + h - 5, h - 130)
  end
  x, w = x + cw + 10, w - cw - 10
  local rects = tabs(page, x, y, w, 26, 4)
  Skin.card(kind(page), x, y + top, w, h - top)
  show(page, m, x + 9, y + top + 7, w - 18, h - top - 13, route)
  if page == 5 then route:drawMenu(x, w, y + h) end
  return rects
end

-- How the forms of a species share w: the present one needs no words, since they stand above, and the one before moves
-- to the card where it is narrow, so that what the next ones take has room. Returns the columns, the one before if it
-- is not among them, and the height they need. known: as in D.species; the others have no name and only a shadow.
function D.shared(id, w, known)
  local columns, tiny, before = D.columns(id), App.fonts.tiny, nil
  for _, c in ipairs(known and columns or {}) do
    for _, f in ipairs(c.forms) do
      f.unknown = not known[f.id]
    end
  end
  if #columns[1].forms == 1 and not columns[1].forms[1].now then
    if w < 400 and columns[#columns].open then
      before = table.remove(columns, 1).forms[1].id
    else
      columns[1].w = 112
    end
  end
  local open = columns[#columns].open and columns[#columns] or nil
  if not open then return columns, before, 40 end
  local left, most = w - 51, 1
  for _, c in ipairs(columns) do
    if c.forms[1].now then
      c.w, c.forms[1].bare = 56, true
    end
    left = left - (c.w or 0)
  end
  for _, f in ipairs(open.forms) do
    most = math.max(most, #D.named(nameOf(f), left, tiny) + #wrap(f.text, left, tiny))
  end
  return columns, before, math.min(3, #open.forms) * math.max(36, 4 + 9 * most) -- 36: a figure has room below another
end

-- A species in the DigiDex, whether one has it or not. known: { [id] = true } for those that were met, only they are
-- named and shown; without it all are.
function D.species(id, x, y, w, h, known)
  if known and not known[id] then
    Skin.card("blue", x, y, w, 62, D.UNKNOWN)
    for i, l in ipairs(wrap(T("digidex.unknown"), w - 18)) do
      G.text(l, x + 9, y + 26 + (i - 1) * 13, nil, App.fonts.small)
    end
    return
  end
  local sp, small, scan = App.content.species[id], App.fonts.small, App.state.scan[id] or 0
  local cw = math.min(190, math.floor(w * 0.5))
  local origin, dex = D.origin(id), (sp.dex or ""):gsub("%s*\n%s*", " ")
  if origin then dex = T("mods.waits", origin) .. " " .. dex end
  local text = wrap(dex, w - 18)
  local th = math.min(4, #text) * 13 + (#text > 0 and 12 or 0)
  local columns, before, need = D.shared(id, w - 18, known)
  -- the card and the picture give way when the forms below need it
  local game = App.content.game
  local race = sp.race and game.races and game.races[sp.race]
  local top =
    Layout.clamp(h - 20 - th - (th > 0 and 7 or 0) - need, 62 + (race and 17 or 0) + (before and 17 or 0), 118)
  Skin.card("blue", x, y, cw, top, sp.name)
  local yy = y + 26
  if race then
    Skin.label(T("digimon.species"), x + 8, yy)
    right(race, x, yy, cw - 10)
    yy = yy + 17
  end
  if before then
    local word = T("digimon.before")
    Skin.label(word, x + 8, yy)
    local name = known and not known[before] and D.UNKNOWN or App.content.species[before].name
    right((Layout.fit(name, cw - 26 - small:getWidth(word), small)), x, yy, cw - 10)
    yy = yy + 17
  end
  Skin.label(T("digimon.scan"), x + 8, yy)
  right(scan .. "%", x, yy, cw - 10)
  local rules = game.evolve or {}
  Skin.scan(scan, rules.convertAt or 100, rules.maxScan or 100, x + 8, yy + 17, cw - 16)
  local free = w - cw
  love.graphics.setColor(0, 0, 0, 0.3)
  love.graphics.ellipse("fill", x + cw + free / 2, y + top - 5, math.min(50, free * 0.36), 7)
  G.digimon(App.content, id, x + cw + free / 2, y + top - 2, math.min(top - 2, free - 8))
  if th > 0 then
    Skin.card("green", x, y + top + 7, w, th)
    for i = 1, math.min(4, #text) do
      G.text(text[i], x + 9, y + top + 13 + (i - 1) * 13, nil, small)
    end
    th = th + 7
  end
  Skin.card("grid", x, y + top + 7 + th, w, h - top - 7 - th)
  D.route(columns, x + 9, y + top + 14 + th, w - 18, h - top - 20 - th)
end

return D
