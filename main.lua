-- Digimon World DS engine prototype (LÖVE 12.0 baseline).
-- Engine code is in src/, game content and rules are in data/, game assets come from the player's ROM.
if not bit then -- LÖVE without LuaJIT: the browser
  bit = require("src.bit")
  package.loaded.bit = bit
end
local clock = os.clock
local began, ready = clock() -- for the log: when this began, and when love.load was done
local Code = require("src.code")
Code.install()
local Engine = require("src.engine")
Engine.begin() -- may hand over to a newer program and not come back
local Web = require("src.web")
local Batch = require("src.core.batch")
local Cdraw = require("src.core.cdraw")
local View = require("src.core.view")
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Fonts = require("src.fonts")
local Settings = require("src.settings")
local Sound = require("src.sound")
local Speed = require("src.speed")
local Power = require("src.power")
local Pace = require("src.pace")
local Perf = require("src.perf")
local Cores = require("src.cores")
local Slow = require("src.slow")
local Disk = require("src.diskcache")
local Writer = require("src.writer")
local Rest = require("src.rest")
local Log = require("src.log")
local Cache = require("src.cache")
local Memory = require("src.memory")
local Fold = require("src.fold")
local Labels = require("src.core.labels")
local Stills = require("src.core.stills")
local Report = require("src.report")
local List = require("src.ui.list")
local Skin = require("src.ui.skin")

-- --steady=seed=1,presses=200: plays by itself, the same way every time (tests/steady.lua, used by tests/shots.py)
for _, a in ipairs(arg or {}) do
  if a:match("^%-%-steady") then require("tests.steady").install(a:match("=(.*)")) end
  if a:match("^%-%-fuzz") then require("tests.fuzz").install(a:match("=(.*)")) end -- by tests/fuzz.py
  if a:match("^%-%-story") then require("tests.story").install(a:match("=(.*)")) end -- plays the story
end

local auto -- test autopilot: --auto=right,right,primary  --shot=file.png@2.5 (repeatable)

local function parseArgs(args)
  local o = { shots = {} }
  for _, a in ipairs(args or {}) do
    if a == "--demo" then
      o.demo = true
    elseif a == "--battle" then
      o.battle = true
    elseif a == "--fresh" then
      o.fresh = true
    elseif a == "--touch" then
      Input.onPhone() -- show the screens as on a phone
    elseif a:match("^%-%-pad=") then
      -- with the buttons of this controller: xbox, ps5, switch, vita, ... (src/core/pads.lua)
      Input.use("pad", { getName = function() return a:sub(7) end })
    elseif a == "--quick" then
      o.quick = true -- new game after the opening, with a test party
    elseif a:match("^%-%-rom=") then
      o.rom = a:sub(7)
    elseif a:match("^%-%-game=") then
      o.game = a:sub(8) -- dwds, dawn or dusk: start it from the library
    elseif a:match("^%-%-auto=") then
      o.auto = a:sub(8)
    elseif a:match("^%-%-fast=") then
      o.fast = tonumber(a:sub(8)) -- game time per real time, for tests
    elseif a:match("^%-%-fight=") then
      o.fight = a:sub(9) -- five species ids, 0 = empty, @ the battle picture: a fixed battle
    elseif a:match("^%-%-level=") then
      o.level = tonumber(a:sub(9)) -- of the test party
    elseif a:match("^%-%-map=") then
      local m, t = a:sub(7):match("^(%d+):?(%d*)$")
      o.map = { tonumber(m), tonumber(t) or 0 }
    elseif a:match("^%-%-shot=") then
      local f, t = a:sub(8):match("^(.-)@([%d%.]+)$")
      o.shots[#o.shots + 1] = { file = f, t = tonumber(t) }
    elseif a:match("^%-%-quit=") then
      o.quit = tonumber(a:sub(8))
    elseif a:match("^%-%-seed=") then
      love.math.setRandomSeed(tonumber(a:sub(8)))
    elseif a:match("^%-%-size=") then
      local w, h = a:sub(8):match("(%d+)x(%d+)")
      o.size = { tonumber(w), tonumber(h) }
    elseif a:match("%.nds$") then
      o.rom = a
    end
  end
  return o
end

-- Hands what the player does to the scene on top
local function listen()
  Input.onPressed = function(a, isRepeat)
    Log.press(a)
    if a == "fullscreen" then
      if love._os == "Vita" then return end
      require("src.settings").set("fullscreen", not love.window.getFullscreen())
      return
    end
    if a == "perf" then return Settings.cycle(Settings.item("perf")) end
    if Speed.actions[a] then return Speed.act(a) end
    -- menus and talk answer with a sound; walking about and what does nothing do not: quiet(...) of a scene
    local top = Scenes.top()
    if not (top and top.quiet and top:quiet(a, isRepeat)) then
      if a == "primary" then
        if not isRepeat then Sound.press("ok") end
      elseif a == "secondary" then
        if not isRepeat then Sound.press("back") end
      elseif a == "up" or a == "down" or a == "left" or a == "right" then
        Sound.press("move")
      end
    end
    Scenes.call("pressed", a, isRepeat)
    Sound.release()
  end
  Input.onTyped = function(text) Scenes.call("typed", text) end
  Input.onPointer = function(x, y)
    Log.press(("tap%d:%d"):format(x, y)) -- as --auto takes it
    if Skin.closes(x, y) then
      Input.emit("secondary")
    else
      Scenes.call("pointer", x, y)
    end
  end
  Input.onGrab = function(x, y) return Scenes.call("grabs", x, y) end
  local left = 0 -- px of a drag that did not make a step yet
  Input.onDrag = function(kind, x, y, dy)
    if List.drag(kind, x, y, dy) then return end
    local top = Scenes.top()
    if top and top.dragged and top:dragged(kind, x, y, dy) ~= false then return end -- false: not for the scene
    if Input.padVisible and Input.padShown then return end
    left = kind == "move" and left + dy or 0
    while math.abs(left) >= 24 do
      Input.emit(left < 0 and "down" or "up", true)
      left = left + (left < 0 and 24 or -24)
    end
  end
end

function love.load(args)
  love.graphics.setDefaultFilter("nearest", "nearest")
  Log.start(Report.about())
  Scenes.changed = function()
    local names = {}
    for i, s in ipairs(Scenes.stack) do
      names[i] = Report.sceneName(s)
    end
    Log.info("scene", "%s", table.concat(names, " > "))
  end
  local o = parseArgs(args)
  if o.size then love.window.setMode(o.size[1], o.size[2], { resizable = true }) end
  Input.load()
  local os = love.system.getOS()
  if os == "Android" or os == "iOS" then Input.onPhone() end
  Settings.load()
  View.sharp, View.touch = Settings.font == "modern", Input.touchMode -- so that the right fonts are made at once
  Cdraw.choose(Settings.started)
  if Cdraw.there then Log.info("drawing", "in C++: %s", Cdraw.names()) end
  Batch.grouped = Settings.started.grouped
  Batch.install()
  require("src.ui.paint").install()
  require("src.core.measure").install(love.graphics.getFont())
  Slow.install()
  View.resize()
  Fonts.refresh()
  listen()
  if o.auto or #o.shots > 0 or o.quit then
    auto = { t = 0, steps = {}, shots = o.shots, quit = o.quit, next = 0.8 }
    for s in (o.auto or ""):gmatch("[^,]+") do
      auto.steps[#auto.steps + 1] = s
    end
  end
  App.opts = o
  if not auto then Sound.start() end -- scripted runs are silent
  Scenes.switch(require("src.scenes.title").new(o))
  ready = clock()
end

local function runAuto(dt)
  auto.t = auto.t + dt
  if #auto.steps > 0 and auto.t >= auto.next then
    local s = table.remove(auto.steps, 1)
    local wait = tonumber(s:match("^wait(%d+%.?%d*)$"))
    local tx, ty = s:match("^tap(%d+):(%d+)$") -- a click there, in px of the view
    if wait then
      auto.next = auto.t + wait
    elseif tx then
      Scenes.call("pointer", tonumber(tx), tonumber(ty))
      auto.next = auto.t + 0.35
    else
      Input.emit(s == "ok" and "primary" or s == "back" and "secondary" or s)
      auto.next = auto.t + 0.35
    end
  end
  for i = #auto.shots, 1, -1 do
    local sh = auto.shots[i]
    if auto.t >= sh.t then
      love.graphics.captureScreenshot(sh.file)
      table.remove(auto.shots, i)
    end
  end
  if auto.quit and auto.t >= auto.quit then love.event.quit() end
end

local prepare

local passed = 0 -- s of the game since the last picture
local function step()
  Scenes.update(passed)
  if App.state then App.state.time = (App.state.time or 0) + passed end -- play time in seconds
end

function love.update(dt)
  local limit = Power.limit(Settings.fps)
  if not auto then Pace.wait(limit) end
  Cores.update(limit, dt)
  Perf.begin()
  Slow.begin()
  Cache.tick()
  Memory.update()
  Fold.update()
  Disk.update()
  Writer.update()
  Code.update()
  Engine.update(dt)
  local first = Scenes.stack[1]
  Power.update(dt, Input.held(), first ~= nil and first.events ~= nil and first.events.busy)
  dt = math.min(dt, 1 / 15) -- more than a picture takes at the lowest limit
  passed = dt
  for _ = 1, App.opts.fast or 1 do -- --fast also speeds up the script of a test
    if auto then runAuto(dt) end
    Input.update(dt)
    Web.update(dt)
    Log.update(dt)
    Sound.update()
    Speed.run(step, love.timer.getTime, 1 / 40)
  end
  Perf.lap("update")
  Slow.lap("rules")
  if love.graphics.isActive() then prepare() end
  Perf.lap("draw")
  Slow.lap("drawing")
end

-- At the very top, where no screen has anything of its own. With a controller a battle also shows the button for it,
-- even while it is off.
local function drawSpeed()
  local top, on = Scenes.top(), Speed.now > 1
  local sign = Input.device == "pad" and top and top.hasFast and top:hasFast() and Input.hint("fast")
  if not on and not sign then return end
  local lg, w, h = love.graphics, 38, 11
  local room = 0 -- of the sign
  if sign then
    room = App.fonts.small:getWidth(sign) + 3
    w, h = room + (on and 38 or 22), 15
  end
  local x = top and top.fastSign and top:fastSign(w) or math.floor((View.w - w) / 2)
  if on then
    lg.setColor(0.95, 0.6, 0.15, 0.95)
  else
    lg.setColor(0.05, 0.06, 0.1, 0.75)
  end
  lg.rectangle("fill", x, 0, w, h, 3, 3)
  if on then
    lg.setColor(0.05, 0.06, 0.1)
  else
    lg.setColor(1, 1, 1)
  end
  if sign then
    lg.setFont(App.fonts.small)
    lg.print(sign, x + 3, math.floor((h - App.fonts.small:getHeight()) / 2))
  end
  lg.setFont(App.fonts.tiny)
  local text = on and ">> " .. Speed.now .. "x" or ">>"
  lg.printf(text, x + room, math.floor((h - App.fonts.tiny:getHeight()) / 2), w - room, "center")
  lg.setColor(1, 1, 1)
end

local function picture()
  View.begin()
  Scenes.draw()
  drawSpeed()
  View.leave()
end

-- Draws all canvases of the next picture. At the end of love.update, because LÖVE begins the window before love.draw:
-- going from there to a canvas and back would cost a round for nothing on chips that draw in tiles.
function prepare()
  View.setSharp(Settings.font == "modern")
  View.setTouch(Input.touchMode)
  View.fit(Scenes.view())
  Cdraw.scale(View.density())
  Fonts.refresh()
  Input.begin()
  List.begin()
  Skin.close = nil
  Scenes.prepare()
  Labels.prepare()
  Stills.prepare()
  if not View.direct then picture() end
end

-- What the start took, for the log. On the Vita the clock begins with the app.
local function started()
  local t, now, out = LOADER and LOADER.times or {}, clock(), {}
  for i, at in ipairs({ t[1] or began, t[2] or began, began, ready, now }) do
    out[i] = at
  end
  Log.info(
    "start",
    "%.1f s: engine %.1f, looking for the newest version %.1f, reading the game %.1f, getting ready %.1f, first picture %.1f",
    out[5],
    out[1],
    out[2] - out[1],
    out[3] - out[2],
    out[4] - out[3],
    out[5] - out[4]
  )
  if LOADER and LOADER.about then Log.info("start", "%s", LOADER.about) end
  started = nil
end

function love.draw()
  if View.direct then picture() end
  View.finish()
  Perf.lap("draw")
  Slow.lap("drawing")
  Perf.draw()
  if started then started() end
  Perf.lap("overlay")
end

function love.resize() View.resize() end
function love.keypressed(key, scancode, isrepeat) Input.keypressed(scancode, isrepeat, key) end
function love.textinput(text) Input.textinput(text) end
function love.keyreleased(_, scancode) Input.keyreleased(scancode) end
function love.gamepadpressed(js, b) Input.gamepadpressed(js, b) end
function love.gamepadreleased(js, b) Input.gamepadreleased(js, b) end
function love.gamepadaxis(js, axis, v) Input.gamepadaxis(js, axis, v) end
function love.joystickadded(js) Input.joystickadded(js) end
function love.joystickremoved(js) Input.joystickremoved(js) end
-- Out of sight, or behind another app
local function seen(on)
  Perf.pause()
  Slow.skip()
  if not on then
    Input.releaseAll()
    Log.flush()
    Disk.flush()
  end
  Rest[on and "show" or "hide"]()
end
love.focus, love.visible = seen, seen
function love.quit()
  Perf.pause()
  Log.info("game", "closed")
  Log.flush()
  Disk.flush()
  Writer.stop()
  Disk.stop()
  return false
end
function love.mousepressed(x, y, b, istouch)
  if not istouch and b == 1 then Input.mousepressed(x, y) end
end
function love.mousemoved(x, y, _, _, istouch)
  if not istouch then Input.mousemoved(x, y) end
end
function love.mousereleased(x, y, b, istouch)
  if not istouch and b == 1 then Input.mousereleased(x, y) end
end

function love.wheelmoved(_, y) Scenes.call("wheel", y) end
function love.touchpressed(id, x, y) Input.touch(id, x, y, "pressed") end
function love.touchmoved(id, x, y) Input.touch(id, x, y, "moved") end
function love.touchreleased(id, x, y) Input.touch(id, x, y, "released") end
function love.filedropped(file) Scenes.call("filedropped", file) end

-- In scripted runs, print errors and exit instead of waiting on an error screen (src/crash.lua).
local defaultHandler = love.errorhandler or love.errhand
function love.errorhandler(msg)
  Batch.drop()
  local trace = debug.traceback("", 2)
  if auto then
    print("ERROR: " .. tostring(msg) .. "\n" .. trace)
    return function() return 1 end
  end
  -- anything may be broken now, also what is used here
  local ok, state = pcall(Report.state)
  pcall(Log.crash, msg, trace, ok and state or nil)
  pcall(Writer.stop)
  pcall(Disk.stop)
  local _, kept = pcall(Rest.crash)
  local fine, screen = pcall(require("src.crash").show, tostring(msg) .. "\n" .. trace, kept == true)
  if fine then return screen end
  pcall(Log.warn, "crash", "%s", tostring(screen))
  return defaultHandler(msg)
end
