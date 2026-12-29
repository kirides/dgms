-- The fonts of the screens, App.fonts. "modern": letters drawn at the resolution of the window; "classic": pixels as
-- large as those of the pictures, from the font of the game's talk boxes where it fits. Sizes are in px of the view in
-- both.
local Log = require("src.log")
local App = require("src.app")
local View = require("src.core.view")
local Lang = require("src.lang")
local LangFont = require("src.langfont")
local Cache = require("src.cache")
local F = {
  FILE = "assets/fonts/NotoSans-Regular.ttf", -- not the built-in font: that differs between versions; with kana (tools/kana.py)
  SIGNS = "assets/fonts/signs.ttf", -- star, note, heart, arrows (tools/signs.py)
  BUTTONS = "assets/fonts/buttons.ttf", -- those of controllers (src/core/pads.lua, tools/signs.py)
}
local SIZES = { tiny = 8, small = 10, normal = 12, talk = 14, big = 18, title = 34 }
local TOUCH = { tiny = 9, small = 11, normal = 13 } -- on a phone
-- these come from the game in "classic"; the number: size of letters it does not have
local GAMES = { small = 10, normal = 10, talk = 12 }
local MOST = 600 -- letters beyond the usual ones
local made, now = {}, nil -- { { key, fonts, larger }, ... }, the ones in use first
-- The same for parts of the screen that are drawn larger or smaller, by their scale. A message that is too long for the
-- screen has a scale of its own, so only the last ones stay. Each size is made when something is written in it: all of
-- them with their signs stopped a tablet for 0.15 s, and most parts use one or two.
-- They stay with the usual ones they belong to: on a PS Vita a player goes from the buttons to the screen and back all
-- the time, and new ones each time filled the memory.
local LARGER = 6
local PICTURE = 128 * 128 * 2 -- bytes of a font's letters on the graphics chip, at first

-- A font file for love.graphics.newFont. All sizes share it: by its name LÖVE would read and unpack it again for each,
-- and keep a copy with each.
local files = {}
function F.file(name)
  local own = LangFont.data(name)
  if own then return own end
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
  local key = (View.sharp and tostring(k) or tostring(game or "classic"))
    .. (View.touch and " touch" or "")
    .. " "
    .. (game and Lang.turn or LangFont.turns()) -- of the letters of a game each one counts
  if key == now then return end
  require("src.core.stills").clear()
  now = key
  -- The last ones stay as well: with a finger letters are larger, and one may change to buttons and back at any time.
  -- A window that is being resized does not pile them up.
  if made[2] and made[2][1] == key then
    made = { made[2], made[1] }
  elseif not made[1] or made[1][1] ~= key then
    made = { { key, F.make(k, game), Cache.new(LARGER) }, made[1] }
  end
  for name, f in pairs(made[1][2]) do
    App.fonts[name] = f
  end
end

-- k: px of the screen for one of the letters' own; game: the font of the game or nil; late: each size is only made when
-- it is asked for
function F.make(k, game, late)
  local set, own = {}, LangFont.get()
  local lang = not View.sharp and own.pixel or own.main
  -- Too many letters for one row of them (src/ui/gamefont.lua), or the language has its own pixels
  if own.pixel or #own.letters > MOST then game = nil end
  k = math.max(k, 0.25) -- a window may be a few px large; there are no letters of 0 px
  local sizes, sharp = View.touch and TOUCH or SIZES, View.sharp
  local function font(name)
    local size = sizes[name] or SIZES[name]
    if name == "buttons" then -- alone, with what lies behind them (src/ui/battle/wheel.lua)
      F.note(1)
      return love.graphics.newFont(F.file(F.BUTTONS), sizes.small, "none", k)
    end
    if not size then return nil end
    local how = sharp and "normal" or "mono"
    local first, second = F.FILE, lang and lang.name
    if lang and lang.whole then
      first, second = second, first
    end
    local f = love.graphics.newFont(F.file(first), size, how, k)
    -- for signs it does not have
    local others = {
      love.graphics.newFont(F.file(F.SIGNS), size, how, k),
      love.graphics.newFont(F.file(F.BUTTONS), size, "none", k), -- too fine for pixels without shades
      love.graphics.newFont(size, how, k),
    }
    if second then table.insert(others, 1, love.graphics.newFont(F.file(second), size, how, k)) end
    f:setFallbacks(unpack(others))
    F.note(1 + #others)
    if sharp then
      f:setFilter("linear", "linear")
    else
      f:setFilter("nearest", "nearest")
    end
    if game and GAMES[name] then
      local ok, pixels = pcall(require("src.ui.gamefont").new, game, f, GAMES[name], lang and lang.name, own.letters)
      if ok then
        f = pixels
        f:setFilter("nearest", "nearest")
      else
        Log.warn("fonts", "letters of the game: %s", tostring(pixels))
      end
    end
    return f
  end
  setmetatable(set, {
    __index = function(_, name)
      local f = font(name)
      set[name] = f
      return f
    end,
  })
  if late then return set end
  for name in pairs(SIZES) do
    set[name] = font(name)
  end
  set.buttons = font("buttons")
  return set
end

-- So many fonts were made: LÖVE does not count their letters among the textures
function F.note(count) require("src.memory").note(count * PICTURE) end

-- What to write with instead of one of our fonts for headings: another file when it lacks the letters of the language
function F.pick(file, bold)
  local own = LangFont.get()
  if bold and own.bold then return own.bold.name end
  if #own.letters == 0 or not LangFont.lacks(love.graphics.newFont(F.file(file), 12)) then return file end
  return own.main and own.main.whole and own.main.name or F.FILE
end

-- paint(...) draws at `scale` times the usual size, with letters as sharp as elsewhere.
function F.scaled(scale, paint, ...)
  local lg, usual = love.graphics, App.fonts
  if scale ~= 1 and View.sharp then
    local larger = made[1][3]
    App.fonts = larger:get(scale) or larger:put(scale, F.make(View.density() * scale, nil, true))
  end
  lg.push()
  lg.scale(scale)
  paint(...)
  lg.pop()
  App.fonts = usual
end

return F
