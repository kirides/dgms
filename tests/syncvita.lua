-- For tests/syncthing.py: what the launcher of the Vita does (src/syncvita.lua, src/syncfolder.lua), with the engine's part
-- as a library and the real Syncthing on the other side.
--   luajit tests/syncvita.lua LIBRARY FOLDER first|second|third ID PORT
package.path = "./?.lua;" .. package.path
local library, home, step, id, port = unpack(arg)
local T = require("src.lang").text -- reads its words before there are other files
assert(T("sync.nopeer") ~= "sync.nopeer")
os.execute("mkdir -p '" .. home .. "'")
package.preload["dgms.sync"] = assert(package.loadlib(library, "luaopen_dgms_sync"))
local native = require("dgms.sync")
local function open(f, how) return io.open(home .. "/" .. f, how) end
love = {
  _os = "Vita",
  timer = { getTime = os.clock },
  filesystem = {
    getSaveDirectory = function() return home end,
    getInfo = function(f)
      local file = open(f, "rb")
      return file and file:close() and { type = "file" } or nil
    end,
    read = function(f)
      local file = open(f, "rb")
      if not file then return nil end
      local s = file:read("*a")
      file:close()
      return s
    end,
    write = function(f, s)
      local file = assert(open(f, "wb"))
      file:write(s)
      return file:close()
    end,
    append = function() return true end,
    remove = function(f) return os.remove(home .. "/" .. f) end,
    createDirectory = function(f) return native.make(home .. "/" .. f) end,
    load = function(f) return loadfile(home .. "/" .. f) end,
    getDirectoryItems = function(f) return native.names(home .. "/" .. f) or {} end,
  },
}
package.loaded["src.core.input"] = { tell = function() return "O" end }
local Sync, Vita, Saves = require("src.sync"), require("src.syncvita"), require("src.saves")
local St, Play = require("src.state"), require("src.playthrough")
local title = {}
function title:say(text) self.note = text end
local function fetch()
  local wrong, over
  Vita.fetch(title, function(w)
    wrong, over = w, true
  end)
  while title.job do
    local job = title.job
    if job:step() then
      title.job = nil
      job.over()
    end
  end
  assert(over, title.note)
  return wrong
end

local shared = home .. "/shared"
assert(Vita.available() and native.names(shared .. "/none") == nil and native.make(shared))
if step == "first" then
  assert(not Sync.set(shared .. "/none"))
  assert(Sync.set(shared))
  assert(fetch() == T("sync.nopeer"))
  Sync.setPeer({ id = id, host = "127.0.0.1", port = tonumber(port) })
  local wrong = fetch()
  assert(wrong:find("does not know this device yet"), wrong)
  assert(native.begin({ home = home .. "/syncthing", name = "test", look = 1 }))
  assert(not native.begin({ home = home, name = "test", look = 1 }), "one at a time")
  local r
  repeat
    r = native.poll()
  until r
  assert(r.over == "done" and native.poll() == nil and wrong:find(r.own:sub(1, 7), 1, true))
  print(r.own)
elseif step == "second" then
  love.filesystem.write(
    "save-dawn.lua",
    St.text({ name = "V", party = { { id = 1, level = 1 } }, play = Play.count() })
  )
  local wrong = fetch()
  assert(not wrong, wrong)
  local out, why = Sync.run({ "dawn" })
  assert(out, why)
  assert(#out.added == 0 and #Saves.list("dawn") == 1)
  wrong = fetch()
  assert(not wrong, wrong)
else
  local wrong = fetch()
  assert(not wrong, wrong)
  assert(love.filesystem.getInfo("shared/live.txt"), "what was there is here")
end
