-- The talk of Lost Evolution: a white strip as wide as the screen, above or below, with a portrait at one end and the
-- name on a plate beside it. The scripts say which kind (command 90, table at 0x021533DC); the pictures are menu parts
-- ("talk.<kind>"), so other themes keep their own box. Places are in px of the original.
local App = require("src.app")
local G = require("src.gfx")
local View = require("src.core.view")
local Layout = require("src.ui.layout")
local Parts = require("src.ui.parts")
local Balloon = require("src.ui.balloon")
local M = {}

-- kind -> below: at the lower edge; face, name: "left", "right" or nil; over: the name stands over the strip
local KINDS = {
  [0] = { part = "talk.right", face = "right", name = true },
  [2] = { part = "talk.left", face = "left", name = true },
  [4] = { part = "talk.name", name = true, over = true },
  [6] = { part = "talk.left.over", face = "left", name = true, over = true },
  [8] = { part = "talk.right.over", face = "right", name = true, over = true },
  [12] = { part = "talk.plain", centred = true },
}
local HIGH, PLATE, OVER = 48, 20, 24 -- of the strip, how much more the plate takes, and where it ends over a strip

-- Which kind a script means; row: where a plain one stands, in 8 px of a screen of 24 rows; down: always the lower
-- edge, since a scene has its window at the top
function M.kind(n, row, down)
  if down and n < 10 and n % 2 == 0 then n = n < 2 and 9 or n < 4 and 7 or n + 1 end
  local plain = n >= 10
  local k = KINDS[plain and 12 or n - n % 2] or KINDS[12]
  local below = n % 2 == 1
  if plain then below = down or (row or 18) >= 9 end
  return { k = k, below = below, middle = plain and row == 9 and not down }
end

function M.has() return App.fonts ~= nil and Parts.get("talk.plain") ~= nil end

-- whole px of the window for each px of the original, so that three lines fit
function M.zoom()
  local d = View.density()
  return math.max(1, math.floor(2 * d + 0.5)) / d
end

-- Box of the whole in px of the view: x, y, w, h, and the box of the text in it
function M.box(kind)
  kind = kind or M.kind(12)
  local z, k = M.zoom(), kind.k
  local wide = math.min(400, math.floor(View.w / z))
  local h = HIGH + (k.name and PLATE or 0)
  local x = math.floor((View.w - wide * z) / 2)
  local y = kind.middle and math.floor((View.h - h * z) / 2) or kind.below and View.h - h * z or 0
  local left = k.face == "left" and 48 or k == KINDS[4] and 22 or 10
  local text = { left, k.over and OVER + 7 or k.name and 6 or 8, wide - left - (k.face == "right" and 50 or 12), 33 }
  return x, y, wide, h, text
end

local function name(kind, text, x, y, wide, z)
  local k = kind.k
  local f = App.fonts.normal
  local w = 92 * z
  text, f = Layout.fit(text, w - 6, f, App.fonts.small, App.fonts.tiny)
  local px = k.face == "right" and wide - 97 or 3
  G.text(text, x + px * z + (w - f:getWidth(text)) / 2, Layout.middle(y + (k.over and 7 or 49) * z, 16 * z, f), nil, f)
end

-- The strip without its words. sprite: number of the portrait
function M.draw(kind, who, sprite)
  kind = kind or M.kind(12)
  local lg, z, k = love.graphics, M.zoom(), kind.k
  local x, y, wide, h = M.box(kind)
  local image = Parts.image(k.part, wide, h)
  if not image then return end
  lg.setColor(1, 1, 1)
  lg.draw(image, x, y, 0, z, z)
  local s = k.face and sprite and App.content.menuSprite(sprite)
  if s then -- it stands on the lower edge of its frame and may rise above it
    local a = s.anims and s.anims[0] and s.anims[0][1] or { ax = 0, ay = 0 }
    -- one of a Digimon, of a mod or of another game hangs from its upper edge instead: into the middle, on the edge
    if a.ay < s.h / 2 then a = { ax = math.floor((s.w - 42) / 2), ay = s.h } end
    lg.push()
    lg.translate(x + ((k.face == "right" and wide - 42 or 0) - a.ax) * z, y + ((k.over and 65 or 41) - a.ay) * z)
    lg.scale(z)
    Balloon.picture(s, 0, 0, s.w, s.h)
    lg.pop()
  end
  if k.name and who and who ~= "" then name(kind, who, x, y, wide, z) end
end

return M
