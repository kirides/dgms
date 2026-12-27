-- The beginning of a new game and the keyboard for names out of the pictures of the original, where a game says which
-- (game.start, data/games/lostevo/start.lua); only the Classic theme uses them.
local T = require("src.lang").text
local App = require("src.app")
local View = require("src.core.view")
local Input = require("src.core.input")
local Theme = require("src.ui.theme")
local Layout = require("src.ui.layout")
local G = require("src.gfx")
local M = {}

function M.get()
  local c = App.content
  return not Theme.get() and c and c.battleParts and c.game.start or nil
end

-- How large a picture of w x h px of the DS is drawn: whole px of the window, unless that leaves too much room
function M.zoom(w, h)
  local d, most = View.density(), math.min(View.w / w, View.h / h)
  local whole = math.floor(most * d) / d
  return whole >= 0.75 * most and whole or math.floor(most * 4) / 4
end

local function picture(n)
  local p = App.content.battleParts.panel(n)
  local image = p and G.picture(p)
  if image then image:setFilter("nearest", "nearest") end
  return image
end

-- A part of screen n, box = { x, y, w, h } of it
local function piece(n, box, x, y, k)
  local lg, image = love.graphics, picture(n)
  if not image then return end
  lg.setColor(1, 1, 1)
  lg.draw(image, lg.newQuad(box[1], box[2], box[3], box[4], image:getDimensions()), x, y, 0, k)
end

-- The ground of the pages of a new game, over the whole view
function M.ground(k)
  local n = M.get().ground
  for y = 0, View.h, 192 * k do
    for x = View.w / 2 - 128 * k - math.ceil(View.w / (512 * k)) * 256 * k, View.w, 256 * k do
      piece(n, { 0, 0, 256, 192 }, x, y, k)
    end
  end
end

function M.logo(y, k)
  local logo = M.get().logo
  piece(logo.panel, logo.box, math.floor((View.w - logo.box[3] * k) / 2), y, k)
end

-- The green strip with a question of up to two lines
function M.strip(text, y, k)
  local lg, strip = love.graphics, M.get().strip
  local x, f = math.floor(View.w / 2 - 128 * k), App.fonts.talk
  piece(strip.panel, strip.box, x, y, k)
  local _, lines = f:getWrap(text, 236 * k)
  if #lines * f:getHeight() > 36 * k then f = App.fonts.normal end
  _, lines = f:getWrap(text, 236 * k)
  lg.setFont(f)
  lg.setColor(1, 1, 1)
  local top = y + (strip.box[4] * k - #lines * f:getHeight()) / 2
  for i, l in ipairs(lines) do
    lg.printf(l, x, math.floor(top + (i - 1) * f:getHeight()), 256 * k, "center")
  end
end

function M.hero(i, frame, x, y, k) G.frame(App.content.menuSprite(M.get().heroes[i]), frame, x, y, k) end

-- The keyboard -----------------------------------------------------------------

-- Rows of keys { label, char or call, x, y, w, h }; page: "capitals", "small" or "digits"
function M.rows(page)
  local B, rows = App.content.game.start.keyboard, {}
  local function key(box, k)
    k.x, k.y, k.w, k.h = box[1], box[2], box[3], box[4]
    return k
  end
  for i, line in ipairs(B.rows) do
    local r, j = {}, 0
    if page ~= "digits" or i == 1 then
      if page == "small" then line = line:lower() end
      for c in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        r[#r + 1] = key({ B.from[1] + 16 * j, B.from[2] + 16 * (i - 1), 16, 16 }, { char = c })
        j = j + 1
      end
      if page ~= "digits" and i == 4 then
        table.insert(r, 1, key(B.toCapitals, { call = "capitals", label = "ABC" }))
      end
      if i == 5 then table.insert(r, 1, key(B.toSmall, { call = "small", label = "abc" })) end
      if i == 5 then r[#r + 1] = key(B.space, { char = " " }) end
    end
    if i == 4 then r[#r + 1] = key(B.delete, { call = "delete" }) end
    if #r > 0 then rows[#rows + 1] = r end
  end
  local b, last = B.buttons, {}
  for i, call in ipairs({ "default", "clear", "finish" }) do
    last[i] = key({ b[2 + i][1], b[1], b[2 + i][2], b[2] }, { call = call, label = T("name." .. call), button = true })
  end
  rows[#rows + 1] = last
  return rows
end

-- The key of `row` that is nearest to key k
function M.nearest(row, k)
  local best, far
  for i, o in ipairs(row) do
    local d = math.abs(o.x + o.w / 2 - k.x - k.w / 2)
    if not far or d < far then
      best, far = i, d
    end
  end
  return best
end

local function button(x, y, w, h, k, colour, edge)
  local lg, c = love.graphics, 5 * k
  local shape = { x, y + h / 2, x + c, y, x + w - c, y, x + w, y + h / 2, x + w - c, y + h, x + c, y + h }
  lg.setColor(colour)
  lg.polygon("fill", shape)
  lg.setColor(edge)
  lg.setLineWidth(k * 1.5)
  lg.polygon("line", shape)
  lg.setLineWidth(1)
end

-- n: the scene (src/scenes/naming.lua). Returns the places of the keys and the box of the cross.
function M.draw(n)
  local lg, B, start = love.graphics, M.get().keyboard, n.def.start
  local k = M.zoom(256, 192)
  local y = math.floor((View.h - 192 * k) / 2)
  if start then
    M.ground(k)
    local room = View.h - 192 * k
    local small = math.floor(room / 134 * View.density()) / View.density()
    if small >= 0.9 then
      small = math.min(small, k)
      M.logo((room - 124 * small) / 2, small)
      y = room
    end
  else
    lg.setColor(0, 0, 0, 0.55)
    lg.rectangle("fill", 0, 0, View.w, View.h)
  end
  local x = math.floor(View.w / 2 - 128 * k)
  piece(B[n.page], { 0, 0, 256, 192 }, x, y, k)
  local function fit(text, box, colour, align)
    local w = box[3] * k
    local s, f = Layout.fit(text, w, k >= 1.5 and App.fonts.normal or App.fonts.small, App.fonts.small, App.fonts.tiny)
    lg.setFont(f)
    lg.setColor(colour)
    lg.printf(s, x + box[1] * k, Layout.middle(y + box[2] * k, box[4] * k, f), w, align or "center")
    return f
  end
  local INK = { 0.12, 0.16, 0.2 }
  fit(n.def.title, { B.title[1] + 2, B.title[2], B.title[3] - 4, B.title[4] }, INK)
  local t = B.text
  local f = fit(n.text, { t[1] + 3, t[2], t[3] - 6, t[4] }, INK, "left")
  if n:room() and n.t % 1 < 0.6 then
    local at = x + (t[1] + 3) * k + math.min(f:getWidth(n.text), (t[3] - 10) * k)
    lg.setColor(0.1, 0.4, 0.9)
    lg.rectangle("fill", at + 1, y + (t[2] + 13) * k, 6 * k, math.max(1, k))
  end

  local function red(box, label)
    lg.setColor(0.7, 0.13, 0.05)
    lg.rectangle("fill", x + (box[1] + 1) * k, y + (box[2] + 1) * k, (box[3] - 2) * k, (box[4] - 2) * k)
    fit(label, box, { 1, 1, 1 })
  end
  if n.page ~= "digits" then red(B.letters, "A/1") end
  local keys = {}
  for i, r in ipairs(n.rows) do
    for j, key in ipairs(r) do
      local on = i == n.row and j == n.col
      local kx, ky, kw, kh = x + key.x * k, y + key.y * k, key.w * k, key.h * k
      keys[#keys + 1] = { x = kx, y = ky, w = kw, h = kh, row = i, col = j, key = key }
      if key.button then
        local dead = key.call == "finish" and not n:ready()
        button(
          kx + k,
          ky,
          kw - 2 * k,
          kh,
          k,
          dead and { 0.45, 0.5, 0.42 } or { 0.02, 0.36, 0.02 },
          on and { 1, 0.95, 0.2 } or { 0.75, 0.62, 0.1 }
        )
        fit(n.label(key), { key.x + 6, key.y, key.w - 12, key.h }, { 1, 1, 1 })
      elseif key.label then
        local box = { key.x, key.y, key.w, key.h }
        if key.call == n.page then
          red(box, key.label)
        else
          lg.setColor(0.93, 0.95, 0.88)
          lg.rectangle("fill", kx + k, ky + k, kw - 2 * k, kh - 2 * k)
          fit(key.label, box, INK)
        end
      end
      if on and not key.button then
        lg.setColor(1, 0.85, 0.05)
        lg.setLineWidth(2 * k)
        lg.rectangle("line", kx + k, ky + k, kw - 2 * k, kh - 2 * k)
        lg.setLineWidth(1)
      end
    end
  end
  local cross
  if n.def.back and Input.device ~= "pad" then
    cross = { x + 256 * k - 24, y + 2, 22 }
    lg.setColor(0.65, 0.1, 0.1)
    lg.rectangle("fill", cross[1], cross[2], 22, 22, 4, 4)
    lg.setFont(App.fonts.normal)
    lg.setColor(1, 1, 1)
    lg.printf("X", cross[1], cross[2] + 4, 22, "center")
  end
  return keys, cross
end

return M
