-- The fonts of the screens, App.fonts. "modern": letters drawn at the resolution of the window; "classic": pixels as
-- large as those of the pictures, from the font of the game's talk boxes where it fits. Sizes are in px of the view in
-- both.
local App = require("src.app")
local View = require("src.core.view")
local F = { FILE = "assets/fonts/NotoSans-Regular.ttf" } -- not the built-in font: that differs between versions of LÖVE
local SIZES = { tiny = 8, small = 10, normal = 12, talk = 14, big = 18, title = 34 }
local TOUCH = { tiny = 9, small = 11, normal = 13 } -- on a phone
-- these come from the game in "classic"; the number: size of letters it does not have
local GAMES = { small = 10, normal = 10, talk = 12 }
local SIGNS = "assets/fonts/signs.ttf" -- star, note, heart, arrows (tools/signs.py)
local KANA = "assets/fonts/NotoSansJP-Kana.ttf" -- what a Japanese ROM writes with
local made, now = {}, nil
local larger = {} -- the same for parts of the screen that are drawn larger or smaller, by their scale

local function ofGame()
  local c = App.content
  local names = c and c.battleParts and c.game and c.game.classic and c.game.classic.fonts
  return names and c.battleParts.font(names.text)
end

-- Call it before drawing: makes the fonts anew when the setting or the scale of the view has changed.
function F.refresh()
  local k = View.sharp and View.density() or 1
  local game = not View.sharp and ofGame() or nil
  local key = (View.sharp and tostring(k) or tostring(game or "classic")) .. (View.touch and " touch" or "")
  if key == now then return end
  now, larger = key, {}
  if not made[key] then made = { [key] = F.make(k, game) } end -- a window that is being resized does not pile them up
  for name, f in pairs(made[key]) do
    App.fonts[name] = f
  end
end

-- k: px of the screen for one of the letters' own; game: the font of the game or nil
function F.make(k, game)
  local set = {}
  for name, size in pairs(SIZES) do
    size = View.touch and TOUCH[name] or size
    local how = View.sharp and "normal" or "mono"
    local f = love.graphics.newFont(F.FILE, size, how, k)
    -- for signs it does not have
    f:setFallbacks(
      love.graphics.newFont(SIGNS, size, how, k),
      love.graphics.newFont(KANA, size, how, k),
      love.graphics.newFont(size, how, k)
    )
    if View.sharp then
      f:setFilter("linear", "linear")
    else
      f:setFilter("nearest", "nearest")
    end
    if game and GAMES[name] then
      local ok, own = pcall(require("src.ui.gamefont").new, game, f, GAMES[name])
      if ok then
        f = own
        f:setFilter("nearest", "nearest")
      else
        print("Letters of the game: " .. tostring(own))
      end
    end
    set[name] = f
  end
  return set
end

-- paint() draws at `scale` times the usual size, with letters as sharp as elsewhere.
function F.scaled(scale, paint)
  local lg, usual = love.graphics, App.fonts
  if scale ~= 1 and View.sharp then
    larger[scale] = larger[scale] or F.make(View.density() * scale)
    App.fonts = larger[scale]
  end
  lg.push()
  lg.scale(scale)
  paint()
  lg.pop()
  App.fonts = usual
end

return F
