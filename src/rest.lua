-- A phone may end the game at any time while another app is in front. So the game is written to a file of its own when
-- it goes out of sight, and the next start goes on from there. This is no save: the slots stay as they are, and the
-- file is gone once it was used, when the player comes back in time, and when he leaves for the launcher.
-- After an error the same file is written on every system, so that little is lost.
-- A talk, a scene or a battle cannot be kept; the game then goes on from the moment before it.
local App = require("src.app")
local St = require("src.state")
local Scenes = require("src.core.scenes")
local R = { on = love ~= nil and love._os == "Android", FILE = "rest.lua" }
local last -- the text for the file, from before what plays now
local AGAIN = 30 -- s: an error so soon after going on may come from the state itself
local since -- when the game went on from the file

local function text(begin)
  local c = App.content
  local copy = St.copy(App.state, App.content)
  copy.begin = begin
  return St.text({ game = c.game.id, slot = c.slot, state = copy })
end

local function plays() return App.state and App.content and not App.content.demo and not App.content.trial end

-- Before something that cannot be kept begins. begin: { map, trigger } when that is the arrival at a place
function R.mark(field, begin)
  if not plays() or field.pane then return end
  if field.map then field:remember() end
  last = text(begin)
end

-- The field, when nothing plays that cannot be kept
local function idle()
  local field = Scenes.stack[1]
  if not (field and field.remember and field.events and not field.events.busy) then return nil end
  for _, s in ipairs(Scenes.stack) do
    if s.enemies then return nil end
  end
  return field
end

function R.hide()
  if not R.on or not plays() then return end
  local field = idle()
  if field then R.mark(field) end
  if last then love.filesystem.write(R.FILE, last) end
end

function R.show()
  if R.on and App.state and love.filesystem.getInfo(R.FILE) then love.filesystem.remove(R.FILE) end
end

-- After an error. Returns whether the next start goes on from shortly before it.
function R.crash()
  if not plays() or since and os.time() - since < AGAIN then return false end
  local field = idle()
  if field then R.mark(field) end
  return last ~= nil and love.filesystem.write(R.FILE, last) and true or false
end

function R.drop()
  last = nil
  if love.filesystem.getInfo(R.FILE) then love.filesystem.remove(R.FILE) end
end

-- What to go on with: { game, slot, state } or nil. The file goes first, so that it cannot stop the game twice.
function R.take()
  if not love.filesystem.getInfo(R.FILE) then return nil end
  local ok, data = pcall(function() return love.filesystem.load(R.FILE)() end)
  last = love.filesystem.read(R.FILE)
  love.filesystem.remove(R.FILE)
  if ok and type(data) == "table" and type(data.state) == "table" then
    since = os.time()
    return data
  end
  last = nil
end

return R
