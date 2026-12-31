-- Saves the battery of the Vita. The setting "sleep": when nobody plays, its screen may go dark and it may fall asleep, as its own settings say;
-- LÖVE would keep it awake for ever. The setting "saving": 30 pictures per second, and the clocks the console gives an app by itself instead of the
-- highest ones, see vita_clocks in tools/vita/vita.cpp. Both only while a game is played: the launcher imports and prepares pictures.
local Settings, Speed, Compiler = require("src.settings"), require("src.speed"), require("src.compiler")
local P = {
  on = love ~= nil and love._os == "Vita",
  RATE = 30,
  IDLE = 60, -- s without a button or finger until the console may count its own time
  SCENE = 600, -- the same while a scene plays, which one may just watch
  LATE = 1.3, -- a picture that took so many times as long as it may is late: full clocks
  BOOST = 3, -- s of full clocks after a late picture; twice as long each time that was not enough
  MOST = 60,
  CHECK = 5, -- s until the clocks are looked at again: the console may change them when it wakes up
}
local since = 0 -- s since the last input
local boost, length, calm = 0, P.BOOST, math.huge -- s left of full clocks, s the last ones lasted, s since they ended
local full, awake, look = true, true, 0
local Vita -- vita.power; false in older engines

local function engine()
  if Vita == nil then
    local ok, found = pcall(require, "vita.power")
    Vita = ok and found or false
  end
  return Vita
end

-- A button, a stick or a finger
function P.used() since = 0 end

local function saves() return P.on and Settings.saving and Compiler.playing end

-- Pictures per second, from what the setting "fps" says. In fast forward the setting "fastPictures" makes do with fewer: the game gets just as
-- far, but the graphics chip has half as much to draw.
function P.limit(fps)
  if not saves() and not (Settings.fastPictures and Speed.now > 1) then return fps end
  return fps > 0 and math.min(fps, P.RATE) or P.RATE
end

-- Whether full clocks are needed. dt: s that the last picture took
local function strong(dt)
  if not saves() then
    boost, length, calm = 0, P.BOOST, math.huge
    return true
  end
  if boost > 0 then
    boost = boost - dt
    calm = 0
  else
    calm = calm + dt
    if dt > P.LATE / P.limit(Settings.fps) then
      length = calm < 10 and math.min(length * 2, P.MOST) or P.BOOST
      boost = length
    end
  end
  return boost > 0 or Speed.now > 1
end

-- held: a button or stick is held down; scene: something plays by itself
function P.update(dt, held, scene)
  if not P.on then return end
  since = held and 0 or since + dt
  local stay = not Settings.sleep or not Compiler.playing or since < (scene and P.SCENE or P.IDLE)
  if stay ~= awake then
    awake = stay
    love.window.setDisplaySleepEnabled(not stay)
  end
  local vita, want = engine(), strong(dt)
  if not vita then return end
  look = look - dt
  if want ~= full or look <= 0 then
    full, look = want, P.CHECK
    vita.clocks(want)
  end
end

-- For perf.txt: percent, mAh left, charging, MHz of the processor and of the graphics chip. nil where nobody knows
function P.battery()
  if P.on and engine() then return Vita.battery() end
end

return P
