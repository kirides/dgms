-- The end of a won battle on the modern screen: the battle fades away except for its background, and everyone of the
-- team and the reserve gets a row with an EXP bar, its level large behind it. What was won stands at the right, on
-- narrow views below. The count is in src/ui/battle/tally.lua; sizes and times are `summary` in data/ui/battle.lua,
-- colours there (`look`, after the page RESULT of the originals) and `summary` in the file of a theme.
local Lang = require("src.lang")
local T = Lang.text
local View = require("src.core.view")
local Input = require("src.core.input")
local Stills = require("src.core.stills")
local App = require("src.app")
local G = require("src.gfx")
local Num = require("src.num")
local Paint = require("src.ui.paint")
local Layout = require("src.ui.layout")
local Icons = require("src.ui.icons")
local Theme = require("src.ui.theme")
local Portrait = require("src.ui.battle.portrait")
local Tally = require("src.ui.battle.tally")
local L = require("data.ui.battle").summary
local lg = love.graphics
local M = {}
local MOST = 6 -- rows: three who fight and three who wait
local WHITE = { 1, 1, 1 }

function M.new(gain) return Tally.new(gain, L) end

local function look()
  local theme = Theme.get()
  return theme and theme.summary or L.look
end

local function ease(k)
  k = 1 - Num.clamp(k, 0, 1)
  return 1 - k * k * k
end

-- Letters ---------------------------------------------------------------------
-- The sizes to try for letters that are `size` high at most
local tried = {}
local function sizes(size)
  if not tried[size] then
    local small = size < 12
    tried[size] = {
      size,
      size * 0.9,
      size * 0.8,
      size * 0.7,
      classic = small and { "tiny" } or size < 20 and { "small", "tiny" } or { "big", "small" },
    }
  end
  return tried[size]
end

-- A line of text, its middle at the height y, not wider than `most`; answers its width
local function line(C, text, x, y, align, size, c, a, most)
  text = tostring(text)
  local f = Paint.fitting(text, most or 1e4, Paint.TECH, sizes(size))
  if most then text = Layout.fit(text, most, f) end
  Paint.line(text, x, y, align, f, c, C.ink, a, math.max(0.8, size / 13))
  return f:getWidth(text)
end

-- Shapes ----------------------------------------------------------------------
local stripes, quad -- the fine lines of the originals' windows, two px apart
local function lined(x, y, w, h, a)
  if not stripes then
    local data = love.image.newImageData(2, 2)
    for i = 0, 1 do
      data:setPixel(i, 0, 1, 1, 1, 1)
      data:setPixel(i, 1, 1, 1, 1, 0)
    end
    stripes = lg.newImage(data)
    stripes:setFilter("nearest", "nearest")
    stripes:setWrap("repeat", "repeat")
    quad = lg.newQuad(0, 0, 2, 2, 2, 2)
  end
  quad:setViewport(0, 0, w, h, 2, 2)
  lg.setColor(1, 1, 1, a)
  lg.draw(stripes, quad, x, y)
end

local function plate(w, h, C)
  local shape = C.cut and Paint.cut(w, h, 6, 3) or C.rim and Paint.cut(w, h, 3, 3) or Paint.rect(w, h)
  if C.glow then Paint.halo(shape, 3, 2, C.glow, 0.08, 1) end
  Paint.shaded(shape, C.plate[1], C.plate[2])
  if C.rim then Paint.outline(shape, 3.4, C.rim) end
  Paint.outline(shape, 1.3, C.edge)
end

-- The ring around a portrait
local function ring(r, C, edge)
  if C.glow then
    for i = 3, 1, -1 do
      Paint.arc(r, 1.5 + i * 2, 0, 2 * math.pi, C.glow, 0.1)
    end
  end
  Paint.disc(r, C.plate[1], C.plate[2])
  if C.rim then Paint.arc(r, 3.2, 0, 2 * math.pi, C.rim) end
  Paint.arc(r, 1.5, 0, 2 * math.pi, edge)
end

-- A part of the bar from x to x + w; its upper edge leans to the right by `lean`
local function piece(x, y, w, h, lean, c, a)
  if w <= 0 then return end
  Paint.set(c, a)
  if lean == 0 then
    lg.rectangle("fill", x, y, w, h)
  else
    lg.polygon("fill", x + lean, y, x + w + lean, y, x + w, y + h, x, y + h)
  end
end

-- r: a row of the tally; what it had is drawn in another colour than what the battle brought
local function bar(C, r, x, y, w, t, a)
  local h = L.bar
  local lean = C.lean and h * 0.6 or 0
  w = w - lean
  piece(x - 1, y - 1, w + 2, h + 2, lean, C.edge, 0.55 * a)
  piece(x - 0.4, y - 0.4, w + 0.8, h + 0.8, lean, C.trough, a)
  if r.idle ~= "down" then
    local full = w * Tally.part(r)
    local had = r.idle and full or r.level == r.from and math.min(full, w * r.had) or 0
    piece(x, y, had, h, lean, r.idle and C.top or C.had, a)
    piece(x + had, y, full - had, h, lean, C.hot, a)
    piece(x + lean * 0.6, y, full, h * 0.4, lean * 0.4, WHITE, 0.35 * a)
  end
  local since = r.since and t - r.since
  if since and since < L.flash then piece(x, y, w, h, lean, WHITE, (1 - since / L.flash) * a) end
end

local function arrow(x, y, s, c, ink, a)
  for i = 1, 2 do
    local o = i == 1 and s * 0.06 + 0.6 or 0
    Paint.set(i == 1 and ink or c, a)
    lg.rectangle("fill", x - o, y - s * 0.12 - o, s * 0.55 + 2 * o, s * 0.24 + 2 * o)
    lg.polygon("fill", x + s * 0.48 - o, y - s * 0.4 - 2 * o, x + s + 2 * o, y, x + s * 0.48 - o, y + s * 0.4 + 2 * o)
  end
end

-- "Lv 23" while it counts, "22 -> 24" at the end; x: its right edge
local function level(C, r, x, y, over, t, a)
  local size, most = L.level, L.levelWidth
  local rose = r.level > r.from
  if over and rose then
    local w = line(C, r.level, x, y, "right", size, C.hot, a)
    local s = size * 0.95
    arrow(x - w - s - 5, y, s, C.hot, C.ink, a)
    line(C, r.from, x - w - s - 10, y, "right", size, C.hint, a)
    return
  end
  local since = r.since and t - r.since
  local k = since and since < L.pop and 1 + 0.3 * (1 - since / L.pop) or 1
  lg.push()
  lg.translate(x, y)
  lg.scale(k)
  line(C, T("lv", r.level), 0, 0, "right", size, rose and C.hot or r.idle == "down" and C.dim or WHITE, a, most)
  lg.pop()
end

-- "LEVEL UP!" as the originals have it: it rises and goes
local function shout(C, r, x, y, t, a)
  local since = C.shout and r.since and t - r.since
  if not since or since >= L.shout then return end
  a = a * math.min(1, (L.shout - since) / 0.2)
  lg.push()
  lg.translate(x, y - 7 * ease(since / 0.25))
  lg.shear(-0.25, 0)
  line(C, Paint.upper(T("battle.levelup")), 0, 0, "right", 13, C.shout, a, 110)
  lg.pop()
end

-- Rows ------------------------------------------------------------------------
-- What stands over the bar at the right
local function note(r, over)
  if r.idle == "down" then return T("battle.noexp") end
  if r.idle == "top" then return T("battle.toplevel") end
  if over and r.one.skills then return T("battle.newskill", table.concat(r.one.skills, ", ")), true end
  if r.need <= 0 then return T("battle.toplevel") end
  return T("battle.tonext", math.ceil(r.need))
end

local function row(C, r, at, y, over, t, a)
  local m, x, h = r.one.m, at.x, at.row
  local rose = over and r.level > r.from
  local radius = math.min(18, h / 2 - 3)
  Paint.put(
    Paint.picture("summary.ring" .. (rose and ".on" or "") .. radius, 60, 60, ring, radius, C, rose and C.hot or C.edge),
    x + 18,
    y + h * 0.42,
    nil,
    a
  )
  Portrait.draw(m, x + 18, y + h * 0.42, a)
  local text, new = note(r, over)
  local left = x + 46
  local w = line(C, m.name, left, y + h * 0.2, "left", 15, r.idle == "down" and C.dim or WHITE, a, at.bar * 0.55)
  line(C, text, left + at.bar, y + h * 0.22, "right", 10, new and C.hot or C.hint, a, at.bar - w - 8)
  bar(C, r, left, y + h * 0.54, at.bar, t, a)
  level(C, r, at.right, y + h * 0.42, over, t, a)
  shout(C, r, at.right, y + h * 0.02, t, a)
end

-- All that a row at rest depends on; nil while it moves
local function rowKey(C, r, at, _, over, t, a)
  if not over or a < 1 or G.waits(App.content, r.one.m.id) then return nil end
  if r.since and t - r.since < math.max(L.flash, L.pop, L.shout) then return nil end
  return ("%s %s %s %s %s %s %s %s"):format(
    tostring(C),
    r.one.m.name,
    r.one.m.id,
    r.level,
    r.need,
    at.row,
    at.bar,
    Lang.code
  )
end
local SLOTS = {}
for i = 1, MOST do
  SLOTS[i] = "summary" .. i
end

-- What was won ----------------------------------------------------------------
-- The things, each once with how many of it there are: { { id, n }, ... }
local function things(gain)
  if gain.things then return gain.things end
  local out, at = {}, {}
  for _, id in ipairs(gain.items) do
    if not at[id] then
      at[id] = { id, 0 }
      out[#out + 1] = at[id]
    end
    at[id][2] = at[id][2] + 1
  end
  gain.things = out
  return out
end

local function thing(C, one, x, y, size, most, a)
  local icon = Icons.item(one[1])
  if icon then Icons.draw(icon, x, y - 8, 16, a) end
  local name = App.content.itemName(one[1])
  line(C, one[2] > 1 and name .. " x" .. one[2] or name, x + (icon and 21 or 0), y, "left", size, WHITE, a, most - 21)
end

-- They come one after the other while the bars run
local function comes(tally, i) return ease((tally.t - L.fill - 0.25 - 0.2 * (i - 1)) / 0.2) end

local function counted(tally, n) return "+" .. math.floor(n * tally.share + 0.5) end

-- At the right, x: its right edge
local function column(C, tally, x, y, a)
  local gain, w = tally.gain, L.won
  local wide = math.max(line(C, T("stat.exp"), x, y + 4, "right", 14, C.hint, a), 28) + 7
  line(C, counted(tally, gain.total), x - wide, y, "right", 30, WHITE, a, w - wide)
  local function sum(word, n)
    y = y + 22
    line(C, word, x, y + 1, "right", 11, C.hint, a, wide - 4)
    line(C, n, x - wide, y, "right", 17, WHITE, a, w - wide)
  end
  y = y + 10
  sum(T("battle.bits"), counted(tally, gain.money))
  if gain.food > 0 then sum(T("battle.food"), T("battle.kg", counted(tally, gain.food))) end
  y = y + 18
  Paint.fill(x - w, y, w, 0.8, C.edge, 0.9 * a)
  y = y + 18
  for i, one in ipairs(things(gain)) do
    thing(C, one, x - w, y, 13, w, a * comes(tally, i))
    y = y + 22
  end
  if #gain.items == 0 then line(C, T("battle.nodrops"), x, y, "right", 12, C.hint, a) end
end

-- Below the rows, in the box x, y, w
local function strip(C, tally, x, y, w, a)
  local gain = tally.gain
  Paint.fill(x, y, w, 0.8, C.edge, 0.9 * a)
  y = y + 15
  local at = x
  local function sum(word, n)
    at = at + line(C, word, at, y + 1, "left", 11, C.hint, a) + 5
    at = at + line(C, n, at, y, "left", 16, WHITE, a) + 18
  end
  sum(T("stat.exp"), counted(tally, gain.total))
  sum(T("battle.bits"), counted(tally, gain.money))
  if gain.food > 0 then sum(T("battle.food"), T("battle.kg", counted(tally, gain.food))) end
  y = y + 22
  local all = things(gain)
  local each = (w - 100) / math.max(2, math.min(3, #all))
  for i, one in ipairs(all) do
    local n = i - 1
    thing(C, one, x + (n % 3) * each, y + math.floor(n / 3) * 18, 12, each - 6, a * comes(tally, i))
  end
  if #gain.items == 0 then line(C, T("battle.nodrops"), x, y, "left", 12, C.hint, a) end
end

-- The heading, the key and all together ---------------------------------------
local function heading(C, x, y, a)
  if not C.shout then return line(C, T("battle.won"), x, y, "left", 24, C.hot, a, 260) end
  local word = Paint.upper(T("battle.result"))
  local f = Paint.fitting(word, 200, Paint.TECH, sizes(22))
  local w = f:getWidth(word) + 34
  Paint.box("summary.title", x, y - 14, w, 28, 10, a, plate, C)
  lg.push()
  lg.translate(x + w / 2, y)
  lg.shear(-0.25, 0)
  Paint.line(word, 0, 0, "center", f, C.hot, C.rim, a, 1.6)
  lg.pop()
end

-- What a key does now; x, y: the lower right corner
local function prompt(C, tally, x, y, a)
  local over = tally:over()
  local word = T(over and "battle.goon" or "battle.skip")
  local key = Input.device ~= "touch" and Input.hint("primary") or nil
  local f = Paint.fitting(word, 100, Paint.TECH, sizes(11))
  local g = Paint.font(Paint.TECH, 11, "small")
  local kw = key and g:getWidth(key) + 5 or 0
  local w = math.floor(f:getWidth(word) + kw + 16.5)
  Paint.box("summary.key", x - w, y - 18, w, 18, 10, a, plate, C)
  if key then Paint.line(key, x - w + 8, y - 9, "left", g, C.hot, C.ink, a, 0.9) end
  local pulse = over and 0.92 + 0.08 * math.sin(tally.t * 5) or 1
  Paint.line(word, x - 8, y - 9, "right", f, WHITE, C.ink, a * pulse, 0.9)
end

-- Where everything stands in the view, for n rows
local function places(n)
  local W, H = View.w, View.h
  local at = { x = math.max(12, math.min(26, W * 0.04)), wide = W >= L.wide }
  at.top = H < 340 and 38 or 48
  local low = at.wide and 8 or 72
  at.row = math.min(L.row, (H - at.top - low) / math.max(n, 5))
  local room = W - 2 * at.x - (at.wide and L.won + 24 or 0)
  at.bar = math.floor(math.min(L.barWidth, room - 46 - L.levelWidth - 10))
  at.right = at.x + 46 + at.bar + 10 + L.levelWidth
  return at
end

-- backdrop(alpha) draws the background of the battle over all that is there
function M.draw(tally, backdrop)
  local C, t, W, H = look(), tally.t, View.w, View.h
  local gone = ease(t / L.out)
  backdrop(gone)
  local wash = C.wash
  Paint.band(0, 0, W, H, { wash[1], wash[2], wash[3], 0.94 * gone }, { wash[1], wash[2], wash[3], C.far * gone }, true)
  if C.lines then lined(0, 0, W, H, C.lines * gone) end

  local n = math.min(MOST, #tally.rows)
  local at, over = places(n), tally:over()
  local function enters(i) return ease((t - L.rows - L.step * i) / L.slide) end
  local a = enters(0)
  if a > 0 then
    heading(C, at.x, at.top / 2, a)
    Paint.fill(0, at.top - 4, at.right * a, 1.4, C.hot, a)
  end
  for i = 1, n do
    a = enters(i - 1)
    if a > 0 then
      local y = at.top + (i - 1) * at.row + 3
      lg.push()
      lg.translate(-80 * (1 - a), 0)
      Stills.draw(
        SLOTS[i],
        rowKey,
        at.x - 6,
        y - 4,
        at.right - at.x + 12,
        at.row,
        row,
        C,
        tally.rows[i],
        at,
        y,
        over,
        t,
        a
      )
      lg.pop()
    end
  end
  a = enters(2)
  if a <= 0 then return end
  lg.push()
  lg.translate(60 * (1 - a), 0)
  if at.wide then
    column(C, tally, W - at.x, at.top + 22, a)
  else
    strip(C, tally, at.x, at.top + n * at.row + 6, W - 2 * at.x, a)
  end
  prompt(C, tally, W - at.x + 4, H - 10, a)
  lg.pop()
end

return M
