-- What farms, their goods and trainings do, in words. Records: content.farm, see src/rom/farm.lua.
local W = require("src.lang").text
local App = require("src.app")
local G = require("src.gfx")
local Farm = require("src.farm")
local T = {}

local WHAT = {
  hp = "stat.hp",
  sp = "stat.sp",
  atk = "stat.atk",
  def = "stat.def",
  spirit = "stat.spirit",
  spd = "stat.spd",
  aptitude = "effect.aptitude",
  stress = "effect.stress",
  loyalty = "effect.loyalty",
  food = "farm.food",
  money = "effect.money",
  exp = "stat.exp",
  rate = "effect.rate",
  resist = "effect.resist",
}

function T.race(r)
  return r == "all" and W("effect.all") or App.content.game.races and App.content.game.races[r] or tostring(r)
end

local function name(e)
  local elements = App.content.game.elements or {}
  if e.what == "resist" then return W("effect.element", (elements[e.element] or "?")) end
  if e.what == "exp" or e.what == "rate" then
    return (e.race == "all" and "" or T.race(e.race) .. " ") .. W(WHAT[e.what])
  end
  return WHAT[e.what] and W(WHAT[e.what]) or e.what
end

-- An effect of goods or a training: "ATK +2 (70%)"
function T.effect(e)
  if e.values and e.what == "resist" and e.element == "all" then return W("effect.allresist", e.value) end
  if e.what == "event" then return W("effect.event") end
  local unit = e.what == "food" and " " .. W("menu.kg")
    or e.what == "rate" and "%"
    or e.what == "money" and " " .. W("menu.bit")
    or ""
  return ("%s %s%d%s%s"):format(
    name(e),
    e.value > 0 and "+" or "",
    e.value,
    unit,
    e.chance < 100 and " (" .. e.chance .. "%)" or ""
  )
end

-- What changed for a Digimon, a result of Farm.train or Farm.day
function T.change(c)
  if c.value then return ("%s +%d"):format(name(c), c.value) end
  return ("%s %d > %d"):format(name(c), c.from, c.to)
end

-- How a deed turned out, and two lines about it
T.WAYS = { "effect.wrong", "effect.nothing", "effect.well", "effect.verywell" }
function T.said(d) -- the words of the game, where it has some
  local g = d.good and App.content.farm.goods[d.good]
  local l = g and g.levels and g.levels[d.level or 1]
  return l and l.said and T.flow(l.said[d.done == false and 2 or 1])
end

function T.deed(d)
  if T.said(d) then return { d.m.name .. ": " .. App.content.farm.goods[d.good].name, T.said(d) } end
  local g, words = d.good and App.content.farm.goods[d.good], {}
  for i, c in ipairs(d.changes or {}) do
    if i <= 2 then words[i] = T.change(c) end
  end
  return {
    d.m.name .. (g and ": " .. g.name or ""),
    #words > 0 and table.concat(words, ", ") or W(T.WAYS[d.outcome or 2]),
  }
end

-- Text lines at x, y, wrapped to w; returns the y below.
function T.lines(lines, x, y, w)
  local f = App.fonts.small
  for _, l in ipairs(lines) do
    local color = type(l) == "table" and l.color or { 1, 1, 1 }
    local _, wrapped = f:getWrap(type(l) == "table" and l.text or l, w)
    for _, s in ipairs(wrapped) do
      G.text(s, x, y, color, f)
      y = y + 14
    end
  end
  return y
end

-- A text of the game without its line breaks, which are made for a narrower screen.
function T.flow(s) return (s:gsub("([/-])\n", "%1"):gsub("%s*\n%s*", " ")) end

-- A kind of goods at a level
function T.goods(kind, level, left)
  local g = App.content.farm.goods[kind]
  local l, out = g.levels[level], {}
  if App.content.farm.music then -- goods for a farm island
    local e = l.effect
    out[1] = g.size and W("effect.takes", g.size)
    if g.workshop then
      local w = App.content.farm.workshops[g.workshop]
      out[1] = { text = W("farm.worktext"), color = { 0.6, 1, 0.7 } }
      if w.text then out[2] = T.flow(w.text) end
      for q = #w.needs, 1, -1 do
        local words = {}
        for _, n in ipairs(w.needs[q]) do
          if n[1] == "level" then words[#words + 1] = W("farm.need.level", n[2]) end
          if n[1] == "loyalty" then words[#words + 1] = W("farm.need.loyalty", n[2]) end
        end
        out[#out + 1] = W("farm.quality", #w.needs + 1 - q, table.concat(words, ", "))
      end
      return out
    end
    out[#out + 1] =
      { text = W(e.what == "food" and "effect.everyday" or "effect.whenused", T.effect(e)), color = { 0.6, 1, 0.7 } }
    if e.what ~= "food" then out[#out + 1] = W("effect.success", e.weights[3], e.weights[4], e.values[4]) end
    if l.training then
      local t = App.content.farm.trainings[l.training]
      out[#out + 1] = { text = W("effect.training", t.name, T.effect(t.effect)), color = { 0.6, 1, 0.7 } }
    end
    if e.max and e.max > 0 then out[#out + 1] = W("effect.limit", e.max) end -- "Max points" in the original
    return out
  end
  out[1] = T.flow(l.text or g.text or "")
  out[2] = { text = W("effect.everyday", T.effect(l.effect)), color = { 0.6, 1, 0.7 } }
  if l.training then
    local t = App.content.farm.trainings[l.training]
    out[#out + 1] = { text = W("effect.training", t.name, T.effect(t.effect)), color = { 0.6, 1, 0.7 } }
  end
  local days = left or l.days
  if level < 3 and days then out[#out + 1] = W("effect.days", level + 1, days, T.effect(g.levels[level + 1].effect)) end
  return out
end

-- A number for each race
function T.rates(rates, form)
  local out = {}
  for r = 0, #App.content.game.races do
    if (rates[r] or 0) ~= 0 then out[#out + 1] = ("%s " .. form):format(T.race(r), rates[r]) end
  end
  return #out > 0 and table.concat(out, ", ") or W("effect.same")
end

-- What there is to eat, for a line at the top
function T.food(st, content)
  if content.farm.foodless then return nil end
  local eat, yield = Farm.food(st, content)
  if content.farm.music then return W("effect.islandfood", yield, eat), yield < eat end
  return W("effect.farmfood", st.food or 0, yield - eat), eat > yield + (st.food or 0)
end

-- A type of farm, with the levels of f (a farm of the player) or as new
function T.farm(t, f)
  local board = App.content.farm.types[t]
  if board.board then -- one with levels
    return {
      W("lv", board.level),
      W("effect.room", board.digimon[1], board.goods[1]),
      W("effect.expday", T.rates(board.exp, "%d")),
    }
  end
  if not board.food then -- a farm island
    return {
      W(
        "effect.room",
        math.min(f and f.digimon or App.content.game.farm.start.digimon, board.digimon[1]),
        board.goods[1]
      ),
      W("effect.upto", board.digimon[1], f and f.memory or App.content.game.farm.start.memory),
      W("effect.expday", T.rates(board.exp, "%d")),
    }
  end
  f = f or { digimon = 1, goods = 1, exp = 1, food = 1 }
  local type_, out, rates = App.content.farm.types[t], {}, {}
  out[1] = W("effect.room", type_.digimon[f.digimon], type_.goods[f.goods])
  out[2] = W("effect.farmday", type_.exp[f.exp], T.race(type_.race), type_.food[f.food])
  for r = 0, #App.content.game.races do
    rates[#rates + 1] = ("%s %d%%"):format(T.race(r), type_.rate[r])
  end
  out[3] = W("effect.growth", table.concat(rates, ", "))
  return out
end

return T
