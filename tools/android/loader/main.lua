-- The app on Android, on the PS Vita and on a PC: LÖVE and this loader. It asks the update channel (src/channel.lua: GitHub, a web server
-- or a folder) for a newer version of the game (index.json, made by tools/release.py), stores its zip in the save folder and starts the newest one that works. Without a connection it
-- starts the one that is there. The player can also choose a version, which then stays. The apps of the Vita and the PC bring the version
-- of the day they were made. The conf.lua of the game is not used here; what it sets for Android has to be in the
-- conf.lua of the loader, too.
local began = os.clock()
local V = require("loader.versions")
local Channel, Edit = require("loader.channel"), require("loader.textedit")
local state, phase, since, note, best, fields = V.load(), "check", 0, nil, nil, {}
local typed -- the channel while it is edited (loader/textedit.lua)
local field, dragging -- where it is drawn, for clicks: { x, y, w, h, begin of the text }
local args, texting = {}, false -- of love.load; whether letters could be typed at the start
local offers -- what the server has, once it has answered
local heardOn -- the channel of the last question
local alone -- no network: nothing to wait for
local wanted -- the version the player chose, while it is fetched
local page, focus, buttons = 1, 1, love._os == "Vita" -- of the list; the field in focus; buttons: played with them
-- s: how long to wait for the server; the same without a version to start instead; how long a version has to run to
-- count as good
local WAIT, PATIENCE, RUNS = 4, 40, 5
if love._os == "Vita" then WAIT = 1 end -- long enough to press a button; the server is heard while the game runs
local lg = love.graphics

local WORDS = {
  en = {
    check = "Looking for a new version",
    loading = "Loading version %s",
    offline = "No connection to %s",
    noname = "Its address was not found. Is the device connected to the internet?",
    clock = "Its certificate is not valid at the time of this device: %s. Please check date and time.",
    unsafe = "The secure connection failed: %s",
    slow = "It did not answer in time.",
    refused = "It cannot be reached.",
    next = "Version %s has been loaded. It starts the next time.",
    none = "The server has no version for this app.",
    newapp = "The newest version needs a newer app.",
    broken = "The download was damaged.",
    skipped = "Version %s did not run on this device, so it is left out. Choose it in the settings at the start to try it again.",
    error = "The server answered: %s",
    nofile = "Can't read %s",
    start = "Start",
    again = "Check again",
    address = "Update channel",
    about = "A GitHub repository, a web server (https://...) or a folder on this device",
    copy = "Copy",
    all = "Select all",
    default = "Default",
    ok = "Save",
    paste = "Paste",
    cancel = "Cancel",
    tap = "Tap for settings",
    press = "Any button for settings",
    versions = "Choose a version",
    newest = "Always the newest",
    current = "chosen",
    here = "on this device",
    failed = "did not run",
    older = "Older",
    newer = "Newer",
    back = "Back",
    careful = "An older version may not understand saves of a newer one.",
    offlist = "The server has not answered: only what is on this device.",
    wrong = "This is not an address.",
  },
  de = {
    check = "Suche nach einer neuen Version",
    loading = "Version %s wird geladen",
    offline = "Keine Verbindung zu %s",
    noname = "Die Adresse wurde nicht gefunden. Ist das Gerät mit dem Internet verbunden?",
    clock = "Das Zertifikat gilt nicht zur Uhrzeit dieses Geräts: %s. Bitte Datum und Uhrzeit prüfen.",
    unsafe = "Die sichere Verbindung ist fehlgeschlagen: %s",
    slow = "Der Server hat nicht rechtzeitig geantwortet.",
    refused = "Der Server ist nicht erreichbar.",
    next = "Version %s ist geladen. Sie startet beim nächsten Mal.",
    none = "Der Server hat keine Version für diese App.",
    newapp = "Die neueste Version braucht eine neuere App.",
    broken = "Der Download war beschädigt.",
    skipped = "Version %s lief auf diesem Gerät nicht und wird ausgelassen. In den Einstellungen beim Start lässt sie sich erneut wählen.",
    error = "Der Server antwortet: %s",
    nofile = "%s ist nicht lesbar",
    start = "Starten",
    again = "Erneut suchen",
    address = "Update-Kanal",
    about = "Ein GitHub-Repository, ein Webserver (https://...) oder ein Ordner auf diesem Gerät",
    copy = "Kopieren",
    all = "Alles",
    default = "Standard",
    ok = "Speichern",
    paste = "Einfügen",
    cancel = "Abbrechen",
    tap = "Tippen für Einstellungen",
    press = "Beliebige Taste für Einstellungen",
    versions = "Version wählen",
    newest = "Immer die neueste",
    current = "gewählt",
    here = "auf dem Gerät",
    failed = "lief nicht",
    older = "Ältere",
    newer = "Neuere",
    back = "Zurück",
    careful = "Eine ältere Version versteht Spielstände einer neueren vielleicht nicht.",
    offlist = "Der Server hat nicht geantwortet: nur was auf dem Gerät ist.",
    wrong = "Das ist keine Adresse.",
  },
}
local T = WORDS.en

local function address() return V.address(V.channel(state)) or V.address(Channel.DEFAULT) end
local function offline(text)
  local line, why = T.offline:format((V.login(address()))), V.why(text or "", T)
  return why and line .. "\n" .. why or line
end

-- What an answer of loader/worker.lua means for the player; nil: nothing to tell. bad: something is wrong
local function meaning(m)
  if m[1] == "stored" then return T.next:format(V.name(m[2])), false end
  if m[1] == "newapp" then return T.newapp, false end
  if m[1] == "none" and state.bad[m[2]] and not state.pinned and m[2] > (V.installed()[1] or 0) then
    return T.skipped:format(m[3]), true
  end
  if m[1] ~= "error" then return nil end
  local gone = m[2]:match("^offline: ?(.*)$")
  if gone then return offline(gone), true end
  local path = m[2]:match("^nofile (.*)$")
  if path then return T.nofile:format(path), true end
  if m[2] == "checksum" then return T.broken, true end
  return T.error:format(m[2]), true
end

-- The same for the log. nil: nothing to say, or an error, which the game writes down itself
local function result(m)
  if m[1] == "none" then
    return ("newest version of the update channel: %s%s"):format(
      m[3] or "none",
      state.bad[m[2]] and ", which did not run here" or ""
    )
  end
  return m[1] == "newapp" and "the newest version needs a newer app"
    or m[1] == "loading" and "loading " .. m[2]
    or m[1] == "stored" and "loaded " .. V.name(m[2])
    or nil
end

local function menu(text)
  phase, note, focus = "menu", text, 1
end

-- want: see loader/worker.lua. A chosen version stays, so nothing newer is fetched then, only the list.
local function ask(from, want)
  local channel = love.thread.newChannel() -- a new one: what an earlier question still brings is not heard
  heardOn = channel
  love.thread.newThread("loader/worker.lua"):start(channel, from, V.installed()[1] or 0, want, state.bad) -- a table goes last:
  -- LÖVE 11 hands over a number after it as text
end

-- again: the player asks for it
local function check(again)
  wanted = nil
  local from = address()
  alone = not V.reachable(from)
  if alone then
    heardOn, best = nil, V.choose(state)
    phase, note = "check", nil
    if again or not best then menu(offline("")) end
    return
  end
  phase, note = "check", T.check
  if state.pinned then
    ask(from, false)
  else
    ask(from)
  end
  best, since = V.choose(state), 0 -- after the question: this takes a moment, too
end

-- From here on the game has the screen.
-- m: an answer the game is to show
local function start(code, m)
  local zip, behind = V.source(code)
  local from = address() -- not named in the log: it may hold a password
  V.starting(state, code)
  if love.keyboard.hasTextInput() ~= texting then love.keyboard.setTextInput(texting) end
  -- main.lua of the loader has the same name, so it is read from a folder of its own
  local function mount(folder, last)
    if type(zip) == "string" then return love.filesystem.mount(zip, folder, last) end
    return love.filesystem.mount(zip, code .. ".zip", folder, last)
  end
  assert(mount("_game", true), "the file of the game cannot be read")
  local source = assert(love.filesystem.read("_game/main.lua"))
  love.filesystem.unmount(zip)
  assert(mount("", behind))
  -- For the launcher of the game: what came of the question to the server, once. Returns text, bad
  LOADER = {
    times = { began, os.clock() }, -- for the log: when the loader began, and when the game did
    -- also for the log: why this version
    about = ("came with the app: %s, chosen by the player: %s, update channel: %s%s"):format(
      state.bundled and V.name(state.bundled) or "none",
      state.pinned and V.name(state.pinned) or "none",
      from == V.address(Channel.DEFAULT) and "GitHub" or Channel.isLocal(from) and "a folder" or "another server",
      alone and ", no network" or ""
    ),
    poll = function()
      local now = m or heardOn and heardOn:pop()
      m = nil
      if now then
        LOADER.result = result(now)
        return meaning(now)
      end
    end,
  }
  for _, name in ipairs({
    "update",
    "draw",
    "keypressed",
    "textinput",
    "mousepressed",
    "mousemoved",
    "gamepadpressed",
    "load",
  }) do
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
  if love.load then love.load(args, args) end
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

local function choose(code)
  state.pinned = code
  state.bad[code] = nil -- the player wants to see for themselves
  V.save(state)
  best = V.choose(state)
end

-- One of the list
local function pick(v)
  if v.here and V.intact(v.code) then
    choose(v.code)
    return start(v.code)
  end
  wanted, phase, note = v.code, "load", T.loading:format(v.name)
  ask(address(), v.code)
end

local function heard(m)
  if m[1] == "offers" then
    offers = m[2]
    if phase == "versions" then focus = 1 end -- the rows have moved
    return
  end
  if m[1] == "loading" then
    if phase == "check" then
      phase, note = "load", T.loading:format(m[2])
    end
    return
  end
  if m[1] == "stored" then
    if wanted == m[2] then
      choose(wanted)
    else
      best = V.choose(state)
    end
  elseif wanted then -- it did not come: not the time to start another one
    wanted = nil
    menu()
  end
  if best and (phase == "check" or phase == "load") then return start(best, m[1] ~= "stored" and m or nil) end
  if m[1] == "stored" then
    note = nil
  elseif m[1] == "none" then
    note = not best and T.none or meaning(m)
  else
    note = meaning(m)
  end
  if phase == "check" or phase == "load" then
    phase, focus = "menu", 1
  end
end

function love.load(given)
  args, texting = given or {}, love.keyboard.hasTextInput()
  local locales = love.system.getPreferredLocales and love.system.getPreferredLocales() or {}
  if not love.system.getPreferredLocales then -- LÖVE 11: as in the game
    local ok, settings = pcall(function() return love.filesystem.load("settings.lua")() end)
    locales[1] = ok and type(settings) == "table" and type(settings.language) == "string" and settings.language or nil
  end
  local ok, bundled = pcall(require, "loader.bundled") -- { code, name, sum } of game.zip
  if ok and type(bundled) == "table" then
    V.bundle(state, bundled, function() return love.filesystem.read("game.zip") end)
  end
  for _, l in ipairs(locales) do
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
  local m = heardOn and heardOn:pop()
  if m then return heard(m) end
  if phase == "check" and alone then
    for _, js in ipairs(love.joystick.getJoysticks()) do -- too short to press one
      if js:isGamepadDown("a", "b", "x", "y", "start", "back", "leftshoulder", "rightshoulder") then
        return menu(nil)
      end
    end
    start(best)
  elseif phase == "check" and best and since > WAIT then
    start(best) -- what the thread still loads is there next time
  elseif phase == "check" and since > PATIENCE then
    menu(offline("timeout"))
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
  focus = 1
  phase, typed = on and "address" or "menu", on and Edit.new(V.channel(state)) or nil
  if on then typed:selectAll() end
  if note == T.wrong then note = nil end
  love.keyboard.setKeyRepeat(on)
  love.keyboard.setTextInput(on or texting)
end

local drawField
local function button(text, x, y, w, act, main, h, side)
  h = h or 48
  fields[#fields + 1] = { x = x, y = y, w = w, h = h, act = act }
  if buttons and #fields == focus then
    lg.setColor(1, 1, 1)
    lg.rectangle("fill", (x - 2) * unit, (y - 2) * unit, (w + 4) * unit, (h + 4) * unit, 9 * unit, 9 * unit)
  end
  if main then
    lg.setColor(1, 0.56, 0.16)
  else
    lg.setColor(0.13, 0.2, 0.29)
  end
  lg.rectangle("fill", x * unit, y * unit, w * unit, h * unit, 8 * unit, 8 * unit)
  if main then
    lg.setColor(0.04, 0.08, 0.13)
  else
    lg.setColor(0.91, 0.93, 0.96)
  end
  local top = (y + h / 2) * unit
  if side then -- a row of the list: what it is called on the left, the rest on the right
    lg.setFont(font(13))
    lg.setScissor(lg.transformPoint(x * unit, 0), 0, (w - 10) * unit, lg.getHeight())
    lg.print(text, (x + 10) * unit, top - lg.getFont():getHeight() / 2)
    lg.setScissor()
    if side ~= "" then
      local wide = lg.getFont():getWidth(side) + 20 * unit
      lg.setColor(main and { 1, 0.56, 0.16 } or { 0.13, 0.2, 0.29 })
      lg.rectangle("fill", (x + w - 8) * unit - wide, (y + 2) * unit, wide, (h - 4) * unit)
      lg.setColor(main and { 0.04, 0.08, 0.13 } or { 0.6, 0.68, 0.78 })
      lg.print(side, (x + w - 8) * unit - wide + 10 * unit, top - lg.getFont():getHeight() / 2)
    end
    return
  end
  lg.setFont(font(h < 40 and 14 or 16))
  lg.printf(text, x * unit, top - lg.getFont():getHeight() / 2, w * unit, "center")
end

local ROWS = 6
local function drawList(w)
  local all = V.list(offers)
  local pages = math.max(1, math.ceil(#all / ROWS))
  page = math.max(1, math.min(page, pages))
  lg.setFont(font(16))
  lg.setColor(0.91, 0.93, 0.96)
  lg.printf(T.versions, 0, 10 * unit, w * unit, "center")
  local x, wide = 24, w - 48
  button(T.newest, x, 36, wide, function()
    state.pinned = nil
    V.save(state)
    check()
  end, not state.pinned, 32, not state.pinned and T.current or "")
  for i = 1, ROWS do
    local v = all[(page - 1) * ROWS + i]
    if v then
      local side = v.code == state.pinned and T.current
        or state.bad[v.code] and T.failed
        or v.here and T.here
        or v.size and ("%.1f MB"):format(v.size / 1e6)
        or ""
      local text = v.name .. (v.notes and "   " .. v.notes:gsub("^%x+ ", "") or "")
      button(text, x, 36 + i * 36, wide, function() pick(v) end, v.code == state.pinned, 32, side)
    end
  end
  local b = (wide - 24) / 3
  local function turn(by)
    return function()
      page = page + by
      focus = 2
    end
  end
  if page > 1 then button(T.newer, x, 292, b, turn(-1), false, 32) end
  button(T.back, x + b + 12, 292, b, function() menu(nil) end, false, 32)
  if page < pages then button(T.older, x + 2 * b + 24, 292, b, turn(1), false, 32) end
  lg.setFont(font(12))
  lg.setColor(0.6, 0.68, 0.78)
  lg.printf(offers and T.careful or T.offlist, 0, 334 * unit, w * unit, "center")
end

-- The text with its cursor and what is selected. px: from the left and upper edge of the safe area
function drawField(X, Y, w)
  local f = lg.getFont()
  local function wide(text) return f:getWidth(text) end
  local left, room, top = 34 * unit, (w - 68) * unit, 54 * unit - f:getHeight() / 2
  local x = left - typed:scroll(room, wide)
  field = { 24, 34, w - 48, 40, x = x, wide = wide }
  lg.setScissor(X + 30 * unit, Y + 34 * unit, (w - 60) * unit, 40 * unit)
  local from, to = typed:range()
  if from ~= to then
    local a, b = wide(typed.text:sub(1, from)), wide(typed.text:sub(1, to))
    lg.setColor(0.16, 0.42, 0.7)
    lg.rectangle("fill", x + a, top, b - a, f:getHeight())
  end
  lg.setColor(1, 1, 1)
  lg.print(typed.text, x, top)
  if love.timer.getTime() % 1 < 0.6 then
    lg.setColor(1, 0.56, 0.16)
    lg.rectangle("fill", x + wide(typed.text:sub(1, typed.cursor)), top, math.max(1, 1.5 * unit), f:getHeight())
  end
  lg.setScissor()
end

local function save()
  local new = Channel.trim(typed.text)
  if not V.address(new) then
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
    drawField(X, Y, w)
    local b = (w - 48 - 5 * 8) / 6
    local function row(i, text, act, main) button(text, 24 + (i - 1) * (b + 8), 84, b, act, main, 38) end
    row(1, T.ok, save, true)
    row(2, T.paste, function() typed:paste() end)
    row(3, T.copy, function() typed:copy(true) end)
    row(4, T.all, function() typed:selectAll() end)
    row(5, T.default, function() typed:set(Channel.DEFAULT) end)
    row(6, T.cancel, function() edit(false) end)
    lg.setFont(font(13))
    if note == T.wrong then
      lg.setColor(1, 0.7, 0.4)
    else
      lg.setColor(0.6, 0.68, 0.78)
    end
    lg.printf(note == T.wrong and note or T.about, 24 * unit, 134 * unit, (w - 48) * unit)
  elseif phase == "versions" then
    drawList(w)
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
      local y = 150
      if best then
        button(T.start, mid - 130, y, 260, function() start(best) end, true, 44)
        y = y + 51
      end
      if best or offers then
        button(T.versions, mid - 130, y, 260, function()
          phase, page, focus = "versions", 1, 1
        end, false, 44)
        y = y + 51
      end
      button(T.again, mid - 130, y, 260, function() check(true) end, false, 44)
      y = y + 51
      button(T.address, mid - 130, y, 260, function() edit(true) end, false, 44)
    else
      for i = 0, 2 do
        lg.setColor(1, 0.56, 0.16, 0.3 + 0.7 * math.max(0, math.sin(since * 5 - i)))
        lg.circle("fill", (mid - 20 + i * 20) * unit, 170 * unit, 5 * unit)
      end
      lg.setFont(font(13))
      lg.setColor(0.6, 0.68, 0.78)
      lg.printf(buttons and T.press or T.tap, 0, 318 * unit, W, "center")
      fields[1] = { x = 0, y = 0, w = w, h = 360, act = function() menu(nil) end }
    end
  end
  lg.pop()
end

function love.mousepressed(x, y) -- the first finger counts as the mouse, too
  local X, Y = love.window.getSafeArea()
  x, y = (x - X) / unit, (y - Y) / unit
  buttons = false
  if typed and x >= field[1] and x < field[1] + field[3] and y >= field[2] and y < field[2] + field[4] then
    local _, shift = Edit.held()
    typed:press(x * unit - field.x, field.wide, love.timer.getTime(), shift)
    dragging = true
    if not love.keyboard.hasTextInput() then love.keyboard.setTextInput(true) end -- the player had put it away
    return
  end
  dragging = false
  for _, f in ipairs(fields) do
    if x >= f.x and x < f.x + f.w and y >= f.y and y < f.y + f.h then return f.act() end
  end
end

function love.mousemoved(x)
  if not (typed and dragging and love.mouse.isDown(1)) then return end
  typed:drag(x - love.window.getSafeArea() - field.x, field.wide)
end

function love.textinput(text)
  if typed then typed:insert(text) end
end

function love.keypressed(key)
  if typed then
    if typed:key(key, Edit.held()) then return end
    if key == "return" or key == "kpenter" then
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

-- From the field in focus to the next one in this direction, the nearest first
local function move(dx, dy)
  local at, best, near = fields[focus] or fields[1], nil, math.huge
  if not at then return end
  local x, y = at.x + at.w / 2, at.y + at.h / 2
  for i, f in ipairs(fields) do
    local fx, fy = f.x + f.w / 2 - x, f.y + f.h / 2 - y
    local along, across = fx * dx + fy * dy, math.abs(fx * dy) + math.abs(fy * dx)
    if along > 1 and along * 4 + across < near then
      best, near = i, along * 4 + across
    end
  end
  focus = best or focus
end

local MOVES = { dpup = { 0, -1 }, dpdown = { 0, 1 }, dpleft = { -1, 0 }, dpright = { 1, 0 } }
function love.gamepadpressed(_, b)
  local first = not buttons -- the first press only shows where the focus is
  buttons = true
  if phase == "check" or phase == "load" then
    if not wanted then menu(nil) end
  elseif MOVES[b] then
    if not first then move(unpack(MOVES[b])) end
  elseif b == "a" then
    if first and phase == "menu" and best then return start(best) end
    if fields[focus] and not first then fields[focus].act() end
  elseif b == "b" then
    if phase == "address" then
      edit(false)
    elseif phase == "versions" then
      menu(nil)
    end
  end
end
