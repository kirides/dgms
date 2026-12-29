-- What the menus look like: background, header, footer, cards and letters in the style of the original. Everything is
-- drawn here, in px of the view, so it takes any size; colours come from data/ui/skin.lua.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local App = require("src.app")
local Batch = require("src.core.batch")
local G = require("src.gfx")
local C = require("data.ui.skin")
local Parts = require("src.ui.parts")
local Layout = require("src.ui.layout")
local S = { colours = C }
local lg = love and love.graphics

-- The colours of the theme, in "classic" those of the game that runs; every page and card asks, since both can change.
-- Returns the look of the theme (src/ui/look/), which draws the pieces its own way, nil in "classic".
local Battle, Paint = require("data.ui.battle"), require("src.ui.paint")
local Theme, dressed = require("src.ui.theme"), nil
local function dress()
  local theme = Theme.get()
  local changes = theme and theme.skin
    or not theme and App.content and App.content.game and App.content.game.skin
    or false
  if changes ~= dressed then
    dressed = changes
    Theme.apply(C, changes or nil)
    local battle = not theme and App.content and App.content.game and App.content.game.battle or {}
    Theme.apply(Battle.wheel.colours, battle.wheel)
    Theme.apply(Battle.pieces, battle.pieces)
    Paint.forget()
  end
  return Theme.look()
end
S.dress = dress -- for screens that draw with the colours alone

local AROUND = { -1, -1, -1, 0, -1, 1, 0, -1, 0, 1, 1, -1, 1, 0, 1, 1 }
-- Letters of two colours with an outline. style: { upper half, lower half, outline }
function S.fancy(text, x, y, style, font, align, w)
  font = font or App.fonts.small
  local wide = font:getWidth(text)
  if align == "center" then
    x = x + math.floor((w - wide) / 2)
  elseif align == "right" then
    x = x + w - wide
  end
  local h = font:getHeight()
  if Batch.label(text, x, y, font, style[1], style[2], style[3], y + math.floor(h * 0.56)) then return wide end
  Batch.outlined(text, x, y, AROUND, 1, style[3], 1, font, style[2])
  View.scissor(x - 2, y - 2, wide + 4, math.floor(h * 0.56) + 2)
  lg.setColor(style[1])
  lg.print(text, x, y)
  View.scissor()
  return wide
end

function S.label(text, x, y, font, align, w) return S.fancy(text, x, y, C.label, font, align, w) end

function S.background(t)
  local look = dress()
  if look then return look.background(t or 0) end
  local W, H = View.w, View.h
  local own = Parts.get("ground")
  if own then return Parts.draw("ground", 0, (t or 0) * C.drift % own.h - own.h, W, H + own.h) end
  lg.setColor(C.ground)
  lg.rectangle("fill", 0, 0, W, H)
  lg.setColor(C.line)
  for y = 0, H - 1, C.lineEvery do
    lg.rectangle("fill", 0, y, W, 1)
  end
  for i, y in ipairs(C.lights) do
    lg.setColor(C.light[1], C.light[2], C.light[3], 0.35 + 0.35 * math.abs(math.sin((t or 0) * 0.7 + i)))
    lg.rectangle("fill", 0, math.floor((y + (i % 2 == 0 and 1 or -1) * (t or 0) * C.drift) % H), W, 1)
  end
end

-- Small text of up to two lines, in the middle of the height of a box
function S.twoLines(text, x, y, w, h, c)
  local f = App.fonts.small
  local _, lines = f:getWrap(text, w)
  for i = 1, math.min(2, #lines) do
    G.text(lines[i], x, Layout.middle(y, h, f) + (#lines > 1 and i * 13 - 19.5 or 0), c or nil, f)
  end
end

-- The bar at the top: a red orb, the golden title and a hint of one or two lines.
function S.header(title, hint, note)
  local look = dress()
  if look then return look.header(title, hint, note) end
  local W, h = View.w, C.header
  local tw = App.fonts.big:getWidth(title)
  local px = math.max(100, tw + 24)
  if Parts.get("title") then px = tw + 76 end -- with the picture at its end
  local own = Parts.draw("header", 0, 0, W, C.headerTall)
  if not own then
    lg.setColor(C.bar)
    lg.polygon("fill", 0, 0, W, 0, W, 9, W * 0.42, 9, W * 0.38, 5, 0, 5)
    lg.setColor(1, 1, 1, 0.45)
    lg.rectangle("fill", 0, 1, W * 0.4, 1)
    lg.setColor(C.rim)
    lg.polygon("fill", 40, 9, W - 6, 9, W, 15, W, h - 10, W - 10, h, 40, h)
    lg.setColor(C.plate)
    lg.polygon("fill", 40, 11, W - 8, 11, W - 3, 16, W - 3, h - 12, W - 12, h - 3, 40, h - 3)
    lg.setColor(C.bar)
    lg.circle("fill", 40, 26, 24)
    lg.setColor(C.plate)
    lg.circle("fill", 40, 26, 21)
    for i, r in ipairs({ 18, 14, 5 }) do
      lg.setColor(C.orb[i])
      lg.circle("fill", i == 3 and 33 or 40, i == 3 and 19 or 27 - i, r)
    end
  end
  Parts.draw("title", 0, 8, px - 8)
  S.fancy(title, 8, own and Layout.middle(9, 11, App.fonts.big) or 6, C.gold, App.fonts.big)
  S.twoLines(note or hint or "", px, 11, W - px - (Input.device == "touch" and 74 or 20), h - 14, note and C.note)
end

-- How a page says that one can go back: "< Back", with a controller its button before the word. Returns both together,
-- the button or nil, and the word alone.
function S.back()
  local text, key = T("menu.back"), Input.device == "pad" and Input.hint("secondary") or nil
  local bare = (text:gsub("^[<%s]+", ""))
  return key and Input.named(key, bare) or text, key, bare
end

-- The name of a page that lies beside others, with the buttons of a controller that turn to them
function S.turns(name)
  local before, after = Input.hint("tab_prev"), Input.hint("tab_next")
  if Input.device ~= "pad" or not (before and after) then return name end
  return before .. (name == "" and "" or " " .. name) .. " " .. after
end

-- The bar at the bottom: how to go back, and where one is. Returns the place of "Back" as { x, y, w, h }.
function S.footer(name)
  local look = dress()
  if look then return look.footer(name) end
  local W, H, h = View.w, View.h, C.footer
  local y, nx = H - h, W - math.max(150, App.fonts.normal:getWidth(name) + 50)
  local normal = App.fonts.normal
  if Parts.get("back") and Parts.get("place") then
    nx = nx - 20 -- the plate begins with a slope
    Parts.draw("place", nx, y + C.placeDown, W - nx)
    Parts.draw("back", 0, y, C.backWide or nx)
    S.fancy((S.back()), 0, Layout.middle(y + C.backAt, 14, normal), C.back, normal, "center", 74)
    G.text(
      name,
      nx + 22 + (W - nx - 26 - normal:getWidth(name)) / 2,
      Layout.middle(y + C.placeAt, 14, normal),
      nil,
      normal
    )
    return { 0, y, 76, h }
  end
  lg.setColor(C.bar)
  lg.polygon("fill", 0, y + 3, 76, y + 3, 84, y + 11, nx - 14, y + 11, nx - 2, y + 2, W, y + 2, W, H, 0, H)
  lg.setColor(1, 1, 1, 0.45)
  lg.rectangle("fill", 84, y + 12, nx - 98, 1)
  lg.setColor(C.ground)
  lg.polygon("fill", 82, H, 88, y + 17, nx - 12, y + 17, nx - 4, H)
  lg.setColor(C.plate)
  lg.polygon("fill", 0, y + 6, 74, y + 6, 80, y + 12, 73, H, 0, H)
  lg.setColor(C.rim)
  lg.polygon("fill", nx + 4, y + 4, W, y + 4, W, H, nx - 2, H)
  lg.setColor(C.plate)
  lg.polygon("fill", nx + 7, y + 6, W, y + 6, W, H, nx + 1, H)
  local ty = Layout.middle(y + 6, h - 6, App.fonts.normal)
  S.fancy((S.back()), 12, ty, C.back, App.fonts.normal)
  G.text(name, nx + (W - nx - App.fonts.normal:getWidth(name)) / 2, ty, nil, App.fonts.normal)
  return { 0, y, 84, h }
end

-- While the player uses a finger every page also has a cross at its upper right to go back, away from the edges. It is the same as
-- "secondary". x: its middle, when something stands there already
function S.cross(at)
  if Input.device ~= "touch" then return end
  local x, y, r = at or View.w - 46, 25, 17
  S.close = { x, y, r + 8 }
  lg.setColor(C.cross)
  lg.circle("fill", x, y, r)
  lg.setLineWidth(2)
  lg.setColor(1, 1, 1)
  lg.circle("line", x, y, r)
  lg.setLineWidth(3)
  lg.line(x - 6, y - 6, x + 6, y + 6)
  lg.line(x - 6, y + 6, x + 6, y - 6)
  lg.setLineWidth(1)
end

-- The place of a button for a finger: a little larger than what is drawn
function S.reach(x, y, w, h)
  if not Input.touchMode then return { x, y, w, h } end
  return { x - 2, y - 6, w + 4, h + 12 }
end

function S.closes(x, y)
  local c = S.close
  return c ~= nil and (x - c[1]) ^ 2 + (y - c[2]) ^ 2 < c[3] ^ 2
end

-- Background, header and footer of a page. Returns where its content goes: x, y, w, h, and the place of "Back".
function S.page(title, hint, note, name, t)
  S.background(t)
  if title then
    S.header(title, hint, note)
    S.cross()
  end
  local back = S.footer(name or title)
  local top = title and C.header + 8 or 8
  return C.margin, top, View.w - 2 * C.margin, View.h - C.footer - top - 4, back
end

-- A card. kind: see data/ui/skin.lua. title: a darker strip of 18 px with this text, icon before it, rest px kept free
-- at its right end. Returns the y below the strip.
function S.card(kind, x, y, w, h, title, icon, rest)
  local look = dress()
  if look then return look.card(kind, x, y, w, h, title, icon, rest) end
  local c = C.cards[kind]
  local r = c.round or 0
  local own = "card." .. kind
  if title and Parts.get(own .. ".title") then own = own .. ".title" end
  own = Parts.draw(own, x, y, w, h) and own
  if not own then
    lg.setColor(c.dark)
    lg.rectangle("fill", x - 1, y - 1, w + 2, h + 2, r, r)
    lg.setColor(c.edge)
    lg.rectangle("fill", x, y, w, h, r, r)
    lg.setColor(c.fill)
    lg.rectangle("fill", x + 2, y + 2, w - 4, h - 4, r, r)
    if c.grid then
      lg.setColor(c.grid)
      for gx = x + 10, x + w - 4, 10 do
        lg.rectangle("fill", gx, y + 2, 1, h - 4)
      end
      for gy = y + 10, y + h - 4, 10 do
        lg.rectangle("fill", x + 2, gy, w - 4, 1)
      end
    end
    if r == 0 then -- notches in the sides, as if cut out by hand
      lg.setColor(c.dark)
      for i = 0, math.floor((h - 30) / 34) do
        local ny = y + 14 + i * 34
        lg.rectangle("fill", x - 1, ny, 2, 7)
        lg.rectangle("fill", x + w - 1, ny + 9, 2, 9)
      end
    end
  end
  if not title then return y + 5 end
  if own ~= "card." .. kind .. ".title" then
    lg.setColor(c.title)
    lg.rectangle("fill", x + 2, y + 2, w - 4, 17)
    lg.setColor(c.edge)
    lg.rectangle("fill", x + 2, y + 19, w - 4, 1)
  end
  if icon then require("src.ui.icons").draw(icon, x + 5, y + 2.5, 16) end
  local small, tx = App.fonts.small, icon and 25 or 7
  local f
  title, f = Layout.fit(title, w - tx - 6 - (rest or 0), small, App.fonts.tiny)
  G.text(title, x + tx, Layout.middle(y + 2, 17, f), nil, f)
  return y + 23
end

-- A small list that opens over a page: nothing of the page may be seen through it
function S.popup(x, y, w, h)
  local look = dress()
  if look then return look.popup(x, y, w, h) end
  return S.card("list", x, y, w, h)
end

-- One of the big signs of the main menu; id: which one ("items"), for its picture
function S.sign(text, x, y, w, h, on, t, id, icon)
  local look = dress()
  if look then return look.sign(text, x, y, w, h, on, t or 0) end
  local k = on and ".on" or ""
  if Parts.get("sign" .. k) then
    local p = Parts.get("sign" .. k)
    local top = y + h - p.h
    Parts.draw("sign" .. k, x, top, w)
    if not Parts.draw("sign." .. id .. k, x + w - 44, top) and icon then
      require("src.ui.icons").draw(icon, x + w - 36, top + 1, 16)
    end
    local f = App.fonts.big:getWidth(text) <= w - 16 and App.fonts.big or App.fonts.normal
    S.fancy(text, x, Layout.middle(top + 11, 18, f), C.signGold, f, "center", w)
    return
  end
  local glow = on and 0.75 + 0.25 * math.sin((t or 0) * 5) or 0
  lg.setColor(on and { 1, 0.8, 0.3 } or C.bar)
  lg.polygon("fill", x + 8, y, x + w - 14, y, x + w - 8, y + 7, x + w, y + 7, x + w - 7, y + h, x, y + h)
  local a, b = C.sign, C.marked
  lg.setColor(a[1] + (b[1] - a[1]) * glow, a[2] + (b[2] - a[2]) * glow, a[3] + (b[3] - a[3]) * glow)
  lg.polygon(
    "fill",
    x + 10,
    y + 2,
    x + w - 15,
    y + 2,
    x + w - 9,
    y + 9,
    x + w - 3,
    y + 9,
    x + w - 9,
    y + h - 2,
    x + 3,
    y + h - 2
  )
  lg.setColor(0, 0, 0, 0.14)
  for gy = y + 5, y + h - 4, 4 do
    lg.rectangle("fill", x + 8, gy, w - 18, 1)
  end
  local f = App.fonts.big:getWidth(text) <= w - 20 and App.fonts.big or App.fonts.normal
  S.fancy(text, x, Layout.middle(y + 2, h - 4, f), C.signGold, f, "center", w - 4)
end

-- A tab with rounded ends, like the bubbles of the original
function S.bubble(text, x, y, w, h, colour, on)
  local look = dress()
  if look then return look.tab(text, x, y, w, h, on) end
  lg.setColor(on and { 1, 1, 1 } or { 0.05, 0.08, 0.3 })
  lg.rectangle("fill", x - 1, y - 1, w + 2, h + 2, h / 2 + 1, h / 2 + 1)
  local k = on and 1 or 0.5
  lg.setColor(colour[1] * k, colour[2] * k, colour[3] * k)
  lg.rectangle("fill", x, y, w, h, h / 2, h / 2)
  lg.setColor(1, 1, 1, on and 0.22 or 0.1)
  lg.rectangle("fill", x + 7, y + 2, w - 14, h * 0.28, 3, 3)
  local f = App.fonts.small
  if f:getWidth(text) > w - 8 then f = App.fonts.tiny end
  S.fancy(text, x, Layout.middle(y, h, f), C.bubble, f, "center", w)
end

function S.button(text, x, y, w, on)
  local look = dress()
  if look then return look.button(text, x, y, w, on) end
  local font
  text, font = Layout.fit(text, w - 8, App.fonts.normal, App.fonts.small, App.fonts.tiny)
  if Parts.draw(on and "key-on" or "key", x, y, w) then
    return S.fancy(text, x, Layout.middle(y, 23, font), on and C.signGold or C.back, font, "center", w)
  end
  lg.setColor(0.2, 0.94, 0.45)
  lg.rectangle("fill", x, y, w, 22, 5, 5)
  lg.setColor(on and C.marked or C.sign)
  lg.rectangle("fill", x + 1.5, y + 1.5, w - 3, 19, 4, 4)
  S.fancy(text, x, Layout.middle(y, 22, font), on and C.signGold or C.back, font, "center", w)
end

-- The five places a skill or an item reaches, from the left to the right as in Combat.reach: bit 4 is the first one.
-- Another colour where these places are always the same, as in the original. 39 px wide, 9 px high;
-- small: 24 and 6, without an edge.
function S.range(what, x, y, small)
  local r, mask = C.range, what.targets == 0 and 4 or what.targets or 4
  for i = 0, 4 do
    local lit = math.floor(mask / 2 ^ (4 - i)) % 2 == 1
    if not small then
      lg.setColor(r.edge)
      lg.rectangle("fill", x + i * 8, y, 7, 9)
    end
    lg.setColor(lit and (what.all and r.all or r.on) or small and r.empty or r.off)
    if small then
      lg.rectangle("fill", x + i * 5, y, 4, 6)
    else
      lg.rectangle("fill", x + i * 8 + 1, y + 1, 5, 7)
    end
  end
end

local gaugeStyle = {}
function S.gauge(label, n, most, x, y, w, colour)
  local f = App.fonts.tiny
  gaugeStyle[1], gaugeStyle[2], gaugeStyle[3] = colour, colour, C.trough
  S.fancy(label, x, y - 1, gaugeStyle, f)
  lg.setColor(C.trough)
  lg.rectangle("fill", x + 14, y + 2, w - 14, 5)
  lg.setColor(1, 1, 1, 0.8)
  lg.rectangle("line", x + 14.5, y + 2.5, w - 15, 4)
  lg.setColor(colour)
  lg.rectangle("fill", x + 15, y + 3, (w - 16) * Layout.share(n, most), 3)
  G.text(("%d/%d"):format(n, most), x + 14, y + 8, nil, f)
end

-- A bar of metal with a light that runs over it and small stars that flash up and go, t in seconds. g: { light, dark,
-- shine = 0 to 1, stars = how many }
local function metal(g, x, y, w, h, t)
  for i = 0, h - 1 do
    local k = math.abs(i / math.max(1, h - 1) - 0.3) / 0.7
    lg.setColor(g[1][1] + (g[2][1] - g[1][1]) * k, g[1][2] + (g[2][2] - g[1][2]) * k, g[1][3] + (g[2][3] - g[1][3]) * k)
    lg.rectangle("fill", x, y + i, w, 1)
  end
  local at = (t % 2.6) / 1.3 * (w + 50) - 25 -- it runs for half of the time
  for i = -14, 14 do
    local px = at + i
    if px >= 0 and px < w then
      lg.setColor(1, 1, 1, g.shine * (1 - math.abs(i) / 15))
      lg.rectangle("fill", x + math.floor(px), y, 1, h)
    end
  end
  for i = 1, g.stars do
    local turn = t * 0.9 + i * 0.37
    local n, k = math.floor(turn), math.sin(turn % 1 * math.pi) -- a new place each time
    local px, py, r = x + 3 + (n * 0.618 + i * 0.283) % 1 * (w - 6), y + (n * 0.414 + i * 0.57) % 1 * h, 5 * k * g.shine
    lg.setColor(1, 1, 0.9, k * g.shine)
    lg.polygon("fill", px - r, py, px, py - 1.1, px + r, py, px, py + 1.1)
    lg.polygon("fill", px, py - r, px + 1.1, py, px, py + r, px - 1.1, py)
  end
end

-- Scan data: the bar is full at `full` percent. What is beyond, up to `most`, fills it a second time: in red, in silver
-- from C.scan.silverAt on; at `most` all is gold.
function S.scan(n, full, most, x, y, w)
  lg.setColor(C.trough)
  lg.rectangle("fill", x, y, w, 7)
  lg.setColor(n >= full and C.scan.full or C.hp)
  lg.rectangle("fill", x + 1, y + 1, (w - 2) * math.min(1, n / full), 5)
  if n >= most and most > full then
    metal(C.scan.gold, x + 1, y + 1, w - 2, 5, love.timer.getTime())
  elseif n > full and most > full then
    local wide = (w - 2) * (n - full) / (most - full)
    if n >= C.scan.silverAt then
      metal(C.scan.silver, x + 1, y + 1, wide, 5, love.timer.getTime())
    else
      lg.setColor(C.scan.over)
      lg.rectangle("fill", x + 1, y + 1, wide, 5)
    end
  end
end

local function heart(x, y, o)
  lg.circle("fill", x + 3, y + 3.5, 3 + o)
  lg.circle("fill", x + 8, y + 3.5, 3 + o)
  lg.polygon("fill", x - o, y + 5, x + 11 + o, y + 5, x + 5.5, y + 11 + o)
end

-- n of 3 hearts are red
function S.hearts(n, x, y)
  for i = 0, 2 do
    local cx = x + i * 13
    if not Parts.draw(i < n and "heart" or "heart.none", cx - 3, y - 2) then
      lg.setColor(0.2, 0.1, 0.35)
      heart(cx, y, 1)
      lg.setColor(i < n and { 1, 0.25, 0.45 } or { 0.25, 0.25, 0.65 })
      heart(cx, y, 0)
    end
  end
end

-- A Digimon in a round frame of radius r
function S.face(id, x, y, r, alive)
  lg.setColor(C.bar)
  lg.circle("fill", x, y, r)
  lg.setColor(C.face)
  lg.circle("fill", x, y, r - 1.5)
  G.digimon(App.content, id, x, y + r * 0.72, r * 1.5, false, alive == false and 0.4 or 1)
end

-- How the buttons are called in the hints, "Enter: use   Escape: back" or with the signs of a controller, for "primary", "use", "secondary", "back":
-- words of lang/ after "key."
local keyed, lines = {}, 0
function S.keys(...)
  local out, a, list = {}, { ... }, {}
  for i = 1, #a, 2 do
    local key, word = Input.tell(a[i]), T("key." .. a[i + 1])
    out[#out + 1] = Input.named(key, word)
    list[#list + 1] = { key = key, word = word, action = a[i] }
  end
  local line = table.concat(out, "   ")
  if not keyed[line] then
    if lines > 60 then
      keyed, lines = {}, 0
    end
    keyed[line], lines = list, lines + 1
  end
  return line
end

-- A hint for a look that draws the buttons as keys: its words, and the list { { key, word, action }, ... } of the lines
-- made by S.keys
function S.hint(text)
  local words, keys = {}, {}
  for line in ((text or "") .. "\n"):gmatch("(.-)\n") do
    if keyed[line] then
      for _, k in ipairs(keyed[line]) do
        keys[#keys + 1] = k
      end
    elseif line ~= "" then
      words[#words + 1] = line
    end
  end
  return table.concat(words, " "), keys
end

-- The bar behind a chosen row
function S.chosen(x, y, w, h, faint)
  local look = dress()
  if look then return look.chosen(x, y, w, h, faint) end
  local c, e = C.chosen, C.chosenEdge
  lg.setColor(c[1], c[2], c[3], faint and 0.5 or 1)
  lg.rectangle("fill", x, y, w, h, 3, 3)
  lg.setColor(e[1], e[2], e[3], faint and 0.4 or 1)
  lg.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 3, 3)
end

return S
