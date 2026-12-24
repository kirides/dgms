-- Runs the game the same way every time, for tests/shots.py: a clock of its own, fixed random numbers, and a player
-- that presses buttons at random. Every few presses it notes the checksum of the picture, so that two versions of the
-- code can be compared.
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local M = {}

local FRAME = 1 / 20 -- seconds of the game per picture
local LOG = "steady.txt"

-- What the player presses, and how often in comparison with the others
local PRESSES = {
  { "up", 5 },
  { "down", 8 },
  { "left", 4 },
  { "right", 5 },
  { "primary", 12 },
  { "secondary", 3 },
  { "menu", 2 },
  { "tab_prev", 1 },
  { "tab_next", 2 },
  { "farm", 0.3 },
}

-- options: "seed=7,presses=300,every=3,keep=12;40"; keep: numbers of the pictures to write as shot-<n>.png
local function parse(text)
  local o = { seed = 1, presses = 200, every = 2, keep = {} }
  for key, value in text:gmatch("(%w+)=([^,]+)") do
    if key == "keep" then
      for n in value:gmatch("%d+") do
        o.keep[tonumber(n)] = true
      end
    else
      o[key] = tonumber(value)
    end
  end
  return o
end

-- A random number generator apart from that of the game: what the game draws must not depend on how often the player
-- asks.
local function dice(seed)
  local state = seed
  return function()
    state = (state * 16807) % 2147483647
    return state / 2147483647
  end
end

local function choose(roll)
  local all = 0
  for _, p in ipairs(PRESSES) do
    all = all + p[2]
  end
  local at = roll * all
  for _, p in ipairs(PRESSES) do
    at = at - p[2]
    if at < 0 then return p[1] end
  end
  return PRESSES[1][1]
end

-- LÖVE 12 wants to know the form of the result, and writes a warning into the picture without it
local function md5(text)
  if love.getVersion() >= 12 then return love.data.hash("string", "md5", text) end
  return love.data.hash("md5", text)
end

-- The scene on top as a word, so that a difference can be found quickly
local function where()
  local top = Scenes.top()
  for name, module in pairs(package.loaded) do
    if type(name) == "string" and name:match("^src%.scenes%.") and getmetatable(top or {}) == module then
      return name
    end
  end
  return "?"
end

function M.install(text)
  -- Its player saves and changes settings: only in a folder that tests/shots.py made for it, never in the real one
  if love.filesystem.getIdentity() == "dwds-engine" or not love.filesystem.getInfo("throwaway") then
    print("steady: this is not a throwaway save folder: " .. love.filesystem.getSaveDirectory())
    os.exit(1)
  end
  local o = parse(text or "")
  local now, presses, shots, lines = 0, 0, 0, {}
  local roll, date = dice(o.seed), os.date
  love.timer.getTime = function() return now end
  love.timer.getDelta = function() return FRAME end
  love.window.setFullscreen = function() return false end
  os.time = function(t) return t and 0 or 1000000000 + math.floor(now) end
  os.date = function(format, t) return date("!" .. (format or "%c"):gsub("^!", ""), t or os.time()) end
  love.math.setRandomSeed(o.seed)
  math.randomseed(o.seed)

  local function note(data)
    shots = shots + 1
    local sum = love.data.encode("string", "hex", md5(data:getString()))
    lines[#lines + 1] = ("%d %s %s"):format(shots, sum, where())
    if o.keep[shots] then data:encode("png", ("shot-%d.png"):format(shots)) end
  end

  local function press()
    presses = presses + 1
    if Input.touchMode and roll() < 0.3 then
      local View = require("src.core.view")
      Input.onPointer(math.floor(roll() * View.w), math.floor(roll() * View.h))
    else
      Input.emit(choose(roll()))
    end
  end

  -- An error is noted like a picture, instead of LÖVE's blue screen that waits for somebody.
  local function finish()
    love.filesystem.write(LOG, table.concat(lines, "\n") .. "\n")
    return 0
  end
  local function failed(message)
    lines[#lines + 1] = debug.traceback("error: " .. tostring(message), 2):gsub("%s*\n%s*", " | ")
    return finish
  end

  function love.run()
    love.errorhandler = failed
    love.load(love.arg.parseGameArguments(arg))
    local frame = 0
    return function()
      love.event.pump()
      for name, a, b, c, d, e, f in love.event.poll() do
        if name == "quit" then return a or 0 end
        if love.handlers[name] then love.handlers[name](a, b, c, d, e, f) end
      end
      frame, now = frame + 1, now + FRAME
      if frame > 20 and frame % 6 == 0 then press() end
      love.update(FRAME)
      love.graphics.origin()
      love.graphics.clear(love.graphics.getBackgroundColor())
      love.draw()
      if presses > 0 and frame % (6 * o.every) == 3 then love.graphics.captureScreenshot(note) end
      love.graphics.present()
      if presses >= o.presses then return finish() end
    end
  end
end

return M
