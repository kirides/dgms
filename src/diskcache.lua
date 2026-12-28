-- Pictures the readers have made of a ROM, kept in the save folder: to read them there takes a fraction of the time and
-- of the memory. For devices with a slow processor or little memory; the ROM still has everything that is in here.
--   Disk.keeper(folder) -> keep   keep(name, make) -> what make() answers, from the disk if it is there
-- Without make it only looks there. make() gives a number, text, true, false, or a table of such; anything else is handed on and not kept. An error in it
-- is not kept either. All of a folder lie in one file, cache/<folder>/pictures.bin, which stays open: on the memory
-- card of a Vita opening a file takes 10 to 20 ms, reading from an open one very little. pictures.idx has a line
-- "<name> <first byte> <bytes>" for each, a later one counts; the line "#" says that there are no files of their own
-- beside it, as older versions made them. The folder may be deleted at any time.
local Log = require("src.log")
local Native = require("src.native")
local Writer = require("src.writer")
local Step = require("src.step")
local function settings() return require("src.settings") end -- not needed by tests without a game
local Disk = {}
local DIR = "cache"
local VERSION = 4 -- raise it when a reader makes something else of the same bytes
-- books: by folder { at = { [name] = { from, n } or bytes }, size, file, loose, new = { names },
-- queued = { [name of new] = true }, waiting = bytes, busy }; busy: the thread writes its files
local ready, books, broken = false, {}, false
local ENOUGH, REST = 512 * 1024, 1 -- what is new is written together: from so many bytes on, or after so many seconds
local MOST = 2 * 1024 * 1024 -- so many bytes of a folder may wait while the disk is slow
local due
Disk.patient = false -- what is new waits for the disk then; else it is not kept beyond MOST, and made anew another time
local BIN, IDX = "/pictures.bin", "/pictures.idx"
Disk.reads, Disk.writes = 0, 0
Disk.unpacking = 0 -- seconds of `reading` that were not spent on the memory card
Disk.slowest, Disk.slowSize = 0, 0 -- the longest single reading (s) and its bytes; whoever wants to know sets it back to 0
Disk.reading, Disk.writing = 0, 0 -- seconds that took, looking for what is not there included
local function clock() return love.timer and love.timer.getTime() or 0 end

local function fs() return love.filesystem end

-- Plain values as text: n<number>; t or f for true and false, s<length>:<bytes>, { key value key value ... }
local function pack(v, out)
  local kind = type(v)
  if kind == "number" then
    out[#out + 1] = ("n%.17g;"):format(v)
  elseif kind == "boolean" then
    out[#out + 1] = v and "t" or "f"
  elseif kind == "string" then
    out[#out + 1] = "s" .. #v .. ":"
    out[#out + 1] = v
  elseif kind == "table" and not getmetatable(v) then
    out[#out + 1] = "{"
    for k, x in pairs(v) do
      if not (pack(k, out) and pack(x, out)) then return false end
    end
    out[#out + 1] = "}"
  else
    return false
  end
  return true
end

function Disk.pack(v)
  local out = {}
  return pack(v, out) and table.concat(out) or nil
end

function Disk.unpack(s)
  local at = 1
  local function value()
    local c = s:sub(at, at)
    at = at + 1
    if c == "n" then
      local e = assert(s:find(";", at, true))
      local v = assert(tonumber(s:sub(at, e - 1)))
      at = e + 1
      return v
    elseif c == "s" then
      local e = assert(s:find(":", at, true))
      local n = assert(tonumber(s:sub(at, e - 1)))
      assert(e + n <= #s, "cut short")
      at = e + n + 1
      return s:sub(e + 1, e + n)
    elseif c == "t" or c == "f" then
      return c == "t"
    end
    assert(c == "{", "not a value")
    local t = {}
    while s:sub(at, at) ~= "}" do
      local k = value()
      t[k] = value()
    end
    at = at + 1
    return t
  end
  local v = value()
  assert(at == #s + 1, "too long")
  return v
end

local function clear(path)
  for _, name in ipairs(fs().getDirectoryItems(path)) do
    clear(path .. "/" .. name)
  end
  fs().remove(path)
end

-- Forgets what is kept of a game; without one, of all
function Disk.clear(game)
  Writer.wait()
  for _, book in pairs(books) do
    if book.file then book.file:close() end
  end
  books, due = {}, nil
  for _, name in ipairs(fs().getDirectoryItems(DIR)) do
    if not game or name == game or name:sub(1, #game + 1) == game .. "-" then clear(DIR .. "/" .. name) end
  end
end

-- What an older version made is of no use. It is only moved aside, which takes a moment, and deleted by a thread: before 2026-12-25 each picture
-- had a file of its own, some thousands, and the memory card of a Vita takes 60 to 130 ms to delete one. The game stood still for minutes.
local OLD = "cache-old" -- and a number
local SWEEP = [[
local base, stop, names = ...
require("love.filesystem")
require("love.timer")
local fs = love.filesystem
local function remove(path) return os.remove(base .. "/" .. path) end -- love.filesystem would keep the game waiting meanwhile
local function clear(path)
  for _, name in ipairs(fs.getDirectoryItems(path)) do
    if stop:getCount() > 0 then return end
    local p = path .. "/" .. name
    if not remove(p) then
      local info = fs.getInfo(p)
      if info and info.type == "directory" then
        clear(p)
      else
        fs.remove(p)
      end
    end
    love.timer.sleep(0.005) -- the game reads from the same card
  end
  if stop:getCount() == 0 and not remove(path) then fs.remove(path) end
end
for _, name in ipairs(names) do
  clear(name)
end
]]
local sweeper, halt

-- A new name for what is to be deleted
local function spare()
  local n = 1
  while fs().getInfo(OLD .. n) do
    n = n + 1
  end
  return OLD .. n
end

local function aside()
  if not (love.thread and fs().getSaveDirectory) or love._os == "Web" then return false end
  if not fs().getInfo(DIR) then return true end
  local base = fs().getSaveDirectory() .. "/"
  return os.rename(base .. DIR, base .. spare()) and not fs().getInfo(DIR) or false
end

-- Also what is left of the last time, when the game ended before all was gone
local function sweep()
  if sweeper or not (love.thread and fs().getSaveDirectory) then return end
  local names = {}
  for _, name in ipairs(fs().getDirectoryItems("")) do
    if name:match("^" .. OLD:gsub("%-", "%%-") .. "%d+$") then names[#names + 1] = name end
  end
  if #names == 0 then return end
  sweeper, halt = love.thread.newThread(SWEEP), love.thread.newChannel()
  sweeper:start(fs().getSaveDirectory(), halt, names)
  Log.info("cache", "old pictures are deleted in the background")
end

-- For the end of the game
function Disk.stop()
  if not sweeper then return end
  halt:push(true)
  sweeper:wait()
  sweeper = nil
end

local function begin()
  ready = true
  local file = DIR .. "/version"
  if fs().getInfo(file) and fs().read(file) == tostring(VERSION) then return sweep() end
  Step("old pictures: moving aside")
  if not aside() then Disk.clear() end
  Step("old pictures: done")
  fs().createDirectory(DIR)
  fs().write(file, tostring(VERSION))
  sweep()
end

-- Whether there are files of their own at all: each picture that is not known would be looked for among them. Engines of the Vita before
-- 2026-12-28 could not delete a folder, so one that had been emptied was taken for one with such files. Finding a name in it took 127 ms even
-- then, so there the two files also get a folder that never held thousands.
local function settle(folder)
  for _, name in ipairs(fs().getDirectoryItems(folder)) do
    if "/" .. name ~= BIN and "/" .. name ~= IDX then return false end
  end
  if love._os == "Vita" and fs().getSaveDirectory then
    local base, away = fs().getSaveDirectory() .. "/", spare()
    if os.rename(base .. folder, base .. away) then
      fs().createDirectory(folder)
      for _, file in ipairs({ BIN, IDX }) do
        os.rename(base .. away .. file, base .. folder .. file)
      end
    end
  end
  return fs().append(folder .. IDX, "#\n") and true or false
end

local function open(folder)
  local book = books[folder]
  if book then return book end
  book = { at = {}, loose = true, new = {}, queued = {}, waiting = 0 }
  books[folder] = book
  local list = fs().read(folder .. IDX)
  if not list then
    if not fs().getInfo(folder) then
      fs().createDirectory(folder)
      fs().write(folder .. IDX, "#\n")
      book.loose = false
    elseif settle(folder) then
      book.loose = false
    end
    return book
  end
  for line in list:gmatch("([^\n]*)\n") do
    local name, from, n = line:match("^(%S+) (%d+) (%d+)$")
    if name then
      book.at[name] = { tonumber(from), tonumber(n) }
    elseif line == "#" then
      book.loose = false
    end
  end
  if book.loose and settle(folder) then book.loose = false end
  return book
end

local function shut(book)
  if book.file then book.file:close() end
  book.file = nil
end

-- The bytes of one, nil if they are not there
local function bytes(folder, book, name)
  local at = book.at[name]
  if not at then return book.loose and fs().read(folder .. "/" .. name) or nil end
  if type(at) == "string" then return at end -- not written yet
  if book.busy then Writer.wait() end
  for _ = 1, 2 do -- a file that was open while the device slept may have to be opened again
    if not book.file then
      book.file = (fs().openFile or fs().newFile)(folder .. BIN, "r")
      if not book.file then return nil end
    end
    local ok, s = pcall(function() return book.file:seek(at[1]) and book.file:read(at[2]) end)
    if ok and s and #s == at[2] then return s end
    shut(book)
  end
end

-- Writes what is new, all of it at once. later: on the thread of src/writer.lua; until then it is read from memory.
local function flush(folder, book, later)
  if later and book.busy then -- one after the other
    due = clock() + REST
    return
  end
  if not later then Writer.wait() end
  if #book.new == 0 or broken then return end
  shut(book) -- not open twice at the same time
  fs().createDirectory(folder)
  local info, data, lines = fs().getInfo(folder .. BIN), {}, {}
  local from, places = info and info.size or 0, {}
  for i, name in ipairs(book.new) do
    data[i] = book.at[name]
    places[name] = { from, #data[i] }
    lines[i] = ("%s %d %d\n"):format(name, from, #data[i])
    from = from + #data[i]
  end
  local names = book.new
  book.new, book.queued, book.waiting, book.busy = {}, {}, 0, true
  Writer.append({ folder .. BIN, table.concat(data), folder .. IDX, table.concat(lines) }, function(ok, why)
    book.busy = nil
    if not ok then -- no room: the game goes on without
      broken = true
      Log.warn("cache", "%s not written: %s", folder, tostring(why))
      return
    end
    for i, name in ipairs(names) do
      if book.at[name] == data[i] then book.at[name] = places[name] end -- else it was made anew meanwhile
    end
  end)
  if not later then Writer.wait() end
end

-- later: as above. Else all is written when this returns.
function Disk.flush(later)
  due = nil
  local start = clock()
  for folder, book in pairs(books) do
    flush(folder, book, later)
  end
  Disk.writing = Disk.writing + clock() - start
end

-- Once for each frame
function Disk.update()
  if due and clock() >= due then Disk.flush(true) end
end

local function add(folder, book, name, s, patient)
  if book.busy and book.waiting + #s > (patient and ENOUGH or MOST) then
    if not patient then return end
    Writer.wait()
  end
  if not book.queued[name] then
    book.new[#book.new + 1], book.queued[name] = name, true
  end
  book.at[name], book.waiting, due = s, book.waiting + #s, clock() + REST
  if book.waiting >= ENOUGH then flush(folder, book, true) end
end

local function read(folder, name)
  local start = clock()
  local book = open(folder)
  local s = bytes(folder, book, name)
  local ok, v, there = true, nil, clock()
  if s and there - start > Disk.slowest then
    Disk.slowest, Disk.slowSize = there - start, #s
  end
  if s then
    ok, v = pcall(function()
      if Native.there then return Native.call("unbake", s) end
      return Disk.unpack(love.data.decompress("string", "lz4", s))
    end)
  end
  local ended = Native.apart() and there or clock() -- a task may have waited in between
  Disk.reading, Disk.unpacking = Disk.reading + ended - start, Disk.unpacking + ended - there
  if not s then return nil end
  if ok then
    Disk.reads = Disk.reads + 1
    return v
  end
  Log.warn("cache", "%s/%s is damaged and made anew", folder, name) -- as after a loss of power
  return nil
end

local function write(folder, name, v)
  local start = clock()
  local s
  if Native.there then
    s = Native.call("bake", v)
  else
    s = Disk.pack(v)
    s = s and love.data.compress("string", "lz4", s, 1) -- 9 takes ten times as long
  end
  if not s then return end
  add(folder, open(folder), name, s, Disk.patient)
  Disk.writes = Disk.writes + 1
  Disk.writing = Disk.writing + clock() - start
end

-- Steps that bring what older versions of this game kept as files of their own into the one file. Each is a function.
function Disk.moves(game)
  local out = {}
  if not Disk.on() then return out end
  if not ready then begin() end
  for _, name in ipairs(fs().getDirectoryItems(DIR)) do
    local folder = DIR .. "/" .. name
    if (name == game or name:sub(1, #game + 1) == game .. "-") and open(folder).loose then
      local files = {}
      for _, file in ipairs(fs().getDirectoryItems(folder)) do
        if "/" .. file ~= BIN and "/" .. file ~= IDX then files[#files + 1] = file end
      end
      for _, file in ipairs(files) do
        out[#out + 1] = function()
          local book = open(folder)
          local s = not book.at[file] and fs().read(folder .. "/" .. file)
          if s then add(folder, book, file, s, true) end
        end
      end
      out[#out + 1] = Disk.flush
      for _, file in ipairs(files) do -- only when all is in its new place
        out[#out + 1] = function()
          if not broken then fs().remove(folder .. "/" .. file) end
        end
      end
      out[#out + 1] = function()
        Writer.wait()
        if not broken and fs().append(folder .. IDX, "#\n") then open(folder).loose = false end
      end
    end
  end
  return out
end

function Disk.on() return love ~= nil and love.data ~= nil and not broken and settings().diskCache end

function Disk.keeper(folder)
  folder = DIR .. "/" .. folder
  return function(name, make)
    if not Disk.on() then return make and make() end
    if not ready then begin() end
    local v = read(folder, name)
    if v == nil and make then
      v = make()
      if v ~= nil then write(folder, name, v) end
    end
    return v
  end
end

-- Bytes that are kept of a game
function Disk.size(game)
  local sum = 0
  for _, folder in ipairs(fs().getDirectoryItems(DIR)) do
    if folder == game or folder:sub(1, #game + 1) == game .. "-" then
      for _, name in ipairs(fs().getDirectoryItems(DIR .. "/" .. folder)) do
        local info = fs().getInfo(DIR .. "/" .. folder .. "/" .. name)
        sum = sum + (info and info.size or 0)
      end
    end
  end
  return sum
end

return Disk
