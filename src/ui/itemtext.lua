-- What an item does, in words, from its record (content.items, see src/rom/items.lua).
local W = require("src.lang").text
local App = require("src.app")
local Rules = require("data.rules")
local Icons = require("src.ui.icons")
local T = {}

T.categories = {
  { "use", "items.use" },
  { "weapon", "items.weapon" },
  { "armor", "items.armor" },
  { "ring", "items.ring" },
  { "goods", "items.goods" },
  { "score", "items.score" },
  { "plate", "items.plate" },
  { "bug", "items.bug" },
  { "key", "items.key" },
}

local EFFECT = {
  hp = "item.hp",
  sp = "item.sp",
  revive = "item.revive",
  full = "item.full",
  cure = "item.cure",
  poison = "item.poison",
  paralysis = "item.paralysis",
  confusion = "item.confusion",
  digivolve = "item.digivolve",
  sleep = "item.sleep",
  gate = "item.gate",
}
local STATS = {
  { "atk", "stat.atk" },
  { "def", "stat.def" },
  { "spirit", "stat.spirit" },
  { "spd", "stat.spd" },
  { "hit", "item.hit" },
  { "eva", "item.eva" },
  { "crit", "item.crit" },
  { "run", "item.run" },
  { "damage", "item.damage" },
  { "money", "item.money", "%" },
  { "exp", "stat.exp", "%" },
}
T.STATS = STATS

local function signed(n) return (n > 0 and "+" or "") .. n end

local function stats(t)
  local out = {}
  for _, s in ipairs(STATS) do
    if t[s[1]] then out[#out + 1] = W(s[2]) .. " " .. signed(t[s[1]]) .. (s[3] or "") end
  end
  return table.concat(out, "   ")
end

-- A list of lines.
function T.lines(it)
  local game, out = App.content.game, {}
  if it.text and it.text ~= "" then -- the game has a text for each
    for l in it.text:gmatch("[^\n]+") do
      out[#out + 1] = l
    end
    local who = {}
    for r = 0, it.races and #game.races or -1 do
      if math.floor(it.races / 2 ^ r) % 2 == 1 then who[#who + 1] = game.races[r] end
    end
    if #who > 0 then out[#out + 1] = W("item.only", table.concat(who, ", ")) end
    return out
  end
  if it.category == "use" then
    local text = (it.effect ~= "digivolve" or game.disk) and (it.effect ~= "gate" or game.gate) and EFFECT[it.effect]
    out[1] = text and W(text, it.percent and it.value .. "%" or it.value or "") or W("item.none")
    local n, mask = 0, it.targets or 4
    while mask > 0 do
      n, mask = n + mask % 2, math.floor(mask / 2)
    end
    if text and n > 1 then out[2] = W("item.reach", n) end
  elseif it.category == "key" then
    out[1] = W("item.story")
  else
    out[1] = it.race and W("item.levelrace", it.level, game.races and game.races[it.race] or it.race)
      or W("item.level", it.level)
    local s = stats(it.bonus)
    if s ~= "" then out[#out + 1] = s end
    local r, resist = {}, require("src.items").resist(App.content, it)
    for e = 1, game.elements and #game.elements or 7 do
      if resist[e] then
        r[#r + 1] = (game.elements and game.elements[e] or W("item.element", e)) .. " " .. signed(resist[e])
      end
    end
    if #r > 0 then out[#out + 1] = W("item.resistance", table.concat(r, ", ")) end
    r = {}
    for _, id in ipairs({ 0, 1, 3, 4, "ko" }) do
      if it.statusResist[id] then
        r[#r + 1] = W(Rules.statusNames[id] or "item.ko") .. " " .. signed(it.statusResist[id] / 10) .. "%"
      end
    end
    if #r > 0 then out[#out + 1] = W("item.protects", table.concat(r, ", ")) end
    local k = it.skill and App.content.skills and App.content.skills[it.skill]
    if k then out[#out + 1] = W("item.skill", k.name) end
    s = stats(it.set)
    if s ~= "" then out[#out + 1] = W("item.set", s) end
  end
  return out
end

-- Draws picture, name and lines, wrapped to w; returns the y below.
function T.draw(it, x, y, w)
  local G, small, top = require("src.gfx"), App.fonts.small, y
  local room = Icons.framed(Icons.itemPicture(it.id), x, y)
  x, w = x + room, w - room
  G.text(it.name, x, y, nil, App.fonts.big)
  y = y + 28
  for _, l in ipairs(T.lines(it)) do
    local _, lines = small:getWrap(l, w)
    for _, line in ipairs(lines) do
      G.text(line, x, y, { 0.85, 0.92, 1 }, small)
      y = y + 14
    end
  end
  return room > 0 and math.max(y, top + Icons.FRAME + 2) or y
end

-- The same on a green card of h px, as in the menus of the original, with the places it reaches.
function T.card(it, x, y, w, h)
  local G, Skin, small = require("src.gfx"), require("src.ui.skin"), App.fonts.small
  local yy = Skin.card("green", x, y, w, h, it.name, Icons.item(it.id))
  local p = Icons.itemPicture(it.id)
  if p and w > 200 then
    Icons.draw(p, x + w - 46, yy + 2, 36)
    w = w - 46
  end
  if it.category == "use" and (it.targets or 0) > 0 then
    G.text(W("item.range"), x + 7, yy, Skin.colours.note, small)
    Skin.range(it, x + 15 + small:getWidth(W("item.range")), yy + 2)
    yy = yy + 17
  end
  for _, l in ipairs(T.lines(it)) do
    for _, line in ipairs(select(2, small:getWrap(l, w - 14))) do
      if yy + 12 > y + h then return end
      G.text(line, x + 7, yy, nil, small)
      yy = yy + 13
    end
  end
end

-- Rows for a list: everything in the bag, by category. only: a set of categories; right(id, item) -> text at the end of
-- the row
function T.bag(state, content, only, right, dim)
  local rows = {}
  for _, c in ipairs(T.categories) do
    if not only or only[c[1]] then
      local ids = {}
      for id, n in pairs(state.items) do
        local it = content.items and content.items[id]
        if n > 0 and it and it.category == c[1] then ids[#ids + 1] = id end
      end
      table.sort(ids)
      if #ids > 0 then rows[#rows + 1] = { title = W(c[2]) } end
      for _, id in ipairs(ids) do
        local it = content.items[id]
        rows[#rows + 1] = {
          label = it.name,
          right = right and right(id, it) or "x" .. state.items[id],
          id = id,
          dim = dim and dim(id, it),
          icon = Icons.item(id),
        }
      end
    end
  end
  return rows
end

return T
