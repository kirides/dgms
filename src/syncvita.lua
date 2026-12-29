-- Cross-save on a device Syncthing does not run on, the PS Vita: the engine speaks its language (tools/vita/sync.cpp,
-- tools/syncthing) and makes the folder equal with that of one device in the same network. Only when the player asks for
-- it, before the saves are read and after they were written (src/ui/syncbox.lua).
local T = require("src.lang").text
local Input = require("src.core.input")
local Log = require("src.log")
local Sync = require("src.sync")
local V = {}
V.FOLDER = "dgms-saves" -- the ID the folder has to have in Syncthing
local HOME = "syncthing" -- in the save folder: the key of this device
local LOOK = 6000 -- ms

local native
local function engine()
  if native == nil then
    local ok, m = pcall(require, "dgms.sync")
    native = ok and type(m) == "table" and m.begin and m or false
  end
  return native
end

function V.available() return engine() and true or false end

-- Letters and numbers in groups of seven: the first is enough to tell two devices apart, and Syncthing shows it as well
local function short(id) return tostring(id):sub(1, 7) end

-- Runs it while the launcher goes on. text: what is said meanwhile; done(result)
local function run(title, what, text, done)
  local fs = love.filesystem
  fs.createDirectory(HOME)
  what.home, what.name = fs.getSaveDirectory() .. "/" .. HOME, Sync.name()
  if not engine().begin(what) then return done({ over = "failed", why = "busy" }) end
  local result
  title.job = {
    game = {},
    step = function(job)
      if job.stop and not job.told then
        job.told = true
        engine().stop()
      end
      result = engine().poll()
      return result ~= nil
    end,
    over = function()
      title:say(nil)
      if result.over ~= "done" then Log.info("sync", "%s %s", result.over, result.why) end
      done(result)
    end,
  }
  title:say(text .. "\n" .. T("sync.stop", Input.tell("secondary")))
end

function V.about()
  local p = Sync.peer()
  return p and T("sync.peer", short(p.id)) or T("sync.nopeer")
end

-- Which device to talk to: those that answer in this network. back(title): what comes afterwards
function V.choose(title, back)
  run(title, { look = LOOK }, T("sync.looking"), function(r)
    if r.over ~= "done" then return title:say(T("sync.broken", r.why), true) end
    local rows = {}
    for i, d in ipairs(r.devices) do
      rows[i] = {
        label = short(d.id),
        right = d.host,
        act = function()
          Sync.setPeer(d)
          back(title)
        end,
      }
    end
    if #rows == 0 then rows[1] = { label = T("sync.lookagain"), act = function() V.choose(title, back) end } end
    title:ask(T("sync.device"), T(#r.devices > 0 and "sync.found" or "sync.nobody"), rows)
  end)
end

-- Makes the folder equal. done(wrong): a sentence when it did not work
function V.fetch(title, done)
  local p = Sync.peer()
  if not p then return done(T("sync.nopeer")) end
  local what = { id = p.id, host = p.host, port = p.port, folder = V.FOLDER, dir = Sync.folder() }
  run(title, what, T("sync.talking", short(p.id)), function(r)
    if r.host ~= "" and (r.host ~= p.host or r.port ~= p.port) and r.over ~= "offline" then
      Sync.setPeer({ id = p.id, host = r.host, port = r.port })
    end
    if r.over == "done" then return done() end
    if r.over == "stopped" then return title:say(T("sync.stopped")) end
    if r.over == "stranger" or r.over == "unshared" or r.over == "stuck" then
      return done(T("sync." .. r.over, short(r.own), V.FOLDER, short(p.id)))
    end
    done(r.over == "failed" and T("sync.broken", r.why) or T("sync.offline", short(p.id)))
  end)
end

return V
