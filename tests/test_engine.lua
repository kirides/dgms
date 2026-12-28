-- How the PS Vita app replaces its own program (src/engine.lua, src/enginework.lua): luajit tests/test_engine.lua
-- With real files in a folder of its own; each start() is a start of the app.
package.path = "./?.lua;./tools/android/loader/?.lua;" .. package.path
local folder = os.tmpname()
os.remove(folder)
assert(os.execute('mkdir "' .. folder .. '"') == 0)
local DIR = folder .. "/"
local files, version, queue, served = {}, "v2", {}, {}

local function put(name, bytes)
  local f = assert(io.open(DIR .. name, "wb"))
  f:write(bytes)
  f:close()
end
local function have(name)
  local f = io.open(DIR .. name, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

love = {
  _os = "Vita",
  getVersion = function() return 11 end,
  filesystem = {
    createDirectory = function() return true end,
    write = function(p, s)
      files[p] = s
      return true
    end,
    read = function(p) return p == "version.txt" and version or files[p] end,
    getInfo = function(p) return files[p] and {} or nil end,
    getDirectoryItems = function() return {} end,
    load = function(p) return files[p] and loadstring(files[p]) end,
  },
  data = { hash = function(_, s) return "sum of " .. s end, encode = function(_, _, s) return s end },
  thread = {
    newChannel = function()
      queue = {}
      return {
        push = function(_, m) queue[#queue + 1] = m end,
        pop = function() return table.remove(queue, 1) end,
      }
    end,
    newThread = function(path)
      return { start = function(_, ...) return assert(loadfile(path))(...) end }
    end,
  },
}
package.preload["love.filesystem"] = function() return true end
package.preload["love.data"] = function() return true end
package.preload["loader.channel"] = function() return require("src.channel") end
package.preload["src.lang"] = function() return {} end
package.preload["src.log"] = function()
  return { info = function() end, warn = function() end }
end
package.preload["https"] = function()
  return { request = function(url) return served[url] and 200 or 404, served[url] end }
end

-- The version the server has, with the program `id`
local ROOT = "https://my.server/"
local function serve(name, id, bytes, sum)
  local program = bytes or "SCE\0" .. id:rep(200000)
  served = {
    [ROOT .. "index.json"] = ('{"versions":[{"version":"%s","code":9,"url":"g.zip","sha256":"x","vita":1,"engine":{"vita":{"id":"%s","url":"%s.bin","sha256":"%s"}}}]}'):format(
      name,
      id,
      id,
      sum or "sum of " .. program:lower()
    ),
    [ROOT .. id .. ".bin"] = program,
  }
  return program
end
local hash = love.data.hash
love.data.hash = function(how, s) return hash(how, s):lower() end

-- app: the id of the program that starts, nil for an old one, which does not know its own.
-- Returns the module, or the program it hands over to.
local LEFT = {}
local function start(app)
  package.loaded["src.engine"], package.loaded["vita.app"] = nil, nil
  package.preload["vita.app"] = app
    and function()
      return { id = app, exec = function(path) error({ LEFT, path }, 0) end }
    end
  files["app/state.lua"] = files["app/state.lua"] or ("return { address = %q }"):format(ROOT)
  local V = require("loader.versions")
  V.starting(V.load(), 9) -- as the loader does before each start of the game
  local E = require("src.engine")
  E.FOLDER = DIR
  local ok, left = pcall(E.begin)
  if ok then return E end
  assert(type(left) == "table" and left[1] == LEFT, left)
  assert(not V.load().trying, "the version of the game is not to blame")
  return left[2]
end
local function look(E)
  E.look()
  E.update(0.1)
  return E.said()
end

-- An app that can't hand over: replaced at once, and only once
put("eboot.bin", "first")
local a = serve("v2", "aa")
local E = start(nil)
assert(look(E) == "engine.ready" and have("eboot.bin") == a and have("eboot.old") == "first" and not have("engine.bin"))
E = start("aa")
assert(E.FOLDER and not look(E) and not have("engine.bin"), "it is there already")
E.update(20)
assert(not have("eboot.old"))
-- somebody installs the old app again: it is left alone
put("eboot.bin", "first")
E = start(nil)
assert(not look(E) and have("eboot.bin") == "first")

-- One that can: the new one is tried first, and takes its place after a while
put("eboot.bin", a)
local b = serve("v2", "bb")
E = start("aa")
assert(look(E) == "engine.ready" and have("eboot.bin") == a and have("engine.bin") == b)
assert(start("aa") == "app0:engine.bin")
E = start("bb")
E.update(5)
assert(have("eboot.bin") == a)
E.update(6)
assert(have("eboot.bin") == b and not have("engine.bin"))
E = start("bb")
assert(E.FOLDER and not look(E))

-- One that does not run is given up, for good
serve("v2", "cc")
E = start("bb")
assert(look(E) == "engine.ready")
for _ = 1, 3 do
  assert(start("bb") == "app0:engine.bin")
end
E = start("bb")
local text, bad = E.said()
assert(text == "engine.failed" and bad and have("eboot.bin") == b and not have("engine.bin"))
assert(not look(E) and not have("engine.bin"))

-- The app is installed anew while one is on trial: nothing to try, and it may come again
local d = serve("v2", "dd")
assert(look(start("bb")) == "engine.ready")
os.remove(DIR .. "engine.bin")
E = start("bb")
assert(not E.said() and look(E) == "engine.ready" and have("engine.bin") == d)
start("dd").update(20)
assert(have("eboot.bin") == d)

-- Left alone: damaged, not a program, another version than the newest, no program named, no server
serve("v2", "ee", nil, "0")
assert(not look(start("dd")) and not have("engine.bin"))
serve("v2", "ee", "<html>")
assert(not look(start("dd")) and not have("engine.bin"))
serve("v3", "ee")
assert(not look(start("dd")) and not have("engine.bin"))
served = { [ROOT .. "index.json"] = '{"versions":[{"version":"v2","code":9,"url":"g","sha256":"x","vita":1}]}' }
assert(not look(start("dd")) and not have("engine.bin"))
served = {}
assert(not look(start("dd")) and have("eboot.bin") == d)

-- An app from before 2026-12-28 may not write into its own folder: said to the player, and the program is not even loaded
serve("v2", "ff")
local asked, request = false, served[ROOT .. "ff.bin"]
served[ROOT .. "ff.bin"] = nil
setmetatable(served, {
  __index = function(_, url)
    if url == ROOT .. "ff.bin" then
      asked = true
      return request
    end
  end,
})
E = start("dd")
E.FOLDER = DIR .. "closed/"
text, bad = look(E)
assert(text == "engine.byhand" and bad and not asked and have("eboot.bin") == d)
-- one that may does load it, and leaves nothing else behind
assert(look(start("dd")) == "engine.ready" and asked and not have("engine.bin.try"))

-- Elsewhere nothing of this happens
love._os = "Windows"
assert(not look(start(nil)))

for _, name in ipairs({ "eboot.bin", "eboot.old", "engine.bin" }) do
  os.remove(DIR .. name)
end
os.remove(folder)
print("ok")
