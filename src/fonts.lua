-- The fonts of the screens, App.fonts. "modern": letters drawn at the resolution of the window; "classic": pixels as
-- large as those of the pictures, from the font of the game's talk boxes where it fits. Sizes are in px of the view in
-- both.
local Log = require("src.log")
local App = require("src.app")
local View = require("src.core.view")
local F = {
  FILE = "assets/fonts/NotoSans-Regular.ttf", -- not the built-in font: that differs between versions of LÖVE
  SIGNS = "assets/fonts/signs.ttf", -- star, note, heart, arrows (tools/signs.py)
  BUTTONS = "assets/fonts/buttons.ttf", -- those of controllers (src/core/pads.lua, tools/signs.py)
}
local SIZES = { tiny = 8, small = 10, normal = 12, talk = 14, big = 18, title = 34 }
local TOUCH = { tiny = 9, small = 11, normal = 13 } -- on a phone
-- these come from the game in "classic"; the number: size of letters it does not have
local GAMES = { small = 10, normal = 10, talk = 12 }
local KANA = "assets/fonts/NotoSansJP-Kana.ttf" -- what a Japanese ROM writes with
local made, now = {}, nil -- { { key, fonts }, ... }, the ones in use first
local larger = {} -- the same for parts of the screen that are drawn larger or smaller, by their scale

-- A font file for love.graphics.newFont. All sizes share it: by its name LÖVE would read and unpack it again for each,
-- and keep a copy with each.
local files = {}
function F.file(name)
  files[name] = files[name] or love.filesystem.newFileData(name)
  return files[name]
end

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
  -- The last ones stay as well: with a finger letters are larger, and one may change to buttons and back at any time.
  -- A window that is being resized does not pile them up.
  if made[2] and made[2][1] == key then
    made = { made[2], made[1] }
  elseif not made[1] or made[1][1] ~= key then
    made = { { key, F.make(k, game) }, made[1] }
  end
  for name, f in pairs(made[1][2]) do
    App.fonts[name] = f
  end
end

-- k: px of the screen for one of the letters' own; game: the font of the game or nil
function F.make(k, game)
  local set = {}
  k = math.max(k, 0.25) -- a window may be a few px large; there are no letters of 0 px
  for name, size in pairs(SIZES) do
    size = View.touch and TOUCH[name] or size
    local how = View.sharp and "normal" or "mono"
    local f = love.graphics.newFont(F.file(F.FILE), size, how, k)
    -- for signs it does not have
    f:setFallbacks(
      love.graphics.newFont(F.file(F.SIGNS), size, how, k),
      love.graphics.newFont(F.file(F.BUTTONS), size, "none", k), -- too fine for pixels without shades
      love.graphics.newFont(F.file(KANA), size, how, k),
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
        Log.warn("fonts", "letters of the game: %s", tostring(own))
      end
    end
    set[name] = f
  end
  -- buttons alone, with what lies behind them (src/ui/battle/wheel.lua)
  local size = View.touch and TOUCH.small or SIZES.small
  set.buttons = love.graphics.newFont(F.file(F.BUTTONS), size, "none", k)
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
