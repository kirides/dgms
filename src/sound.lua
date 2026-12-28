-- Music and effects of the game, played from the ROM's own sound data (content.sound, see src/rom/sdat.lua and
-- src/synth.lua). Every call is safe without a sound device, without a ROM and before start(): then it does nothing.
local App = require("src.app")
local Settings = require("src.settings")
local Synth = require("src.synth")
local Mixer = require("src.mixer")
local hasFFI, ffi = pcall(require, "ffi")
if not hasFFI then ffi = nil end
local Sound = {}

-- music is prepared 0.4 seconds ahead, so that loading a map does not cut it, and longer where that costs no time
local BLOCK, BLOCKS = 1024, Mixer.there and 48 or 12
-- Of a block so many samples are made at a time, spread over the pictures; at least LOW blocks are always ready
local PART, LOW = 256, 4
local LONGEST = 6 -- seconds of an effect
local FIRST = 2 -- blocks of a new effect that are made at once, before it is heard
local floor = math.floor
local on = false
local off = false -- the music is turned off in the settings
local source, song, tune -- the music that plays
local level = 1 -- 0 to 1: a tune that fades out
local effects, order = {}, {} -- effects by number, ready to be heard; false: there is none
-- New effects that are still being made, by number: { song, parts = blocks of sound, whole = how many of them are full,
-- made = samples in the next one, source, sent = blocks handed to it, wanted = it is to be heard }. They are heard from
-- the first blocks on: a long one made in one go stopped the picture.
local jobs = {}
local leaving -- when the old tune began to fade out, because another one or none is to come; nil: nothing waits
local playing = {} -- the effects heard last, the oldest first: { n, player, priority }
local halt -- halt(n): effect n stops, however it is heard
local last
local prepared = 0 -- samples of the tune that plays, handed to the source since its start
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

local function write(d, at, left, right, n)
  for i = 1, n do
    d:setSample(at + i - 1, 1, soft(left[i]))
    d:setSample(at + i - 1, 2, soft(right[i]))
  end
end
Sound.write = write -- for tools/synth_compare.lua

local function close(s)
  if s and s.close then s:close() end
end

Sound.spent = 0 -- seconds the game has worked on sound; src/perf.lua sets it back
-- A tune or an effect that begins; most: blocks of it at most, nil: of a tune. One with `blocks` is made on another core
-- (src/mixer.lua), the others by render().
local function open(a, def, most)
  local start = love.timer.getTime()
  local s = Mixer.new(a, def, most or 12, most)
  if s then s:ready(most and 2 or 8, 8) end -- mostly there at once: it shall not begin a picture late
  Sound.spent = Sound.spent + love.timer.getTime() - start
  return s or Synth.new(a, def)
end
local L, R = {}, {} -- used again and again: new ones each time were most of what Lua had to clean up
-- The next n samples of s go to `at` (from 0) of the sound data d
local function render(s, d, at, n)
  local start = love.timer.getTime()
  for i = 1, n do
    L[i], R[i] = 0, 0
  end
  s:render(L, R, n)
  write(d, at, L, R, n)
  Sound.spent = Sound.spent + love.timer.getTime() - start
end

local block, made = nil, 0 -- the block that is being made, and how much of it there is
local seen -- when Sound.update was called last

-- How many samples of music to make now: as many as were heard since the last time and a quarter more, but after a long
-- picture not all of it at once. ahead: samples that wait to be heard
local function due(ahead, passed)
  local n = math.ceil(math.min(passed, 1 / 30) * Synth.RATE * 1.25 / PART) * PART
  -- where every picture takes long, as when pictures are prepared, more must be ready than one of them lasts
  return math.max(PART, n, LOW * BLOCK - ahead, math.ceil(2 * passed * Synth.RATE - ahead))
end
Sound.due = due -- for tests

-- The tune that is wanted begins now
local function change()
  leaving = nil
  local a = archive()
  if not a then return end
  if a.tidy then a.tidy() end
  if source then source:stop() end
  local def = tune and a.tune(tune)
  close(song)
  song, prepared, made, seen = def and open(a, def) or nil, 0, 0, nil
  if song and not source then
    local ok, s = pcall(love.audio.newQueueableSource, Synth.RATE, 16, 2, BLOCKS)
    if ok then
      source = s
    else
      on, song = false, nil
    end
  end
end

-- n: number of the tune, nil: silence. A tune that plays already goes on, one that has ended can be started again.
-- Another one fades out first where the game does that (sounds.fade: pictures of 1/60 s, DS 0x020852C8, Dawn 0x0204BD40).
function Sound.music(n)
  local before = level
  level = 1
  if n == tune and not (song and song.done and not leaving) then return end
  if not archive() then return end
  tune = n
  if leaving then return end
  if sounds().fade and before > 0 and song and not song.done and not off and source and source:isPlaying() then
    leaving = love.timer.getTime()
  else
    change()
  end
  Sound.update()
end

-- How loud the tune that plays still is, 0 to 1; the next Sound.music() or Sound.scene() is as loud as always again.
function Sound.fade(v) level = v end
-- One of data/games/<id>/game.lua `sounds`: "battle", "win", "title", "page" (main menu), "counter" (shops), "farm", "evolve".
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
  if w and w[name] then halt(w[name]) end
end

-- One of `sounds.opening`, the start of a battle: "flash", "words", "leave", "frame", "open", "sight", "scan", "found",
-- "close", "card" (one lands), "menu". The scan is heard until something is found, as in the original; "nothing": this
-- enemy gives no
-- scan data. "over": the player has skipped the rest.
function Sound.opening(name)
  local w = sounds().opening
  if not w then return end
  if (name == "found" or name == "nothing" or name == "over") and w.scan then halt(w.scan) end
  if w[name] then Sound.effect(w[name]) end
end

function Sound.playing() return tune end
-- Forget everything of the game that ran, before another one starts.
function Sound.reset()
  if source then source:stop() end
  if last then halt(last) end
  for _, j in pairs(jobs) do
    if j.source then j.source:stop() end
    close(j.song)
  end
  close(song)
  source, song, tune, last, effects, order, Sound.own, level = nil, nil, nil, nil, {}, {}, nil, 1
  leaving, playing = nil, {}
  jobs = {}
  lengths, began = {}, {}
end

local function music()
  local quiet = 1
  if leaving then
    local passed, fade = (love.timer.getTime() - leaving) * 60, sounds().fade or 0
    if passed > fade then
      change()
    else
      quiet = 1 - floor(passed) / fade -- in even steps (measured in melonDS)
    end
  end
  if not source or not song then return end
  if Settings.music == 0 then -- off: do not work for nothing; it starts anew when it is on again
    if not off then
      source:stop()
      off = true
    end
    return
  elseif off then
    close(song)
    off, song, prepared, made, seen = false, open(archive(), archive().tune(tune)), 0, 0, nil
  end
  source:setVolume(Settings.music * level * quiet)
  local now, free = love.timer.getTime(), source:getFreeBufferCount()
  block = block or love.sound.newSoundData(BLOCK, Synth.RATE, 16, 2)
  while song.blocks and free > 0 and song:take(block) do
    source:queue(block) -- which copies it
    prepared, free = prepared + BLOCK, free - 1
  end
  if song.blocks then Sound.spent = Sound.spent + love.timer.getTime() - now end
  -- a new tune is made as far ahead as it goes at once: a place is often loaded right after that
  local left = song.blocks and 0 or seen and due((BLOCKS - free) * BLOCK + made, now - seen) or BLOCK * BLOCKS
  seen = now
  while left > 0 and free > 0 and (not song.done or made > 0) do
    render(song, block, made, PART)
    made, left = made + PART, left - PART
    if made == BLOCK then
      source:queue(block)
      made, prepared, free = 0, prepared + BLOCK, free - 1
    end
  end
  if not source:isPlaying() and source:getFreeBufferCount() < BLOCKS then source:play() end
end

-- Samples from one block to another place, quickly where the memory itself can be reached
local function copy(to, at, from)
  if ffi and to.getFFIPointer then
    ffi.copy(ffi.cast("int16_t*", to:getFFIPointer()) + 2 * at, from:getFFIPointer(), BLOCK * 4)
    return
  end
  for k = 0, BLOCK - 1 do
    for c = 1, 2 do
      to:setSample(at + k, c, from:getSample(k, c))
    end
  end
end

-- Hands the blocks that are ready to the source of the job, and keeps that going
local function feed(j)
  if not j.wanted or not j.source then return end
  while j.sent < j.whole and j.source:getFreeBufferCount() > 0 do
    j.sent = j.sent + 1
    j.source:queue(j.parts[j.sent])
  end
  if not j.source:isPlaying() then
    if j.sent == j.whole and j.over and j.source:getFreeBufferCount() == BLOCKS then
      j.wanted = false -- heard to its end
    elseif j.source:getFreeBufferCount() < BLOCKS then
      j.source:play()
    end
  end
end

-- What a job leaves goes at once; sources copy what they are handed
local function forget(n, j)
  for _, data in pairs(j.parts) do
    data:release()
  end
  if j.source then j.source:release() end
  jobs[n] = nil
end

-- The next samples of effect n, at least `count`. At the end it becomes one sound that is kept; what is heard of it at
-- that moment goes on from its blocks.
local function make(n, j, count)
  local start = love.timer.getTime()
  while j.song.blocks and not j.over and j.song:ready() > 0 do
    local data = love.sound.newSoundData(BLOCK, Synth.RATE, 16, 2)
    j.song:take(data)
    j.whole = j.whole + 1
    j.parts[j.whole], j.over = data, j.song.done
  end
  if j.song.blocks then
    count, Sound.spent = 0, Sound.spent + love.timer.getTime() - start
  end
  while count > 0 and not j.over do
    if j.made == 0 then j.parts[j.whole + 1] = love.sound.newSoundData(BLOCK, Synth.RATE, 16, 2) end
    render(j.song, j.parts[j.whole + 1], j.made, PART)
    j.made, count = j.made + PART, count - PART
    if j.made == BLOCK then
      j.whole, j.made = j.whole + 1, 0
      j.over = j.song.done or j.whole * BLOCK >= LONGEST * Synth.RATE
    end
  end
  if not j.over or effects[n] ~= nil then return end
  close(j.song)
  local all = love.sound.newSoundData(j.whole * BLOCK, Synth.RATE, 16, 2)
  for i = 1, j.whole do
    copy(all, (i - 1) * BLOCK, j.parts[i])
  end
  lengths[n] = j.whole * BLOCK / Synth.RATE
  local ok, made = pcall(love.audio.newSource, all)
  all:release() -- the source has a copy; Lua does not know how large it is, and would keep it for long
  effects[n] = ok and made or false
  order[#order + 1] = n
  if #order > 40 then
    local old = table.remove(order, 1)
    if effects[old] then effects[old]:release() end -- one that is heard goes on to its end
    effects[old] = nil
  end
end

-- Begins to make effect n, unless it is there or being made
local function begin(a, n)
  if effects[n] ~= nil or jobs[n] then return end
  local def = a.effect(n)
  if not def then
    effects[n] = false
    return
  end
  local ok, s = pcall(love.audio.newQueueableSource, Synth.RATE, 16, 2, BLOCKS)
  local song = open(a, def, math.ceil(LONGEST * Synth.RATE / BLOCK))
  jobs[n] = { song = song, parts = {}, whole = 0, made = 0, sent = 0, source = ok and s or nil }
end

function halt(n)
  local j = jobs[n]
  if j then
    j.wanted = false
    if j.source then j.source:stop() end
  end
  if effects[n] then effects[n]:stop() end
end

-- Keeps the music and new effects going; call it every frame.
local before -- when it was called last
function Sound.update()
  music()
  local now = love.timer and next(jobs) and love.timer.getTime() or nil
  local passed = now and before and now - before or 0
  before = now
  for n, j in pairs(jobs) do
    -- twice as fast as it is heard, but after a long picture not all of it at once
    make(n, j, math.max(2 * PART, math.ceil(2 * math.min(passed, 1 / 15) * Synth.RATE)))
    feed(j)
    if j.over and not j.wanted then forget(n, j) end
  end
end

-- Each effect belongs to one of three players, which can do so many at once: the least important and oldest one ends.
-- false: all others are more important
local function room(a, n, def)
  local list, count, victim = {}, 0, nil
  for _, p in ipairs(playing) do
    local s, j = effects[p[1]], jobs[p[1]]
    if p[1] ~= n and (j and j.wanted or s and s:isPlaying()) then
      list[#list + 1] = p
      if p[2] == def.player then
        count = count + 1
        if not victim or p[3] < victim[3] then victim = p end
      end
    end
  end
  playing = list
  if a.limit and victim and count >= a.limit(def.player) then
    if def.priority < victim[3] then return false end
    halt(victim[1])
  end
  list[#list + 1] = { n, def.player, def.priority }
  return true
end

-- n: number of the effect, nil: stop the last one.
function Sound.effect(n)
  if not n then
    if last then halt(last) end
    return
  end
  began[n] = love.timer.getTime()
  local a = Settings.effects > 0 and archive()
  if not a then return end
  local def = a.effect(n)
  if def and def.player and not room(a, n, def) then return end
  begin(a, n)
  halt(n)
  local s, j = effects[n], jobs[n]
  if s then
    s:setVolume(Settings.effects)
    s:play()
  elseif j and j.source then
    j.wanted, j.sent = true, 0
    j.source:setVolume(Settings.effects)
    make(n, j, FIRST * BLOCK - j.whole * BLOCK - j.made)
    feed(j)
  else
    return
  end
  last = n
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

-- Seconds until effect n is over: scripts wait for that, also when nobody hears it. true after it: not known yet, ask
-- again in the next picture.
function Sound.left(n)
  local a = began[n] and archive()
  if not a then return 0 end
  begin(a, n)
  local left = (lengths[n] or 0) - (love.timer.getTime() - began[n])
  if effects[n] == nil then return math.max(left, BLOCK / Synth.RATE), true end
  return math.max(0, left)
end

-- Is effect n heard now?
function Sound.heard(n)
  local s, j = effects[n], jobs[n]
  return j and j.wanted or s and s:isPlaying() or false
end

-- Effect n stops, if it is still heard
function Sound.stop(n)
  halt(n)
  began[n] = nil
end

-- For src/perf.lua. tune, time (seconds heard of it), ahead (seconds made in advance) and voices only while music plays;
-- effects, bytes: those that are decoded; playing: everything that is heard now
function Sound.stats()
  local out = { effects = 0, bytes = 0, playing = on and love.audio.getActiveSourceCount() or 0 }
  for n, s in pairs(effects) do
    if s then
      out.effects = out.effects + 1
      out.bytes = out.bytes + lengths[n] * Synth.RATE * 4
    end
  end
  if source and song and source:isPlaying() then
    out.tune, out.voices = tune, song.blocks and song:count() or #song.voices
    out.ahead = (BLOCKS - source:getFreeBufferCount()) * BLOCK / Synth.RATE
    out.time = math.max(0, prepared / Synth.RATE - out.ahead)
  end
  return out
end

return Sound
