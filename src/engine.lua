-- The program of the app on the PS Vita, eboot.bin, with the C++ of the game in it: updated through the same channel as
-- the game (on other systems the zip of the game brings its C++, see src/cpp.lua). index.json names the program that
-- belongs to a version (tools/release.py) by its `id`, which tools/vita/engine.sh builds in.
--   1. The newest version runs with another program: src/enginework.lua fetches that as engine.bin beside eboot.bin.
--   2. The next start hands over to engine.bin. eboot.bin stays, so a program that does not run costs a few starts.
--   3. Once it has run for RUNS seconds it becomes eboot.bin.
-- Apps from before 2026-12-26 can't hand over (no vita.app): there it becomes eboot.bin at once.
--   E.begin()   first of all   E.look()   in the launcher   E.update(dt)   E.said() -> text for the launcher, bad
local E = { FOLDER = "ux0:app/DGWD00001/", FILE = "app/engine.lua", RUNS = 10, TRIES = 3, there = love._os == "Vita" }
local NEW, NOW, OLD = "engine.bin", "eboot.bin", "eboot.old"
local app -- { id, exec(path) }, nil in an old one
local state -- { trial = id, tries, kept = id that became eboot.bin, bad = { [id] = true } }
local answers, note, ran = nil, nil, 0
local notes = {} -- for the log, which is not open at the beginning

local function log(...) notes[#notes + 1] = { ... } end

local function load()
  local ok, s = pcall(function() return love.filesystem.load(E.FILE)() end)
  s = ok and type(s) == "table" and s or {}
  s.bad, s.tries = type(s.bad) == "table" and s.bad or {}, tonumber(s.tries) or 0
  return s
end

-- Returns whether it was written
local function save()
  local bad = {}
  for id in pairs(state.bad) do
    bad[#bad + 1] = ("[%q] = true"):format(id)
  end
  local function text(v) return v and ("%q"):format(v) or "nil" end
  love.filesystem.createDirectory("app")
  return love.filesystem.write(
    E.FILE,
    ("return { trial = %s, tries = %d, kept = %s, bad = { %s } }\n"):format(
      text(state.trial),
      state.tries,
      text(state.kept),
      table.concat(bad, ", ")
    )
  )
end

local function there(name)
  local f = io.open(E.FOLDER .. name, "rb")
  if f then f:close() end
  return f ~= nil
end

-- engine.bin becomes eboot.bin, which stays as eboot.old. Returns true, or nil and why not; then all is as before.
local function swap()
  if not there(NEW) then return nil, NEW .. " is missing" end
  os.remove(E.FOLDER .. OLD)
  local ok, why = os.rename(E.FOLDER .. NOW, E.FOLDER .. OLD)
  if not ok then return nil, why end
  ok, why = os.rename(E.FOLDER .. NEW, E.FOLDER .. NOW)
  if ok then return true end
  os.rename(E.FOLDER .. OLD, E.FOLDER .. NOW)
  return nil, why
end

-- A start that hands over is none of the version of the game: the loader would count it as one that failed.
local function forgive()
  local V = package.loaded["loader.versions"]
  if not V then return end
  local s = V.load()
  s.trying, s.tries = nil, 0
  V.save(s)
end

function E.begin()
  if not E.there then return end
  local ok, found = pcall(require, "vita.app")
  app = ok and type(found) == "table" and found or nil
  state = load()
  if not state.trial or app and app.id == state.trial then return end
  if app and state.tries < E.TRIES and there(NEW) then
    state.tries = state.tries + 1
    if save() then -- otherwise it would be tried without end
      forgive()
      log("info", "handing over to the program %s", state.trial)
      log("warn", "that failed: %s", tostring(app.exec("app0:" .. NEW))) -- does not come back when it works
    end
  end
  if not there(NEW) then -- the app was installed anew
    state.trial, state.tries = nil, 0
    save()
  elseif state.tries >= E.TRIES then
    log("warn", "the program %s does not run", state.trial)
    state.bad[state.trial] = true
    state.trial, state.tries = nil, 0
    save()
    os.remove(E.FOLDER .. NEW)
    note = { "engine.failed", true }
  end
end

-- Asks for another program, once. Only for the version of the game that runs: another one brings its own question.
function E.look()
  local V = package.loaded["loader.versions"]
  local version = E.there and V and V.channel and require("src.version").now()
  if answers or not version or state.trial then return end
  answers = love.thread.newChannel()
  if V.reachable and not V.reachable(V.address(V.channel(V.load()))) then return end
  local skip = {}
  for id in pairs(state.bad) do
    skip[id] = true
  end
  -- What became eboot.bin already and still is not what runs: this is the start before it counts, or somebody has
  -- installed an older app since, perhaps because it did not run.
  if state.kept then skip[state.kept] = true end
  if app then skip[app.id] = true end
  love.thread
    .newThread("src/enginework.lua")
    :start(answers, V.address(V.channel(V.load())), version, E.FOLDER .. NEW, skip)
end

local function came(id)
  if app then
    state.trial, state.tries = id, 0
    if save() then note = { "engine.ready", false } end
    return
  end
  state.kept = id -- first: whatever happens now, it is not done twice
  if not save() then return end
  local ok, why = swap()
  if not ok then log("warn", "can't replace the program: %s", tostring(why)) end
  note = ok and { "engine.ready", false } or { "engine.byhand", true }
end

-- The program on trial has run long enough
local function proven()
  local id = state.trial
  local ok, why = swap()
  if not ok then -- it goes on being started by the old one
    state.tries = 0
    save()
    return log("warn", "can't replace the program: %s", tostring(why))
  end
  state.trial, state.tries, state.kept = nil, 0, id
  save()
  log("info", "the program %s stays", id)
end

function E.update(dt)
  if not E.there then return end
  for i, n in ipairs(notes) do
    require("src.log")[n[1]]("engine", unpack(n, 2))
    notes[i] = nil
  end
  if ran < E.RUNS then
    ran = ran + dt
    if ran >= E.RUNS and app then
      if app.id == state.trial then
        proven()
      elseif app.id == state.kept then
        os.remove(E.FOLDER .. OLD)
      end
    end
  end
  local m = answers and answers:pop()
  if not m then return end
  if m[1] == "ready" then
    log("info", "the program %s has been loaded", m[2])
    came(m[2])
  elseif m[1] == "error" then
    log("warn", "%s", m[2])
    if m[3] then note = { "engine.byhand", true } end
  end
end

function E.said()
  local n = note
  note = nil
  if n then return n[1], n[2] end
end

return E
