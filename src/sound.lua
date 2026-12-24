-- Music and effects of the game, played from the ROM's own sound data (content.sound, see src/rom/sdat.lua and
-- src/synth.lua). Every call is safe without a sound device, without a ROM and before start(): then it does nothing.
local App = require("src.app")
local Settings = require("src.settings")
local Synth = require("src.synth")
local Sound = {}

local BLOCK, BLOCKS = 1024, 12 -- music is prepared 0.4 seconds ahead, so that loading a map does not cut it
local LONGEST = 6 -- seconds of an effect
local on = false
local off = false -- the music is turned off in the settings
local source, song, tune -- the music that plays
local level = 1 -- 0 to 1: a tune that fades out
local effects, order = {}, {} -- decoded effects by number
local last
local lengths, began = {}, {} -- of effects: seconds, and when they were asked for

function Sound.start() on = love.audio ~= nil end

local function archive() return on and App.content and App.content.sound and App.content.sound() or nil end
local function sounds() return App.content and App.content.game and App.content.game.sounds or {} end

-- Many loud instruments at once are pressed together above this level instead of being cut off at the top.
local KNEE = 0.75
local function soft(x)
  local a = x < 0 and -x or x
  if a <= KNEE then return x end
  a = (a - KNEE) / (1 - KNEE)
  a = KNEE + (1 - KNEE) * a / (1 + a)
  return x < 0 and -a or a
end

local function block(s, n)
  local L, R = {}, {}
  for i = 1, n do
    L[i], R[i] = 0, 0
  end
  s:render(L, R, n)
  local d = love.sound.newSoundData(n, Synth.RATE, 16, 2)
  for i = 1, n do
    d:setSample(i - 1, 1, soft(L[i]))
    d:setSample(i - 1, 2, soft(R[i]))
  end
  return d
end

-- n: number of the tune, nil: silence. A tune that plays already goes on, one that has ended can be started again.
function Sound.music(n)
  level = 1
  if n == tune and not (song and song.done) then return end
  local a = archive()
  if not a then return end
  tune = n
  if source then source:stop() end
  local def = n and a.tune(n)
  song = def and Synth.new(a, def) or nil
  if song and not source then
    local ok, s = pcall(love.audio.newQueueableSource, Synth.RATE, 16, 2, BLOCKS)
    if ok then
      source = s
    else
      on, song = false, nil
    end
  end
  Sound.update()
end

-- How loud the tune that plays still is, 0 to 1; the next Sound.music() or Sound.scene() is as loud as always again.
function Sound.fade(v) level = v end
-- One of data/games/<id>/game.lua `sounds`: "battle", "win", "title", "page" (main menu), "counter" (shops), "farm".
-- A list of tunes: one of them by chance. Without one the tune goes on.
function Sound.scene(name)
  local n = sounds()[name]
  if type(n) == "table" then n = n[love.math.random(#n)] end
  if n then Sound.music(n) end
end

-- One of `sounds.words`: "miss", "critical", "up", "down", "status", "falls"; of the results "count", "levelUp",
-- "page".
function Sound.word(name)
  local w = sounds().words
  if w and w[name] then Sound.effect(w[name]) end
end

-- That word stops, if it is still heard
function Sound.hush(name)
  local w = sounds().words
  local s = w and effects[w[name]]
  if s then s:stop() end
end

-- One of `sounds.opening`, the start of a battle: "flash", "words", "leave", "frame", "open", "sight", "scan", "found",
-- "close", "card" (one lands), "menu". The scan is heard until something is found, as in the original; "nothing": this
-- enemy gives no
-- scan data. "over": the player has skipped the rest.
function Sound.opening(name)
  local w = sounds().opening
  if not w then return end
  if (name == "found" or name == "nothing" or name == "over") and w.scan and effects[w.scan] then
    effects[w.scan]:stop()
  end
  if w[name] then Sound.effect(w[name]) end
end

function Sound.playing() return tune end
-- Forget everything of the game that ran, before another one starts.
function Sound.reset()
  if source then source:stop() end
  if last then last:stop() end
  source, song, tune, last, effects, order, Sound.own, level = nil, nil, nil, nil, {}, {}, nil, 1
  lengths, began = {}, {}
end

-- Keeps the music going; call it every frame.
function Sound.update()
  if not source or not song then return end
  if Settings.music == 0 then -- off: do not work for nothing; it starts anew when it is on again
    if not off then
      source:stop()
      off = true
    end
    return
  elseif off then
    off, song = false, Synth.new(archive(), archive().tune(tune))
  end
  source:setVolume(Settings.music * level)
  while not song.done and source:getFreeBufferCount() > 0 do
    source:queue(block(song, BLOCK))
  end
  if not source:isPlaying() and source:getFreeBufferCount() < BLOCKS then source:play() end
end

-- Makes effect n ready to be heard and remembers how long it takes, `lengths` in seconds
local function decode(a, n)
  if effects[n] ~= nil then return end
  local def = a.effect(n)
  effects[n] = false
  if def then
    local s = Synth.new(a, def)
    local parts, size = {}, 0
    while not s.done and size < LONGEST * Synth.RATE do
      parts[#parts + 1] = block(s, BLOCK)
      size = size + BLOCK
    end
    local all = love.sound.newSoundData(size, Synth.RATE, 16, 2)
    for i, p in ipairs(parts) do
      for k = 0, BLOCK - 1 do
        for c = 1, 2 do
          all:setSample((i - 1) * BLOCK + k, c, p:getSample(k, c))
        end
      end
    end
    lengths[n] = size / Synth.RATE
    local ok, made = pcall(love.audio.newSource, all)
    effects[n] = ok and made or false
    order[#order + 1] = n
    if #order > 40 then effects[table.remove(order, 1)] = nil end
  end
end

-- n: number of the effect, nil: stop the last one.
function Sound.effect(n)
  if not n then
    if last then last:stop() end
    return
  end
  began[n] = love.timer.getTime()
  local a = Settings.effects > 0 and archive()
  if not a then return end
  decode(a, n)
  local s = effects[n]
  if not s then return end
  s:stop()
  s:setVolume(Settings.effects)
  s:play()
  last = s
end

-- what the player does in menus: "move", "ok" or "back"; "no": that does not work, "pay": bought or sold (World DS),
-- "turn": another page. Sound.own = true: the screen has its own for "move".
function Sound.menu(kind)
  if Sound.own and kind == "move" then return end
  local m = sounds().menu
  if m and m[kind] then Sound.effect(m[kind]) end
end

-- A press sounds only once the scene has seen it: it may answer with something else than the usual.
local pending
function Sound.press(kind) pending = kind end
function Sound.answer(kind)
  if pending == nil then
    Sound.menu(kind)
    return
  end
  local m = sounds().menu
  if m and m[kind] then pending = kind end -- else the press keeps its usual sound: Dawn and Dusk have none for paying
end

function Sound.release()
  local kind = pending
  pending = nil
  if kind then Sound.menu(kind) end
end

-- Seconds until effect n is over: scripts wait for that, also when nobody hears it.
function Sound.left(n)
  local a = began[n] and archive()
  if not a then return 0 end
  decode(a, n)
  return math.max(0, (lengths[n] or 0) - (love.timer.getTime() - began[n]))
end

-- Effect n stops, if it is still heard
function Sound.stop(n)
  local s = effects[n]
  if s then s:stop() end
  began[n] = nil
end

return Sound
