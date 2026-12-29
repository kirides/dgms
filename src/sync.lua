-- Cross-save: the same playthroughs on several devices, by way of a folder that something else keeps equal on all of
-- them: Syncthing, or on the Vita the client in tools/syncthing. How it works for the player: docs/crosssave.md.
--
-- In the folder (src/syncfolder.lua) every file is written by one device only, so nothing there can collide:
--   <device>.dwsync                      what that device has: "return { format, name, stamp, plays, gone }"
--     plays[id] = { game, by, file, name, time, saved }    see src/playthrough.lua for id and by
--     gone[id] = by                      deleted everywhere, up to that version
--   <device>-<id>-<n>.dwsave             a save as src/saves.lua exports it; never changed, a later one has a new name
-- Each device offers all it has, also what came from others. A file that is not there never deletes anything.
-- All of it happens when the player asks for it in the launcher (S.run), in both directions, and only then the folder is
-- open. What was in a slot becomes a backup.
-- What lies in the folder may come from anybody: it is read by Saves.parse and never run.
local Log = require("src.log")
local Play = require("src.playthrough")
local Folder = require("src.syncfolder")
local St = require("src.state")
local Saves = require("src.saves")
local S = {}
local FILE = "cross-save.lua" -- folder, peer, skip = { [id] = true }, gone, stamp, next, sent = { [id] = own number }: only of this device
local ENDING = ".dwsync"
local conf, own -- own: what this device's list says

local function fs() return love.filesystem end

local function config()
  if conf then return conf end
  local text = fs().getInfo(FILE) and fs().read(FILE)
  conf = text and Saves.read(text, 1) or {}
  for _, k in ipairs({ "skip", "gone" }) do
    if type(conf[k]) ~= "table" then conf[k] = {} end
  end
  return conf
end

local function keep() return fs().write(FILE, St.text(conf)) and true or false end

-- The folder the player has chosen, or nil
function S.folder()
  local f = config().folder
  return type(f) == "string" and f ~= "" and f or nil
end

-- path: of a folder that is there, nil: no cross-save. Returns true, or nil and the id of the sentence why not.
function S.set(path)
  if path then
    local ok, why = Folder.open(path)
    if not ok then return nil, why end
    Folder.close()
    if path ~= S.folder() and Folder.strange(path) then return nil, "sync.strange" end
  end
  -- the engine's client knows what was in the folder: all of that would seem to be deleted (src/syncvita.lua)
  if path ~= S.folder() then fs().remove("syncthing/files.txt") end
  config().folder = path
  return keep() or nil, "sync.notkept"
end

-- Where there is no Syncthing on this device: the one the engine talks to, { id, host, port } (src/syncvita.lua)
function S.peer()
  local p = config().peer
  if type(p) == "table" and type(p.id) == "string" and type(p.host) == "string" and type(p.port) == "number" then
    return p
  end
end

function S.setPeer(p)
  config().peer = { id = p.id, host = p.host, port = p.port }
  return keep()
end

local SYSTEMS = { Vita = "PS Vita", ["OS X"] = "Mac" }
function S.name()
  local os = love._os or love.system and love.system.getOS() or "?"
  return ("%s (%s)"):format(SYSTEMS[os] or os, Play.device():sub(1, 4):upper())
end

-- Reading ---------------------------------------------------------------------

local function word(v, else_) return type(v) == "string" and #v < 200 and v or else_ end
local function number(v) return type(v) == "number" and v or 0 end

-- What a device says about itself, or nil
local function listOf(device)
  local text = Folder.read(device .. ENDING)
  local data = text and Saves.read(text, 1)
  if not data then return nil end
  local out =
    { device = device, stamp = word(data.stamp), name = word(data.name, device:sub(1, 4)), plays = {}, gone = {} }
  for id, p in pairs(type(data.plays) == "table" and data.plays or {}) do
    local play = type(p) == "table" and Play.read({ id = id, by = p.by, format = p.format })
    if play and type(p.n) == "number" and word(p.game) then
      out.plays[id] = {
        id = id,
        by = play.by,
        format = play.format,
        game = p.game,
        n = p.n,
        file = ("%s-%s-%d.%s"):format(device, id, p.n, Saves.ENDING),
        name = word(p.name, "?"),
        time = number(p.time),
        saved = number(p.saved),
        from = out.name,
      }
    end
  end
  for id, by in pairs(type(data.gone) == "table" and data.gone or {}) do
    local play = Play.read({ id = id, by = by })
    if play then out.gone[id] = play.by end
  end
  return out
end

local function devices()
  local out = {}
  for _, name in ipairs(Folder.names()) do
    local device = name:match("^(%x+)%" .. ENDING .. "$")
    if Play.isId(device) and device ~= Play.device() then
      local list = listOf(device)
      if list then
        out[#out + 1] = list
      else
        Log.warn("sync", "%s cannot be read", name)
      end
    end
  end
  table.sort(out, function(a, b) return a.device < b.device end)
  return out
end

-- The save another device offers, or nil when it is not here yet or damaged
local function fetch(p)
  local text = Folder.read(p.file)
  local game, data = nil, nil
  if text then
    game, data = Saves.parse(text)
  end
  local play = game == p.game and Play.read(data.play)
  if not play or play.id ~= p.id or Play.compare(play.by, p.by) ~= "same" or #data.party == 0 then return nil end
  return data
end

-- Slots -----------------------------------------------------------------------

local function read(save)
  local ok, data = pcall(function() return fs().load(save.file)() end)
  return ok and type(data) == "table" and data or nil
end

local function put(id, slot, data) return fs().write(St.file(id, slot), St.text(data)) and true or false end

-- What this device has: { [id] = { save, data, play } }
local function mine(games)
  local out = {}
  for _, game in ipairs(games) do
    for _, save in ipairs(Saves.list(game)) do
      local data = read(save)
      if data then
        local play = Play.saved(data)
        if out[play.id] then -- somebody has copied the file: from now on one of its own
          play = { id = Play.unique(), by = { [Play.device()] = 1 }, format = play.format }
          data.play = play
          if not (Saves.keep(game, save.slot) and put(game, save.slot, data)) then play = nil end
        end
        if play then
          data.play = play
          out[play.id] = { game = game, save = save, slot = save.slot, data = data, play = play }
        end
      end
    end
  end
  return out
end

-- Writing ---------------------------------------------------------------------

local function writeList()
  local c = config()
  -- both are kept: should the game end between the two files, the list is still known as ours
  c.next = Play.unique()
  if not keep() then return false end
  local text = St.text({ format = 1, name = S.name(), stamp = c.next, plays = own.plays, gone = c.gone })
  if not Folder.write(Play.device() .. ENDING, text) then return false end
  c.stamp, c.sent = c.next, {}
  for id, p in pairs(own.plays) do
    c.sent[id] = p.by[Play.device()]
  end
  return keep()
end

local function entry(game, play, data)
  return {
    game = game,
    by = play.by,
    format = play.format,
    n = Play.sum(play.by),
    name = word(data.name),
    time = number(data.time),
    saved = number(data.saved),
  }
end

local function nameOf(id, n) return ("%s-%s-%d.%s"):format(Play.device(), id, n, Saves.ENDING) end

local function known()
  own = own or listOf(Play.device()) or { plays = {} }
  return own
end

-- Offers one save. Returns whether the list has to be written, or nil when there is no room or no right to.
local function offer(game, play, data, text)
  local e, old = entry(game, play, data), known().plays[play.id]
  if old and Play.compare(old.by, e.by) == "same" and Folder.has(nameOf(play.id, e.n)) then return false end
  if not Folder.write(nameOf(play.id, e.n), Saves.pack(game, text)) then return nil end
  own.plays[play.id] = e
  return true
end

-- Files of this device that its list does not name any more
local function tidy()
  local want = {}
  for id, p in pairs(own.plays) do
    want[nameOf(id, p.n)] = true
  end
  for _, name in ipairs(Folder.names()) do
    if
      name:match("^%x+%-%x+%-%d+%." .. Saves.ENDING .. "$")
      and name:sub(1, 32) == Play.device()
      and not want[name]
    then
      Folder.remove(name)
    end
  end
end

-- All that is in the slots. Returns whether it could be written.
local function publish(have)
  local changed = not Folder.has(Play.device() .. ENDING)
  for id, m in pairs(have) do
    local new = offer(m.game, m.play, m.data, St.text(m.data))
    if new == nil then return false end
    changed = changed or new
  end
  for id in pairs(known().plays) do
    if not have[id] then
      own.plays[id], changed = nil, true
    end
  end
  if S.changed or changed then
    if not writeList() then return false end
    S.changed = nil
    tidy()
  end
  return true
end

-- In the launcher --------------------------------------------------------------

-- Whether the save folder was copied to a second device with this device's id, or an old copy of it was put back. Then
-- this device goes on under a new id. What it has saved since the last time counts for that one: the other may have used
-- the same numbers for something else.
local function twin(have)
  local c, list = config(), listOf(Play.device())
  if not list or list.stamp == c.stamp or list.stamp == c.next then return end
  local before = Play.device()
  Log.warn("sync", "another device writes as %s", before)
  Play.device(true)
  own = nil
  for id, m in pairs(have) do
    local n, sent = m.play.by[before] or 0, type(c.sent) == "table" and tonumber(c.sent[id]) or 0
    if n > sent then
      m.play.by[before], m.play.by[Play.device()] = sent > 0 and sent or nil, n - sent
      if Saves.keep(m.game, m.slot) then put(m.game, m.slot, m.data) end
    end
  end
end

local function dead(gone, id, by)
  for _, g in ipairs(gone) do
    if g[id] then
      local c = Play.compare(g[id], by)
      if c == "newer" or c == "same" then return true end
    end
  end
  return false
end

-- Compares the slots with what the others offer and takes what is later. games: ids of the games there are. Returns
--   { devices = names, taken, added, removed = saves, waiting = { [id] = p }: known to be later but not here yet,
--     conflicts = { { id, game, slot, mine = data, p, theirs = data } }, others = p that were deleted only here,
--     newer = p of a later version of the game }; or nil and the id of the sentence why not.
local function look(games)
  own = nil
  local out =
    { devices = {}, taken = {}, added = {}, removed = {}, waiting = {}, conflicts = {}, others = {}, newer = {} }
  local c, have, there = config(), mine(games), {}
  for _, g in ipairs(games) do
    there[g] = true
  end
  twin(have)
  local lists, gone = devices(), { c.gone }
  for i, d in ipairs(lists) do
    out.devices[i], gone[i + 1] = d.name, d.gone
  end
  for id, m in pairs(have) do
    if dead(gone, id, m.play.by) and next(m.play.by) then
      if Saves.remove({ id = m.game, slot = m.slot, file = St.file(m.game, m.slot) }) then
        out.removed[#out.removed + 1], have[id] = m, nil
      end
    end
  end
  local function take(p, m)
    local data = fetch(p)
    if not data then
      out.waiting[p.id] = p
      return
    end
    if not m then
      local slot = Saves.free(p.game)
      if put(p.game, slot, data) then
        m = { game = p.game, slot = slot, data = data, play = Play.read(data.play) }
        out.added[#out.added + 1], have[p.id] = m, m
      end
      return
    end
    local how = Play.compare(p.by, m.play.by)
    local equal = Play.print(data) == Play.print(m.data)
    if how == "both" and not equal then
      out.conflicts[#out.conflicts + 1] =
        { id = p.id, game = p.game, slot = m.slot, mine = m.data, theirs = data, p = p }
      return
    end
    data.play = { id = p.id, by = Play.merge(p.by, m.play.by), format = data.play.format }
    if Saves.keep(m.game, m.slot) and put(m.game, m.slot, data) then
      m.data, m.play = data, data.play
      if not equal then out.taken[#out.taken + 1] = m end
    end
  end
  local offers = {}
  for _, d in ipairs(lists) do
    for id, p in pairs(d.plays) do
      if there[p.game] and not dead(gone, id, p.by) then
        offers[id] = offers[id] or {}
        table.insert(offers[id], p)
      end
    end
  end
  for id, list in pairs(offers) do
    local asked = false
    for _, p in ipairs(list) do
      local m, late = have[id], false
      for _, q in ipairs(list) do -- a device that has not looked for a while: only the latest ones count
        late = late or Play.compare(q.by, p.by) == "newer"
      end
      local how = m and Play.compare(p.by, m.play.by) or "newer"
      if late or asked or m and m.game ~= p.game or how == "same" or how == "older" then
        -- nothing new, or one question after the other
      elseif p.format > Play.FORMAT then
        out.newer[#out.newer + 1], asked = p, true
      elseif not m and c.skip[id] then
        out.others[#out.others + 1], asked = p, true
      else
        local n = #out.conflicts
        take(p, m)
        asked = #out.conflicts > n
      end
    end
  end
  for id, p in pairs(out.waiting) do -- another device had it as well
    local how = have[id] and Play.compare(p.by, have[id].play.by)
    if how == "same" or how == "older" then out.waiting[id] = nil end
  end
  if not publish(have) then return nil, "sync.notwritten" end
  return out
end

-- Both directions at once. The folder is let go of whatever happens.
function S.run(games)
  local folder = S.folder()
  if not folder then return nil, "sync.nofolder" end
  local open, why = Folder.open(folder)
  if not open then return nil, why end
  local ok, out, wrong = Log.try("sync", look, games)
  Folder.close()
  if not ok then return nil, "sync.failed" end
  return out, wrong
end

-- Both were played on. theirs: whether that of the other device goes on in this slot. The one not chosen becomes a
-- playthrough of its own, on all devices after the next S.run. Returns the slot of that one, or nil.
function S.settle(conflict, theirs)
  local c = conflict
  local a, b = c.mine, c.theirs
  if theirs then
    a, b = b, a
  end
  local by = Play.merge(c.mine.play.by, c.theirs.play.by)
  if not Saves.keep(c.game, c.slot) then return nil end
  local slot = Saves.add(c.game, b)
  if not slot then return nil end
  a.play = Play.count({ id = c.id, by = by })
  return put(c.game, c.slot, a) and slot or nil
end

-- Before a save is deleted. everywhere: also on the other devices; else it only stays away from this one.
function S.forget(save, everywhere)
  local data = read(save)
  if not (S.folder() and data) then return end
  local play, c = Play.saved(data), config()
  if everywhere then
    c.gone[play.id] = play.by
    S.changed = true
  else
    c.skip[play.id] = true
  end
  keep()
end

-- One that was deleted only here comes back with the next S.run.
function S.want(id)
  config().skip[id] = nil
  return keep()
end

-- For tests: as if the game had just begun
function S.reset()
  conf, own, S.changed = nil, nil, nil
end

return S
