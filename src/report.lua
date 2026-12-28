-- A bug report: a .zip with the log of this run, the last ones before it (src/log.lua) and what the game knows about
-- itself, or the most important of it as text to paste somewhere. It is only handed to the player, never sent.
local Log = require("src.log")
local App = require("src.app")
local Scenes = require("src.core.scenes")
local T = require("src.lang").text
local R = {}
local PASTE = 24 * 1024 -- bytes of the log in the text to paste: phones refuse very long ones

-- Every line for itself: whatever is broken, the others are still told.
local function lines(list)
  local out = {}
  for _, l in ipairs(list) do
    local ok, text = pcall(l[2])
    if not ok then text = "? " .. tostring(text) end
    if text ~= nil then out[#out + 1] = l[1] .. ": " .. tostring(text) end
  end
  return table.concat(out, "\n")
end

-- Does LuaJIT compile here? That it is switched on does not say so: a system can refuse it the memory for that.
local function compiler()
  if not jit or not jit.status() then return "off" end
  local works = false
  local function heard(what) works = works or what == "stop" end
  local loop = loadstring("local n = 0 for i = 1, 1000 do n = n + i end return n") -- a new one, or it is compiled already
  jit.attach(heard, "trace")
  loop()
  jit.attach(heard)
  return works and "works" or "on, but compiles nothing"
end

-- The device and the version
function R.about()
  return lines({
    { "version", function() return require("src.version").now() or "development" end },
    {
      "system",
      function()
        local v = { love.getVersion() }
        local kind = jit and jit.version or _VERSION
        return ("%s, LÖVE %d.%d.%d, %s"):format(love.system.getOS(), v[1], v[2], v[3], kind)
      end,
    },
    { "compiler", compiler },
    {
      "in C++",
      function()
        local out = {}
        if require("src.native").there then out[1] = "pictures" end
        if require("src.mixer").there then out[#out + 1] = "sound" end
        local draws = require("src.core.cdraw").names()
        if draws ~= "" then out[#out + 1] = "drawing (" .. draws .. ")" end
        return #out > 0 and table.concat(out, ", ") or "nothing"
      end,
    },
    {
      "clock",
      function()
        if love._os ~= "Vita" then return nil end
        return ("processor %d MHz, graphics %d MHz"):format(select(10, require("vita.memory")()))
      end,
    },
    {
      "shaders",
      function()
        if love._os ~= "Vita" then return nil end
        local P = require("vita.power")
        if not P.shaderCount then return P.shaders end -- what compiles them; nil in older engines
        return ("%s, %d compiled before, %d others"):format(P.shaders, P.shaderCount())
      end,
    },
    { "graphics", function() return table.concat({ love.graphics.getRendererInfo() }, ", ") end },
    {
      "window",
      function()
        local W, H = love.graphics.getDimensions()
        return ("%dx%d, scale %g"):format(W, H, love.graphics.getDPIScale())
      end,
    },
  })
end

local names = {} -- of the scenes seen so far: looking through all modules takes long on a slow device
-- What a scene is called: its module
function R.sceneName(scene)
  local kind = getmetatable(scene)
  if kind and names[kind] then return names[kind] end
  for name, module in pairs(package.loaded) do
    if type(name) == "string" and name:match("^src%.scenes%.") and kind == module then
      names[kind] = name:match("[^%.]+$")
      return names[kind]
    end
  end
  return "?"
end

local function team(list)
  local out = {}
  for _, m in ipairs(list or {}) do
    out[#out + 1] = m.egg and "egg" or ("%s/%s"):format(tostring(m.id), tostring(m.level))
  end
  return table.concat(out, " ")
end

-- Where the game is right now
function R.state()
  local s, c = App.state, App.content
  return lines({
    {
      "scenes",
      function()
        local out = {}
        for i, scene in ipairs(Scenes.stack) do
          out[i] = R.sceneName(scene)
        end
        return table.concat(out, " > ")
      end,
    },
    { "game", function() return c and c.game.id .. (c.demo and " (demo)" or "") end },
    { "slot", function() return c and c.slot end },
    { "place", function() return s and s.map and ("%s at %s"):format(s.map, table.concat(s.pos or {}, ",")) end },
    { "team", function() return s and team(s.party) end },
    { "reserve", function() return s and team(s.reserve) end },
    { "farm", function() return s and team(s.farm) end },
    { "played", function() return s and math.floor(s.time or 0) .. " s" end },
    {
      "settings",
      function()
        local S, out = require("src.settings"), {}
        for _, item in ipairs(S.list) do
          out[#out + 1] = item.key .. "=" .. tostring(S[item.key])
        end
        return table.concat(out, " ")
      end,
    },
    {
      "mods",
      function()
        local out = {}
        local Mods = require("src.mods")
        for k, on in pairs(Mods.values) do
          local mod = Mods.find(k)
          out[#out + 1] = k .. "=" .. tostring(on) .. (mod and mod.version and " (" .. mod.version .. ")" or "")
        end
        table.sort(out)
        return #out > 0 and table.concat(out, " ") or nil
      end,
    },
    {
      "mods with problems",
      function()
        local out = {}
        for id, why in pairs(c and c.modErrors or {}) do
          out[#out + 1] = id .. ": " .. why
        end
        table.sort(out)
        return #out > 0 and table.concat(out, "; ") or nil
      end,
    },
    { "memory", function() return ("%.0f MB"):format(collectgarbage("count") / 1024) end },
  })
end

local function head() return Log.clean(R.about() .. "\n\n" .. R.state() .. "\n") end

-- The bytes of the .zip and a name for it
function R.zip()
  local files = Log.files()
  table.insert(files, 1, { "report.txt", head() .. "presses: " .. Log.presses() .. "\n" })
  return require("src.archive").zip(files), os.date("bug-report-%Y%m%d-%H%M%S.zip")
end

-- All of it as one text, for what can't take a .zip
function R.whole()
  local out = { head() .. "presses: " .. Log.presses() .. "\n" }
  for _, f in ipairs(Log.files()) do
    out[#out + 1] = ("--- %s\n%s"):format(f[1], f[2])
  end
  return table.concat(out, "\n"), os.date("bug-report-%Y%m%d-%H%M%S.txt")
end

-- As text: the end of the newest log, and of the one before it when the game has only just started
function R.text()
  local out, left = { head() }, PASTE
  for i, f in ipairs(Log.files()) do
    if i > 2 or left < 200 then break end
    local text = #f[2] > left and "...\n" .. f[2]:sub(-left):gsub("^[^\n]*\n", "") or f[2]
    left = left - #text
    out[#out + 1] = ("--- %s\n%s"):format(f[1], text)
  end
  return table.concat(out, "\n")
end

-- To the clipboard. Returns whether that worked as far as one can tell.
local function copy()
  local Web = require("src.web")
  if Web.on then return Web.copy(R.text()) end
  return (pcall(love.system.setClipboardText, R.text()))
end

-- Asks where to put the .zip
local function save(done, failed)
  local zip, name = R.zip()
  local title = T("report.title")
  require("src.ui.export").put(zip, name, "zip", title, title, { done = done, failed = failed })
end

-- What the player can do with a report here: { { label, act }, ... }. say(text, bad) hears how it went.
function R.rows(say)
  local Web, Android = require("src.web"), require("src.android")
  local rows = {}
  local function failed(why) say(T("report.failed", tostring(why)), true) end
  local function done(where) say(T("report.saved", where)) end
  local function add(label, act)
    rows[#rows + 1] = {
      label = T(label),
      act = function()
        local ok, why = Log.try("report", act)
        if not ok then failed(why) end
      end,
    }
  end
  if Android.available() then
    add("report.share", function()
      local zip, name = R.zip()
      local ok, why = Android.share(name, "application/zip", zip)
      if not ok then error(why, 0) end
    end)
    add("report.downloads", function()
      local zip, name = R.zip()
      local ok, why = Android.download(name, "application/zip", zip)
      if ok then return done("Download/" .. name) end
      Log.warn("report", "not in Downloads: %s", why)
      save(done, failed)
    end)
  else
    if Web.shares then
      add("report.share", function()
        local text, name = R.whole()
        Web.share(name, text)
      end)
    end
    add(Web.on and "report.zip" or "report.save", function() save(done, failed) end)
  end
  add("report.copy", function() say(T(copy() and "report.copied" or "report.failed", "")) end)
  return rows
end

return R
