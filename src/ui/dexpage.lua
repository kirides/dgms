-- What the DigiDex shows besides the text about a species, as in World DS, Dawn and Dusk: four orders of its list, the
-- page with the scan data, and "Tamer Info". content.habitats: see src/rom/shared.lua. Seen in melonDS; rules from World
-- DS overlay 6, 0x02299854 to 0x02299A90 and 0x02298768, and Dawn overlay 7, 0x022A2B94 to 0x022A2CB4.
local T = require("src.lang").text
local App = require("src.app")
local G = require("src.gfx")
local Quests = require("src.quests")
local Layout = require("src.ui.layout")
local Skin = require("src.ui.skin")
local P = {}
P.ORDERS = { "digidex.number", "digidex.name", "digidex.species", "digidex.scan" } -- in the order of the wheel
P.PAGES = { "digidex.profile", "digidex.scaninfo", "digidex.tamer" }

local RACE, SCAN = 3, 4
local PICTURE = 96
local LINE = 17

-- Sorts the rows of Quests.gallery. By number and by name those one has not met keep their places, by species and by
-- scan data they come last; what is equal stays in the order of the numbers.
function P.sort(rows, order, state, content)
  if order == 1 then return rows end
  local function key(g)
    local sp = content.species[g.id]
    if order == 2 then return sp.byName or content.count + g.number end
    if not g.met then return math.huge end
    if order == RACE then return sp.base and sp.base.race or sp.race or 0 end
    return -(state.scan[g.id] or 0)
  end
  local keys = {}
  for _, g in ipairs(rows) do
    keys[g] = key(g)
  end
  table.sort(rows, function(a, b)
    if keys[a] ~= keys[b] then return keys[a] < keys[b] end
    return a.number < b.number
  end)
  return rows
end

local function line(label, value, x, y, w)
  Skin.label(label, x, y)
  local f = App.fonts.small
  local text = Layout.fit(value, w - f:getWidth(label) - 10, f)
  G.text(text, x + w - f:getWidth(text), y, nil, f)
end

-- Where species id lives, who befriended it, how often it was met and defeated, and how much of it is scanned. Of one
-- that was not met it says nothing.
function P.scan(id, x, y, w, h, known)
  local state, content = App.state, App.content
  local sp, scan, rules = content.species[id], state.scan[id] or 0, content.game.evolve or {}
  local wide = w >= 2 * PICTURE + 70 -- else the lines stand under the picture
  local tall = 26 + (wide and PICTURE or PICTURE + 6 + 5 * LINE + 10) + 10
  Skin.card("blue", x, y, w, math.min(h, tall), known[id] and sp.name or T("digidex.unknown"))
  if not known[id] then return end
  local place = content.habitats[sp.base and sp.base.habitat or -1]
  local picture = place and place.picture and content.menuSprite and content.menuSprite(place.picture)
  if picture then G.frame(picture, 0, x + 9, y + 26) end
  local lx, ly = wide and x + 9 + PICTURE + 10 or x + 9, wide and y + 26 or y + 26 + PICTURE + 6
  local lw = x + w - 10 - lx
  local rows = {
    { "digidex.habitat", place and place.name or "----" },
    { "digidex.friend", state.owned and state.owned[id] and (state.name or T("tamer")) or "----" },
    { "digidex.seen", tostring(state.seen and state.seen[id] or 0) },
    { "digidex.beaten", tostring(state.beaten and state.beaten[id] or 0) },
    { "digimon.scan", scan .. "%" },
  }
  for i, row in ipairs(rows) do
    line(T(row[1]), row[2], lx, ly + (i - 1) * LINE, lw)
  end
  Skin.scan(scan, rules.convertAt or 100, rules.maxScan or 100, lx, ly + 5 * LINE + 1, lw)
end

local function percent(tenths) return ("%d.%d%%"):format(math.floor(tenths / 10), tenths % 10) end

-- What the player has done so far
function P.tamer(x, y, w, h)
  local r = Quests.record(App.state, App.content)
  local rows = {
    { "tamer.dex", percent(r.dex) },
    { "tamer.quests", percent(r.quests) },
    { "tamer.beaten", tostring(r.beaten) },
    { "tamer.damage", tostring(r.damage) },
    { "tamer.level", T("tamer.lv", r.level) },
  }
  Skin.card("blue", x, y, w, math.min(h, 32 + #rows * LINE), App.state.name or T("tamer"))
  for i, row in ipairs(rows) do
    line(T(row[1]), row[2], x + 9, y + 26 + (i - 1) * LINE, w - 19)
  end
end

-- The names of the pages, for a finger; returns their places
function P.tabs(page, x, y, w, h)
  local rects = Layout.row(#P.PAGES, x, y, Layout.split(w, #P.PAGES, 4), h, 4)
  for i, r in ipairs(rects) do
    Skin.bubble(T(P.PAGES[i]), r[1], r[2], r[3], r[4], Skin.colours.pages[i], i == page)
  end
  return rects
end

return P
