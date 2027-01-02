-- Can the letters of the menus be read? Contrast as in WCAG, at least 4.5 to 1: luajit tests/test_contrast.lua
package.path = "./?.lua;" .. package.path
local C = require("data.ui.skin")
local function light(c)
  local out = 0
  for i, k in ipairs({ 0.2126, 0.7152, 0.0722 }) do
    local v = c[i]
    out = out + k * (v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4)
  end
  return out
end

local function contrast(a, b)
  local x, y = light(a), light(b)
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
end
local WHITE, PALE, GOOD, BAD = { 1, 1, 1 }, { 0.85, 0.92, 1 }, { 0.6, 1, 0.7 }, { 1, 0.7, 0.6 }
local where = ""
local function check(name, back, ...)
  for i, c in ipairs({ ... }) do
    local n = contrast(c, back)
    assert(n >= 4.5, ("%s%s, colour %d: %.1f to 1"):format(where, name, i, n))
  end
end
local Theme = require("src.ui.theme")
local themes, skins, balloons = {}, {}, { "data.ui.balloon", "data.ui.balloon_dawn" }
for _, entry in ipairs(Theme.list) do
  if entry[1] ~= "classic" then
    themes[#themes + 1] = entry[1]
    skins[#skins + 1] = "data.themes." .. entry[1]
    balloons[#balloons + 1] = require(skins[#skins]).balloon
  end
end
for _, skin in ipairs({ "data.games.dawn.skin", "data.games.dusk.skin", "data.games.lostevo.skin", "classic" }) do
  table.insert(skins, 1, skin)
end
for _, skin in ipairs(skins) do
  where = skin .. ": "
  local own = skin ~= "classic" and require(skin) or nil
  Theme.apply(C, own and own.skin or own)
  for _, k in ipairs({ "green", "list", "blue" }) do
    local c = C.cards[k]
    check(k, c.fill, WHITE, PALE, GOOD, BAD, C.note, C.title, C.label[1], C.label[2])
    check(k .. " title", c.title, WHITE)
    if c.grid then check(k .. " grid", c.grid, WHITE, C.label[2], C.bonus) end
  end
  check("grid", C.cards.grid.fill, WHITE, C.note, { 0.85, 1, 0.92 })
  check("blue bonus", C.cards.blue.fill, C.bonus)
  check("list, not possible", C.cards.list.fill, C.dim)
  check("chosen row", C.chosen, WHITE, { 0.85, 0.96, 0.9 })
  check("marked", C.marked, WHITE, C.signGold[1], C.signGold[2])
  check("sign", C.sign, C.signGold[1], C.signGold[2], C.back[1], C.back[2])
  check("header and footer", C.plate, WHITE, C.note, C.back[1], C.back[2])
  check("background", C.ground, WHITE, PALE, C.label[1], C.note, GOOD, BAD)
  check("hint", C.hint, WHITE, C.note)
  check("bright line", C.bright, WHITE, PALE, C.note)
  check("pale line", C.pale, WHITE, PALE, C.note)
  for i, c in ipairs(C.pages) do
    check("bubble " .. i, c, C.bubble[1])
  end
end

-- Calumon's report on the dark cards of a theme
for _, id in ipairs(themes) do
  local theme = require("data.themes." .. id)
  local r = theme.report
  where = id .. ": "
  check("report", theme.skin.cards.list.fill, r.ink, r.name, r.good, r.bad, r.days, r.next[1], r.back[1], r.today[1])
  check("keys", theme.skin.key, WHITE)
  check("chosen key", theme.skin.keyOn, WHITE)
  check("cross", theme.skin.cross, WHITE)
end

-- Balloons: the letters on every layer they may stand on
for _, look in ipairs(balloons) do
  where = look .. ": "
  local U = require(look)
  local body = U.body.layers[#U.body.layers].colour
  check("balloon", body, U.ink)
  if look:match("themes") then
    for _, l in ipairs(U.body.layers) do
      if l.inset >= 1.4 then
        check("balloon", l.colour, U.ink, U.letters[1], U.marks[1].sharp, U.marks[2].sharp, U.marks[3].sharp)
      end
    end
    check("name", U.plate.layers[#U.plate.layers].colour, U.name)
  end
end
local U = require("data.themes.cyber") -- the travel gate of Cyber Sleuth is light
for _, back in ipairs({ U.area.sky[1], U.area.sky[2], U.area.dot, U.area.on }) do
  check("area", back, U.area.ink)
end
check("new area", { 0.72, 0.08, 0.36 }, WHITE)
check("run", U.colours.black[1], U.colours.green)
for _, c in ipairs({ U.colours.plate, U.colours.hot }) do
  check("command", c[1], WHITE)
  check("command", c[2], WHITE)
end
for _, c in ipairs(U.sky) do
  check("page", c, WHITE, C.note, U.skin.note, U.skin.label[1], U.skin.title)
end
print("contrast tests passed")
