-- A player without any sense, for tests/fuzz.py: fingers, mouse, keys, controllers, windows that change their size,
-- lost focus, broken files, and jumps to any place with any team. It goes on until something breaks. What it does
-- depends only on the seed, and stands in fuzz.txt line by line, so that a hanging game leaves its last step there.
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local App = require("src.app")
local M = {}

local FRAME = 1 / 20
local TRACE = "fuzz.txt"
local KEYS = {
  "up",
  "down",
  "left",
  "right",
  "w",
  "a",
  "s",
  "d",
  "return",
  "space",
  "z",
  "escape",
  "x",
  "backspace",
  "tab",
  "q",
  "e",
  "v",
  "f",
  "=",
  "-",
  "kp+",
  "kp-",
  "f5",
  "1",
  "9",
  "acback",
  "lshift",
  "kpenter",
  "m",
  "unknown",
} -- stylua: ignore
local BUTTONS = {
  "a",
  "b",
  "x",
  "y",
  "start",
  "back",
  "guide",
  "leftshoulder",
  "rightshoulder",
  "leftstick",
  "rightstick",
  "dpup",
  "dpdown",
  "dpleft",
  "dpright",
} -- stylua: ignore
local AXES = { "leftx", "lefty", "rightx", "righty", "triggerleft", "triggerright" }
local SIZES = {
  { 1280, 720 },
  { 640, 360 },
  { 480, 270 },
  { 857, 362 },
  { 1205, 540 },
  { 640, 480 },
  { 720, 720 },
  { 360, 640 },
  { 320, 240 },
  { 1400, 400 },
  { 2, 2 },
} -- stylua: ignore
local WORDS = { "a", "Z", "9", " ", "ä", "ß", "€", "漢", "😀", "%", "\\", '"', "{1}", "{player}", "\n", "" }

-- options: "seed=7,events=2000,jump=1,rest=1,broken=1"; tour=1 is for tests/memory.py, garbage=1 for tests/garbage.py
local function parse(text)
  local o = { seed = 1, events = 1500 }
  for key, value in text:gmatch("(%w+)=([^,]+)") do
    o[key] = tonumber(value)
  end
  return o
end

function M.install(text)
  -- It saves, deletes saves and changes settings: only in a folder that tests/fuzz.py made for it
  if love.filesystem.getIdentity() == "dwds-engine" or not love.filesystem.getInfo("throwaway") then
    print("fuzz: this is not a throwaway save folder: " .. love.filesystem.getSaveDirectory())
    os.exit(1)
  end
  local o = parse(text or "")
  -- of its own: what the game draws from love.math must not change what the player does
  local state = o.seed * 7919 % 2147483646 + 1
  local function dice(a, b)
    state = (state * 16807) % 2147483647
    return a + state % (b - a + 1)
  end
  local function one(list) return list[dice(1, #list)] end
  local known, places -- the places of the game that is loaded
  local now, date = 0, os.date
  love.timer.getTime = function() return now end
  love.timer.getDelta = function() return FRAME end
  love.window.setFullscreen = function() return false end
  love.system.openURL = function() return true end
  os.time = function(t) return t and 0 or 1000000000 + math.floor(now) end
  os.date = function(format, t) return date("!" .. (format or "%c"):gsub("^!", ""), t or os.time()) end
  love.math.setRandomSeed(o.seed)
  math.randomseed(o.seed)

  local trace = assert(io.open(love.filesystem.getSaveDirectory() .. "/" .. TRACE, "w"))
  local function note(...)
    trace:write(table.concat({ ... }, " "), "\n")
    trace:flush()
  end

  local later = {} -- { frame, act }: what is let go of again
  local frame, W, H = 0, love.graphics.getDimensions()
  local function soon(frames, act) later[#later + 1] = { frame + frames, act } end
  local function pad(id)
    return {
      getID = function() return id end,
      getName = function() return id == 1 and "Xbox Controller" or "Wireless Controller" end,
      getGamepadType = function() return id == 1 and "xbox360" or "ps4" end,
    }
  end
  local pads = { pad(1), pad(2) }
  local function idle()
    local field = Scenes.stack[1]
    return #Scenes.stack == 1 and field.events and not field.events.busy and field.map and field or nil
  end

  local species, items
  local function lists()
    if species and species.of == App.content then return end
    species, items = { of = App.content }, {}
    for id, s in pairs(App.content.species) do
      if type(id) == "number" and s.base then species[#species + 1] = id end
    end
    for id, it in pairs(App.content.items or {}) do
      if type(id) == "number" and it.name then items[#items + 1] = id end
    end
    table.sort(species)
    table.sort(items)
  end

  local act = {
    {
      30,
      "key",
      function()
        local k = one(KEYS)
        note("key", k)
        love.keypressed(k, k, false)
        soon(dice(0, 12), function() love.keyreleased(k, k) end)
      end,
    },
    {
      40,
      "action",
      function() -- what gets one further more often than single keys
        local a = one({
          "primary",
          "primary",
          "primary",
          "primary",
          "secondary",
          "menu",
          "up",
          "down",
          "down",
          "left",
          "right",
          "tab_next",
        })
        note(a)
        Input.emit(a, dice(1, 8) == 1)
      end,
    },
    {
      25,
      "click",
      function()
        local x, y = dice(-5, W + 5), dice(-5, H + 5)
        note("click", x, y)
        love.mousepressed(x, y, dice(1, 8) == 1 and 2 or 1, false)
        if dice(1, 3) == 1 then love.mousemoved(dice(0, W), dice(0, H), 0, 0, false) end
        if dice(1, 8) > 1 then love.mousereleased(x, y, 1, false) end
      end,
    },
    {
      45,
      "touch",
      function()
        local id, x, y = dice(1, 3), dice(0, W), dice(0, H)
        note("touch", id, x, y)
        love.touchpressed(id, x, y)
        local tx, ty = x, y
        if dice(1, 3) == 1 then
          for i = 1, dice(1, 6) do
            soon(i, function()
              tx, ty = tx + dice(-60, 60), ty + dice(-60, 60)
              love.touchmoved(id, tx, ty)
            end)
          end
        end
        if dice(1, 15) > 1 then soon(dice(0, 10), function() love.touchreleased(id, tx, ty) end) end
      end,
    },
    {
      12,
      "walk",
      function()
        local k = one({ "up", "down", "left", "right" })
        note("walk", k)
        love.keypressed(k, k, false)
        soon(dice(20, 60), function() love.keyreleased(k, k) end)
      end,
    },
    {
      15,
      "pad",
      function()
        local js, b = one(pads), one(BUTTONS)
        note("pad", b)
        love.gamepadpressed(js, b)
        soon(dice(0, 8), function() love.gamepadreleased(js, b) end)
      end,
    },
    {
      8,
      "axis",
      function()
        local js, a = one(pads), one(AXES)
        note("axis", a)
        love.gamepadaxis(js, a, dice(-100, 100) / 100)
        if dice(1, 2) == 1 then soon(dice(1, 10), function() love.gamepadaxis(js, a, 0) end) end
      end,
    },
    {
      1,
      "unplug",
      function()
        note("unplug")
        love.joystickremoved(one(pads))
      end,
    },
    {
      3,
      "text",
      function()
        local t = one(WORDS)
        note("text", t)
        love.textinput(t)
      end,
    },
    {
      2,
      "size",
      function()
        local s = one(SIZES)
        note("size", s[1], s[2])
        love.window.setMode(s[1], s[2], { resizable = true })
        W, H = love.graphics.getDimensions()
        love.resize(W, H)
      end,
    },
    {
      2,
      "away",
      function()
        note("away")
        love.focus(false)
        if dice(1, 2) == 1 then love.visible(false) end
        soon(dice(1, 5), function()
          love.visible(true)
          love.focus(true)
        end)
      end,
    },
    {
      4,
      "setting",
      function()
        local S = require("src.settings")
        local item = one(S.list)
        note("setting", item.key)
        -- nobody gets to the settings while a name is typed, and the keyboard is made for one theme
        local typing = getmetatable(Scenes.top()) == require("src.scenes.naming")
        if item.key ~= "fullscreen" and not (typing and item.key == "theme") then S.cycle(item) end
      end,
    },
    {
      1,
      "file",
      function()
        local junk = {}
        for i = 1, dice(0, 300) do
          junk[i] = string.char(dice(0, 255))
        end
        local head = one({ "", "PK\3\4", "\31\139\8\0", "7z\188\175\39\28", "-- dwds-engine save: dwds\nreturn {" })
        local name, data =
          "/tmp/x." .. one({ "sav", "nds", "zip", "7z", "dwsave", "gz", "txt" }), head .. table.concat(junk)
        note("file", name, #data)
        love.filedropped({
          getFilename = function() return name end,
          open = function() return true end,
          read = function() return data end,
          close = function() end,
        })
      end,
    },
    {
      o.rest and 1 or 0,
      "ended",
      function() -- the phone ends the game, and it is started again
        if not App.state then return end
        note("ended")
        love.focus(false)
        App.content, App.state = nil, nil
        Scenes.switch(require("src.scenes.title").new(App.opts))
      end,
    },
    {
      o.jump and 6 or 0,
      "jump",
      function()
        local field = idle()
        local maps = field and App.content.maps
        if not maps or not maps.count then return end
        if known ~= maps then -- Lost Evolution's numbers have large gaps
          known, places = maps, {}
          for n = 0, maps.count - 1 do
            if maps.info(n) then places[#places + 1] = n end
          end
        end
        local index = one(places)
        local info = maps.info(index)
        if not info or not next(info.triggers or {}) then return end
        local all = {}
        for k in pairs(info.triggers) do
          all[#all + 1] = k
        end
        table.sort(all)
        local trigger = one(all)
        note("jump", index, trigger)
        App.opts.map = { index, trigger }
        Scenes.switch(require("src.scenes.field").new())
      end,
    },
    {
      o.jump and 3 or 0,
      "gift",
      function()
        if not idle() then return end
        lists()
        local s, St = App.state, require("src.state")
        local id, item = one(species), one(items)
        note("gift", id, item or "-")
        if #s.party > 1 and dice(1, 2) == 1 then St.swap(s, s.party[#s.party], nil, "farm", App.content) end
        St.join(s, App.content, id, dice(1, 99))
        if item then s.items[item] = dice(1, 99) end
        s.money = dice(0, 1) * 100000
        s.points = dice(0, 1) * 99999
        for _ = 1, 10 do
          s.scan[one(species)] = dice(0, 100)
        end
        if dice(1, 3) == 1 then
          local m = one(s.party)
          m.exp, m.aptitude = (m.exp or 0) + dice(0, 100000), dice(1, 100)
        end
      end,
    },
    {
      o.jump and 3 or 0,
      "fight",
      function()
        if not idle() then return end
        lists()
        local ids = {}
        for i = 1, dice(1, 5) do
          ids[i] = App.content.species[one(species)].id or one(species)
        end
        note("fight", table.concat(ids, ","))
        Scenes.push(require("src.scenes.battle").new({ slots = { { rate = 1, members = ids } } }))
      end,
    },
    {
      o.jump and 8 or 0,
      "visit",
      function() -- the screens a script opens
        local field = idle()
        if not field then return end
        local c, s = App.content, App.state
        local shops = {}
        for k in pairs(c.shops or {}) do
          shops[#shops + 1] = k
        end
        table.sort(shops, function(a, b) return tostring(a) < tostring(b) end)
        if #s.party == 0 then return end -- before the choice of a team
        local m = one(s.party)
        local where = one({ "shop", "shop", "farm", "union", "lab", "name", "credits", "evolve", "evolve", "menu" })
        note("visit", where)
        if where == "evolve" and not c.game.evolve then return end -- in Super Xros Wars none digivolves
        if where == "evolve" then
          Scenes.push(require("src.scenes.evolve").new(m, c.lab and dice(1, 2) == 1))
        elseif where == "menu" then
          field:pressed("menu")
          if Scenes.top().tab then Scenes.top():show(dice(0, 7)) end
        else
          field.events:screen({
            shop = where == "shop" and #shops > 0 and one(shops) or nil,
            farm = where == "farm" or nil,
            union = where == "union" and dice(0, 4) or nil,
            lab = where == "lab" or nil,
            name = where == "name" and one({ "password", "farm", "digimon" }) or nil,
            mode = where == "credits" and 0x13 or nil,
            sub = 15,
          })
        end
      end,
    },
  } -- stylua: ignore

  local all = 0
  for _, a in ipairs(act) do
    all = all + a[1]
  end
  local function play()
    local at = dice(1, all)
    for _, a in ipairs(act) do
      at = at - a[1]
      if at <= 0 then return a[3]() end
    end
  end

  local events = 0
  local function finish() return 0 end
  local function failed(message)
    note(("event %d"):format(events))
    local Report = require("src.report")
    local ok, where = pcall(Report.state)
    note("state " .. (ok and where or "?"):gsub("\n", " | "))
    note("error " .. debug.traceback(tostring(message), 2):gsub("%s*\n%s*", " | "))
    -- the screen after an error must work as well
    local fine, why = pcall(function()
      local screen = require("src.crash").show(tostring(message), true)
      for _ = 1, 3 do
        screen()
      end
      Report.zip()
      Report.text()
    end)
    if not fine then note("error in the error screen: " .. tostring(why)) end
    return finish
  end

  -- broken=1: the saves in the folder get wrong values in some places, as if damaged or changed by hand
  local function spoil(name)
    local places, few = {}, {} -- few: without the long lists of numbers and flags, which would hide the rest
    local function walk(t)
      local keys = {}
      for k in pairs(t) do
        keys[#keys + 1] = k
      end
      table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
      for _, k in ipairs(keys) do
        places[#places + 1] = { t, k }
        if #keys < 60 then few[#few + 1] = places[#places] end
        if type(t[k]) == "table" then walk(t[k]) end
      end
    end
    local data = love.filesystem.load(name)()
    walk(data)
    local what = {}
    for _ = 1, one({ 1, 3, 10, 40 }) do
      local p = one(dice(1, 5) > 1 and few or places)
      local was, new = p[1][p[2]], nil
      if type(was) == "number" and dice(1, 3) > 1 then
        new = one({ was + 1, was - 1, was * 1000, -was, 0, was + 0.5, 65535, 99999, dice(0, 400), 1 })
      else
        new = one({ {}, { {} }, { 1, 2 }, "x", "", -1, 0, 7, 1.5, 1e15, true, false })
      end
      if dice(1, 6) == 1 then new = nil end
      p[1][p[2]] = new
      what[#what + 1] = tostring(p[2]) .. "=" .. tostring(new)
    end
    love.filesystem.write(name, require("src.state").text(data))
    note("broken " .. name .. " " .. table.concat(what, " "):gsub("table: 0x%x+", "{}"))
  end

  function love.run()
    love.errorhandler = failed
    if o.broken then
      local names = love.filesystem.getDirectoryItems("")
      table.sort(names)
      for _, name in ipairs(names) do
        if name:match("^save%-.*%.lua$") then spoil(name) end
      end
    end
    if o.rest then require("src.rest").on = true end
    love.load(love.arg.parseGameArguments(arg))
    love.audio.setVolume(0)
    if o.garbage then return require("tests.garbage").run(note, finish) end
    if o.tour then return require("tests.memory").run(o.tour, note, finish) end
    local worst = 0
    return function()
      love.event.pump()
      for name, a in love.event.poll() do -- of the real window nothing counts
        if name == "quit" then return a or 0 end
      end
      frame = frame + 1
      local dt = dice(1, 200) == 1 and 3 or FRAME
      now = now + dt
      for i = #later, 1, -1 do
        if later[i][1] <= frame then table.remove(later, i)[2]() end
      end
      if frame > 5 and frame % 4 == 0 then
        events = events + 1
        play()
      end
      love.update(dt)
      if frame % 4 == 1 then
        love.graphics.origin()
        love.graphics.clear(love.graphics.getBackgroundColor())
        love.draw()
        love.graphics.present()
      end
      if frame % 400 == 0 then
        collectgarbage()
        worst = math.max(worst, collectgarbage("count") / 1024)
      end
      -- what the game itself makes of a state is sound: src/heal.lua must not find anything in it
      if frame % 200 == 0 and App.state and App.content and App.content.species then
        local St = require("src.state")
        local wrong = require("src.heal").state(loadstring(St.text(St.copy(App.state)))(), App.content)
        if #wrong > 0 then error("healing changes a sound state: " .. table.concat(wrong, " "):sub(1, 200)) end
      end
      if events >= o.events then
        note(("done %d MB"):format(worst))
        return finish()
      end
    end
  end
end

return M
