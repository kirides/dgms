-- The Android app: LÖVE and this loader. It asks a server for a newer version of the game (index.json, made by
-- tools/release.py), stores its zip in the save folder and starts the newest one that works. Without a connection it
-- starts the one that is there. The conf.lua of the game is not used here; what it sets for Android has to be in the
-- conf.lua of the loader, too.
local V = require("loader.versions")
local state, phase, since, note, best, fields = V.load(), "check", 0, nil, nil, {}
local typed -- the address while it is edited
-- s: how long to wait for the server; the same without a version to start instead; how long a version has to run to
-- count as good
local WAIT, PATIENCE, RUNS = 4, 25, 5
local lg = love.graphics

local WORDS = {
  en = {
    check = "Looking for a new version",
    loading = "Loading version %s",
    offline = "No connection to %s",
    none = "The server has no version for this app.",
    newapp = "The newest version needs a newer app.",
    broken = "The download was damaged.",
    error = "The server answered: %s",
    noaddress = "Which server has the game?",
    start = "Start",
    again = "Check again",
    address = "Server address",
    ok = "Save",
    paste = "Paste",
    cancel = "Cancel",
    tap = "Tap for settings",
    wrong = "This is not an address.",
  },
  de = {
    check = "Suche nach einer neuen Version",
    loading = "Version %s wird geladen",
    offline = "Keine Verbindung zu %s",
    none = "Der Server hat keine Version für diese App.",
    newapp = "Die neueste Version braucht eine neuere App.",
    broken = "Der Download war beschädigt.",
    error = "Der Server antwortet: %s",
    noaddress = "Welcher Server hat das Spiel?",
    start = "Starten",
    again = "Erneut suchen",
    address = "Serveradresse",
    ok = "Speichern",
    paste = "Einfügen",
    cancel = "Abbrechen",
    tap = "Tippen für Einstellungen",
    wrong = "Das ist keine Adresse.",
  },
}
local T = WORDS.en

local function address()
  local ok, given = pcall(require, "loader.address") -- written into the app by tools/android/wrapper.py --server
  return state.address or ok and type(given) == "string" and V.address(given) or nil
end

local function offline() return T.offline:format((V.login(address() or ""))) end
local function menu(text)
  phase, note = "menu", text
end

local function check()
  best = V.choose(state)
  local from = address()
  if not from then return menu(T.noaddress) end
  phase, since, note = "check", 0, T.check
  love.thread.getChannel("loader"):clear()
  local have = V.installed()[1] or 0
  love.thread.newThread("loader/worker.lua"):start(from, have, state.bad)
end

-- From here on the game has the screen.
local function start(code)
  local zip = V.zip(code)
  V.starting(state, code)
  if love.keyboard.hasTextInput() then love.keyboard.setTextInput(false) end
  assert(love.filesystem.mount(zip, "_game"), "the file of the game cannot be read")
  local source = assert(love.filesystem.read("_game/main.lua"))
  love.filesystem.unmount(zip)
  assert(love.filesystem.mount(zip, "", true)) -- behind the save folder, as in a normal start
  for _, name in ipairs({ "update", "draw", "keypressed", "textinput", "mousepressed", "touchpressed", "load" }) do
    love[name] = nil
  end
  lg.reset()
  local good = false
  local function guard()
    local handler = love.errorhandler
    love.errorhandler = function(msg)
      if not good and V.failed(state, code) then
        print("version " .. code .. " does not run, going back: " .. tostring(msg) .. "\n" .. debug.traceback())
        return function() return "restart" end
      end
      return handler(msg)
    end
  end
  guard()
  local mine = love.errorhandler
  assert(loadstring(source, "@main.lua"))()
  if love.errorhandler ~= mine then guard() end
  if love.load then love.load({}, {}) end
  local update, ran = love.update, 0
  love.update = function(dt)
    ran = ran + math.min(dt, 0.1)
    if ran >= RUNS then
      good = true
      V.works(state, code)
      love.update = update
    end
    if update then return update(dt) end
  end
  love.timer.step()
end

local function heard(m)
  if m[1] == "loading" then
    phase, note = "load", T.loading:format(m[2])
    return
  end
  if m[1] == "stored" then best = V.choose(state) end
  if best and phase ~= "menu" and phase ~= "address" then return start(best) end
  if m[1] == "stored" then
    note = nil
  elseif m[1] == "none" then
    note = not best and T.none or nil
  elseif m[1] == "newapp" then
    note = T.newapp
  elseif m[2] == "offline" then
    note = offline()
  elseif m[2] == "checksum" then
    note = T.broken
  else
    note = T.error:format(m[2])
  end
  if phase ~= "address" then phase = "menu" end
end

function love.load()
  for _, l in ipairs(love.system.getPreferredLocales and love.system.getPreferredLocales() or {}) do
    local words = WORDS[l:sub(1, 2)]
    if words then
      T = words
      break
    end
  end
  check()
end

function love.update(dt)
  since = since + math.min(dt, 0.1)
  local m = love.thread.getChannel("loader"):pop()
  if m then return heard(m) end
  if phase == "check" and best and since > WAIT then
    start(best) -- what the thread still loads is there next time
  elseif phase == "check" and since > PATIENCE then
    menu(offline())
  end
end

-- Screen ----------------------------------------------------------------------
-- In units: the screen is 360 high.
local fonts, unit = {}, 1
local function font(size)
  local px = math.max(8, math.floor(size * unit + 0.5))
  fonts[px] = fonts[px] or lg.newFont(px)
  return fonts[px]
end

local function edit(on)
  phase, typed = on and "address" or "menu", on and (address() or "https://") or nil
  love.keyboard.setKeyRepeat(on)
  love.keyboard.setTextInput(on)
end

local function button(text, x, y, w, act, main)
  fields[#fields + 1] = { x = x, y = y, w = w, h = 48, act = act }
  if main then
    lg.setColor(1, 0.56, 0.16)
  else
    lg.setColor(0.13, 0.2, 0.29)
  end
  lg.rectangle("fill", x * unit, y * unit, w * unit, 48 * unit, 8 * unit, 8 * unit)
  if main then
    lg.setColor(0.04, 0.08, 0.13)
  else
    lg.setColor(0.91, 0.93, 0.96)
  end
  lg.setFont(font(16))
  lg.printf(text, x * unit, (y + 14) * unit, w * unit, "center")
end

local function save()
  local new = V.address(typed)
  if not new then
    note = T.wrong
    return
  end
  state.address = new
  V.save(state)
  edit(false)
  check()
end

function love.draw()
  local X, Y, W, H = love.window.getSafeArea()
  if W <= 0 then
    X, Y, W, H = 0, 0, lg.getDimensions()
  end
  lg.clear(0.043, 0.078, 0.125)
  lg.push()
  lg.translate(X, Y)
  unit = H / 360
  local w, mid = W / unit, W / unit / 2
  fields = {}
  if phase == "address" then -- at the top, the keyboard covers the rest
    lg.setFont(font(14))
    lg.setColor(0.6, 0.68, 0.78)
    lg.print(T.address, 24 * unit, 12 * unit)
    lg.setColor(0.09, 0.14, 0.21)
    lg.rectangle("fill", 24 * unit, 34 * unit, (w - 48) * unit, 40 * unit, 6 * unit, 6 * unit)
    lg.setFont(font(15))
    lg.setColor(1, 1, 1)
    local shown = typed .. "|"
    local over = lg.getFont():getWidth(shown) - (w - 68) * unit
    lg.setScissor(X + 30 * unit, Y + 34 * unit, (w - 60) * unit, 40 * unit)
    lg.print(shown, 34 * unit - math.max(0, over), 45 * unit)
    lg.setScissor()
    local b = (w - 72) / 3
    button(T.ok, 24, 84, b, save, true)
    button(T.paste, 36 + b, 84, b, function()
      local s = love.system.getClipboardText()
      if s and s ~= "" then typed = s:gsub("%c", "") end
    end)
    button(T.cancel, 48 + 2 * b, 84, b, function() edit(false) end)
    if note == T.wrong then
      lg.setFont(font(14))
      lg.setColor(1, 0.7, 0.4)
      lg.print(note, 24 * unit, 140 * unit)
    end
  else
    lg.setFont(font(34))
    lg.setColor(1, 0.56, 0.16)
    lg.printf("Digital World", 0, 50 * unit, W, "center")
    if note then
      lg.setFont(font(16))
      lg.setColor(0.91, 0.93, 0.96)
      lg.printf(note, 24 * unit, 118 * unit, (w - 48) * unit, "center")
    end
    if phase == "menu" then
      local y = 170
      if best then
        button(T.start, mid - 130, y, 260, function() start(best) end, true)
        y = y + 58
      end
      if address() then
        button(T.again, mid - 130, y, 260, check)
        y = y + 58
      end
      button(T.address, mid - 130, y, 260, function() edit(true) end)
    else
      for i = 0, 2 do
        lg.setColor(1, 0.56, 0.16, 0.3 + 0.7 * math.max(0, math.sin(since * 5 - i)))
        lg.circle("fill", (mid - 20 + i * 20) * unit, 170 * unit, 5 * unit)
      end
      lg.setFont(font(13))
      lg.setColor(0.6, 0.68, 0.78)
      lg.printf(T.tap, 0, 318 * unit, W, "center")
      fields[1] = { x = 0, y = 0, w = w, h = 360, act = function() menu(nil) end }
    end
  end
  lg.pop()
end

function love.mousepressed(x, y) -- the first finger counts as the mouse, too
  local X, Y = love.window.getSafeArea()
  x, y = (x - X) / unit, (y - Y) / unit
  for _, f in ipairs(fields) do
    if x >= f.x and x < f.x + f.w and y >= f.y and y < f.y + f.h then return f.act() end
  end
end

function love.textinput(text)
  if typed then typed = typed .. text end
end

function love.keypressed(key)
  if typed then
    if key == "backspace" then
      typed = typed:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
    elseif key == "return" or key == "kpenter" then
      save()
    elseif key == "escape" or key == "appback" or key == "acback" then
      edit(false)
    end
  elseif key == "appback" or key == "acback" or key == "escape" then
    love.event.quit()
  elseif phase == "menu" and best and (key == "return" or key == "space") then
    start(best)
  end
end

function love.gamepadpressed(_, b)
  if phase == "menu" and best and b == "a" then start(best) end
end
