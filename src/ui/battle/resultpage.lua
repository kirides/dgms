-- The pages of src/ui/battle/results.lua, drawn with the parts of the original (Dawn 0x022444F4, 0x022465E8; World DS
-- has the same code): the team above, what was won below, then a page for each one that gained a level. D: the drawing
-- helpers of src/ui/battle/classic.lua.
local Lang = require("src.lang")
local W = Lang.text
local G = require("src.gfx")
local App = require("src.app")
local View = require("src.core.view")
local Icons = require("src.ui.icons")
local lg = love.graphics
local M = {}
local Frames = require("data.games.frames")
local Typed = require("src.typed")
local TITLES, CHEER, STAND = Frames.titles, Frames.walker.cheer, Frames.walker.stand
local UP = 30 -- ticks the words take to rise and they cheer
local STATS = { "atk", "def", "spirit", "spd" }

-- A panel, with n sixteenths of what is behind it added (upper screen 4, lower 2)
local function glass(D, name, n, x, y)
  lg.setBlendMode("alpha", "premultiplied")
  lg.setColor(1, 1, 1, 1 - n / 16)
  D.panel(name, 0, 0, 256, 192, x, y, true)
  lg.setBlendMode("alpha")
end

-- Digits 8 px apart, the last one ends at x
local function digits(D, n, x, y, ink)
  local s = tostring(n)
  for i = 1, #s do
    D.text(s:sub(i, i), x - 8 * (#s - i + 1), y, ink or D.C.results.ink)
  end
end

-- The animation of one that gained a level so many ticks ago, and how far that is
local function cheering(D, sp, r, since)
  local pace = D.C.results.pace
  local n = pace and pace.cheer or CHEER
  if not since or not pace and since >= UP or not (sp.anims and sp.anims[n]) then return end
  return n, pace and math.max(0, r.t - pace.after) or since
end

local function team(D, r, X, Y)
  local R = D.C.results
  glass(D, R.team, R.one and 0 or 4, X, Y)
  for i, k in ipairs(r.team) do
    local m, x, y = k.one.m, X + 8 + 80 * ((i - 1) % 3), Y + 72 + 64 * math.floor((i - 1) / 3)
    if i > 6 then break end
    D.part(R.next, x, y)
    local since = k.since and r.t - k.since
    local walker = i <= 3 and App.content.species[m.id].walker
    local sp = walker and App.content.fieldSprite and App.content.fieldSprite(walker)
    if sp then
      local cheer, cheers = cheering(D, sp, r, since)
      G.fieldSprite(sp, cheer or STAND, cheer and cheers or r.t, x + 40, y, k.one.down and 0.5 or 1, nil, true)
    end
    D.light(D.name, Typed.mon(App.content, m), x + 8, y, "left", 72)
    digits(D, k.level, x + 24, y + 16)
    if k.need > 0 then
      digits(D, k.need, x + 72, y + 24)
    else
      D.text("-----", x + 32, y + 24, D.C.results.ink, "right", 40)
    end
  end
  for i, k in ipairs(r.team) do -- over all of them: it is as wide as two
    local pace, since = R.pace, k.since and r.t - k.since
    if since and i <= 6 and not (pace and since >= pace.words) then
      local up = pace and math.floor(since / pace.rise) or math.floor(8 * math.min(UP, since) / UP)
      local x, y = X + 8 + 80 * ((i - 1) % 3), Y + 72 + 64 * math.floor((i - 1) / 3)
      D.part(D.C.levelUp, x + 8, y - (i <= 3 and 48 or 16) - up)
    end
  end
end

-- Lost Evolution: EXP in one sum, money, things
local function wonAll(D, r, X, Y)
  local R, g = D.C.results, r.gain
  glass(D, R.won, 0, X, Y)
  D.part(R.titles, X + 64, Y + 16, 0)
  D.part(R.titles, X + 64, Y + 49, 1)
  D.part(R.titles, X + 64, Y + 80, 2)
  digits(D, "+" .. g.total, X + 170, Y + 28)
  digits(D, "+" .. g.money, X + 170, Y + 60)
  for i, id in ipairs(g.items) do
    if i > 4 then break end
    local icon, y = Icons.item(id), Y + 80 + 18 * i
    if icon then Icons.draw(icon, X + 66, y, 16, 1) end
    D.text(App.content.itemName(id), X + 84, y, R.ink)
  end
end

local function won(D, r, X, Y)
  local R, g = D.C.results, r.gain
  if R.one then return wonAll(D, r, X, Y) end
  glass(D, R.won, 2, X, Y)
  D.part(R.titles, X + 16, Y + 16, TITLES.exp)
  D.part(R.titles, X + 160, Y + 16, TITLES.money)
  local n = 0
  for race = 0, 7 do
    local e = g.exp[race]
    if e and e > 0 and n < R.rows then
      D.part(R.races[race + 1], X + 16, Y + 32 + 16 * n)
      digits(D, "+" .. e, X + 128, Y + 32 + 16 * n)
      n = n + 1
    end
  end
  digits(D, "+" .. g.total, X + 128, Y + R.total)
  digits(D, "+" .. g.money, X + 224, Y + 32)
  if R.food then
    D.part(R.titles, X + 160, Y + 48, TITLES.food)
    digits(D, "+" .. g.food, X + 224, Y + R.food)
  end
  local d = R.drops
  D.part(R.titles, X + d[1], Y + d[2], TITLES.drops)
  for i, id in ipairs(g.items) do
    if i > 3 then break end
    local icon = Icons.item(id)
    if icon then Icons.draw(icon, X + d[1], Y + d[2] + 16 * i, 16, 1) end
    D.text(App.content.itemName(id), X + d[1] + 16, Y + d[2] + 16 * i, D.C.results.ink)
  end
end

local function values(D, m, was, x, y, t)
  D.plate(setmetatable(was, { __index = m }), x - 16, y - 16, t, true)
  local R = D.C.results
  local own = Lang.code == "en" and R.labels -- World DS has the words as a picture; other languages write theirs
  if own then D.part(own[1], x + own[2], y + own[3], 0) end
  for i, k in ipairs(STATS) do
    if not own then D.text(W("digimon." .. k), x, y + 16 + 16 * i, D.C.text.label) end
    D.text(was.stats[k], x + 40, y + 16 + 16 * i, nil, "right", 32)
  end
  if was.aptitude then
    if not own then D.text(W("digimon.aptitude"), x, y + 96, D.C.text.label) end
    D.text(was.aptitude, x + 40, y + 96, nil, "right", 32)
  end
end

-- Lost Evolution: one window with a line for each value
local LINES = {
  { "hp", "stat.hp" },
  { "sp", "stat.sp" },
  { "atk", "digimon.atk" },
  { "def", "digimon.def" },
  { "spd", "digimon.spd" },
  { "friendship", "digimon.friendship" },
}
-- The window of the original: its panel is lower, so its middle is there more than once.
local TOP, MORE, MIDDLE = 32, 32, 80
local function window(D, name, X, Y)
  D.panel(name, 0, 0, 256, MIDDLE + MORE, X, Y + TOP)
  D.panel(name, 0, MIDDLE, 256, 48, X, Y + TOP + MIDDLE + MORE)
end

local function grownLines(D, r, one, X, Y)
  local R, a, b, m = D.C.results, one.before, one.after, one.m
  local kind = App.content.species[m.id]
  window(D, R.window, X, Y)
  D.name(Typed.mon(App.content, m), X + 16, Y + 40, "left", 92)
  D.part(R.badges, X + 112, Y + 41, R.stages + (kind.base and kind.base.stage or 0))
  D.part(R.badges, X + 128, Y + 41, D.C.raceSigns[kind.race])
  D.part(R.levelSign, X + 126, Y + 36)
  D.number(b.level, X + 147, Y + 45, "right", 16)
  local tick = math.floor(r.t / 8) % 3
  D.part(R.more, X + 168, Y + 30, tick)
  local sp = kind.walker and App.content.fieldSprite and App.content.fieldSprite(kind.walker)
  if sp then
    local cheer, ticks = cheering(D, sp, r, 0)
    G.fieldSprite(sp, cheer or STAND, ticks or r.t, X + 225, Y + 45, 1, nil, true)
  end
  local function value(s, key)
    if key == "friendship" then return s.loyalty and s.loyalty .. "%" end
    return s.stats[key]
  end
  for i, l in ipairs(LINES) do
    local y, old, new = Y + 50 + 16 * i, value(a, l[1]), value(b, l[1])
    if old and new then
      local other = new ~= old
      D.text(W(l[2]), X + 20, y)
      digits(D, old, X + 128, y)
      D.part(R.arrow, X + 135, y - 1, tick)
      digits(D, new, X + 208, y, other and D.C.text.better)
      if other then D.part(R.more, X + 212, y - 10, tick + (tonumber(new) and new < old and 3 or 0)) end
    end
  end
  if one.learned then D.text(one.learned, X + 20, Y + 162, nil, "right", 188) end
end

local function grown(D, r, one, X, Y)
  local R = D.C.results
  if R.one then
    glass(D, R.won, 0, X, Y)
    return grownLines(D, r, one, X, Y)
  end
  glass(D, R.level, 2, X, Y)
  values(D, one.m, one.before, X + 16, Y + 48, r.t / 60)
  values(D, one.m, one.after, X + 136, Y + 48, r.t / 60)
  D.part(R.arrow, X + 112, Y + 86, math.floor(r.t / 8) % 3)
  local a, b = one.before.stats, one.after.stats
  for _, at in ipairs({
    { "hp", 180, 56 },
    { "sp", 236, 56 },
    { "atk", 208, 72 },
    { "def", 208, 88 },
    { "spirit", 208, 104 },
    { "spd", 208, 120 },
  }) do
    if b[at[1]] > a[at[1]] then D.part(R.more, X + at[2], Y + at[3], 1 + math.floor(r.t / 8) % 2) end
  end
  if one.learned then D.text(one.learned, X + 16, Y + 168) end
end

-- at: the layout of the classic look; whole: the whole screen in one
function M.draw(D, r, at, wide)
  local one, s = r.pages[r.page], at.screen
  local X, Y, LX, LY = s.x, s.y, at.low.x, at.low.y
  local beside = wide and s.w >= 512 and s.h < 121 + 172 -- on a phone: the team and what was won side by side
  if beside then
    X = math.floor((s.w - 512) / 2)
    Y = math.floor((s.h - 192) / 2)
    LX, LY = one and math.floor((s.w - 256) / 2) or X + 256, Y
  elseif wide then -- one below the other, without the empty half of the upper one if there is no reserve
    local h = #r.team > 3 and 188 or 121
    X = math.floor((s.w - 256) / 2)
    LX = X
    Y = math.floor((s.h - h - (D.C.results.low or 172)) / 2)
    LY = one and math.floor((s.h - 200) / 2) or Y + h - 14
    View.scissor(s.x, Y, s.w, h)
  end
  if not (wide and one) then team(D, r, X, Y) end
  View.scissor()
  if one then
    grown(D, r, one, LX, LY)
  else
    won(D, r, LX, LY)
  end
  if r:runs() then
    local own = D.C.results.skipAt or { 184, 0 }
    local aside = wide and not beside and not D.C.results.one
    D.part(
      D.C.results.skip,
      LX + (aside and 264 or own[1]),
      LY + (aside and 16 or own[2]),
      math.floor(r.t / 16) % (D.C.results.one and 1 or 2)
    )
  end
end

return M
