-- Writing on a thread (src/writer.lua), with the log and the picture cache on top: luajit tests/test_writer.lua
-- The threads here are made up and only work when they are told to, or when somebody waits for them.
package.path = "./?.lua;" .. package.path
local files, full, opened, started, workers = {}, false, 0, 0, {}

local function work(n) -- lets each thread do so many steps
  for _ = 1, n or 1 do
    for _, w in ipairs(workers) do
      if coroutine.status(w) ~= "dead" then assert(coroutine.resume(w)) end
    end
  end
end
local function channel()
  local list, c = {}, {}
  function c.push(_, v) list[#list + 1] = v end
  function c.pop() return table.remove(list, 1) end
  function c.getCount() return #list end
  function c.demand(_, seconds)
    if seconds then -- the game waits
      if #list == 0 then work() end
      return table.remove(list, 1)
    end
    repeat
      coroutine.yield()
    until #list > 0
    return table.remove(list, 1)
  end
  return c
end
local threads = {
  newChannel = channel,
  newThread = function(code)
    local t = {}
    local co
    function t.start(_, ...)
      local args = { ... }
      started = started + 1
      co = coroutine.create(function()
        local loaded = package.loaded["love.filesystem"]
        package.loaded["love.filesystem"] = true
        local f = assert(loadstring(code))
        package.loaded["love.filesystem"] = loaded or true
        f(unpack(args))
      end)
      workers[#workers + 1] = co
    end
    function t.isRunning() return coroutine.status(co) ~= "dead" end
    function t.wait()
      while t.isRunning() do
        work()
      end
    end
    return t
  end,
}
local now = 0
love = {
  thread = threads,
  timer = { getTime = function() return now end },
  data = {
    compress = function(_, _, s) return "z" .. s end,
    decompress = function(_, _, s) return s:sub(2) end,
  },
  filesystem = {
    getInfo = function(p) return files[p] and { type = "file", size = #files[p] } or nil end,
    read = function(p) return files[p] end,
    write = function(p, s)
      files[p] = s
      return true
    end,
    append = function(p, s)
      assert(opened == 0 or not p:find("pictures"), "never written while it is open")
      if full and p ~= "log.txt" then return false, "disk full" end
      files[p] = (files[p] or "") .. s
      return true
    end,
    newFile = function(p)
      if not files[p] then return nil end
      local at, file = 0, {}
      opened = opened + 1
      function file.seek(_, n)
        at = n
        return true
      end
      function file.read(_, n) return files[p]:sub(at + 1, at + n) end
      function file.close() opened = opened - 1 end
      return file
    end,
    remove = function(p) files[p] = nil end,
    createDirectory = function() return true end,
    getDirectoryItems = function() return {} end,
  },
}

local Writer = require("src.writer")
local said = {}
local function say(name)
  return function(fine, why) said[#said + 1] = name .. (fine and "" or " " .. why) end
end

-- In order, and nobody waits
Writer.append({ "a", "1", "b", "x" }, say("one"))
Writer.append({ "a", "2" }, say("two"))
assert(not files.a and #said == 0)
Writer.update()
work(2)
assert(files.a == "1" and files.b == "x" and #said == 0, "it is told in update()")
Writer.update()
assert(table.concat(said, ",") == "one")
Writer.wait()
assert(files.a == "12" and table.concat(said, ",") == "one,two")
-- An error: what follows in the same call is left out, the next call is not
full = true
Writer.append({ "a", "3", "b", "y" }, say("three"))
Writer.wait()
full = false
Writer.append({ "a", "4" }, function()
  Writer.append({ "a", "5" })
  Writer.wait() -- in a call of its own
end)
Writer.wait()
assert(files.a == "1245" and files.b == "x" and said[3] == "three disk full")
Writer.stop()
Writer.append({ "a", "6" })
Writer.stop()
assert(files.a == "12456" and started == 2, "begins again")

-- The log: what is not urgent waits for nobody, a warning comes after it
package.loaded["src.settings"] = { diskCache = true }
local Log = require("src.log")
Log.start("test")
Log.info("x", "first")
Log.update(5)
assert(not files["log.txt"]:find("first"))
Log.warn("x", "second")
assert(files["log.txt"]:find("first\n.*second\n"))
Log.info("x", "third")
Log.update(5)
Log.info("x", "fourth")
Log.crash("fifth")
assert(files["log.txt"]:find("third\n.*fourth\n.*fifth\n"))

-- The pictures: read while they are written, made anew meanwhile, and a full disk
local Disk = require("src.diskcache")
local keep, BIN = Disk.keeper("dawn"), "cache/dawn/pictures.bin"
local function text(s)
  return function() return s end
end
local function never() error("it is there") end
keep("a", text("A"))
now = 2
Disk.update()
assert(not files[BIN] and keep("a", never) == "A", "from memory while it is written")
keep("b", text("B"))
now = 4
Disk.update() -- does not wait for the first
assert(not files[BIN])
work(2)
Writer.update()
now = 6
Disk.update()
assert(#files[BIN] == 5 and keep("b", never) == "B" and keep("a", never) == "A")
assert(#files[BIN] == 10 and opened == 1, "a file is read when all is written")
Disk.flush()
Writer.update()
assert(keep("b", never) == "B")
assert(files["cache/dawn/pictures.idx"]:match("a 0 5\nb 5 5\n$"), files["cache/dawn/pictures.idx"])
for i = 1, 40 do
  keep("n" .. i, text(("x"):rep(i)))
  now = now + (i % 3)
  Disk.update()
  if i % 4 == 0 then work() end
  Writer.update()
  assert(keep("n" .. math.ceil(i / 2), never) == ("x"):rep(math.ceil(i / 2)))
end
Disk.flush()
package.loaded["src.diskcache"], opened = nil, 0
Disk = require("src.diskcache")
local later = Disk.keeper("dawn")
for i = 1, 40 do
  assert(later("n" .. i, never) == ("x"):rep(i), "another run finds them")
end
-- A slow disk: up to 2 MB wait, then one is left out, but not when it is to have all
local slow = ("s"):rep(400 * 1024)
for i = 1, 9 do
  later("slow" .. i, text(slow .. i))
end
for i = 1, 6 do
  assert(later("slow" .. i, never) == slow .. i)
end
assert(later("slow9") == nil and not files[BIN]:find(slow, 1, true), "the game has not waited")
Disk.flush()
assert(later("slow1", never) == slow .. 1 and later("slow6", never) == slow .. 6)
Disk.patient = true
for i = 9, 20 do
  later("slow" .. i, text(slow .. i))
end
Disk.patient = false
Disk.flush()
for i = 9, 20 do
  assert(later("slow" .. i, never) == slow .. i)
end
later("large", text(("y"):rep(600 * 1024)))
Disk.clear("dawn")
assert(opened == 0)
full = true
later("last", text("L"))
now = now + 9
Disk.update()
assert(later("last", never) == "L")
Writer.wait()
assert(not Disk.on() and later("last", text("M")) == "M", "goes on without it")
full = false
assert(Log.files()[1][2]:find("not written: disk full", 1, true))
Writer.stop()

-- Without threads, or where one cannot be had
for _, made in ipairs({ false, { newThread = error, newChannel = channel } }) do
  love.thread, package.loaded["src.writer"], files.c = made or nil, nil, nil
  local W = require("src.writer")
  W.append({ "c", "1", "c", "2" }, say("done"))
  assert(files.c == "12" and said[#said] == "done")
  W.update()
  W.wait()
  W.stop()
end

-- A thread that never answers: the game goes on after a few seconds, and all else is written at once
do
  local silent = { push = function() end, getCount = function() return 0 end }
  function silent.demand(_, s) now = now + s end
  love.thread = {
    newChannel = function() return silent end,
    newThread = function()
      return { start = function() end, isRunning = function() return true end }
    end,
  }
  package.loaded["src.writer"], files.c = nil, nil
  local W, told, begun = require("src.writer"), nil, now
  W.append({ "c", "1" }, function(fine, why) told = not fine and why end)
  W.wait()
  assert(told and now - begun > 4 and now - begun < 7 and W.stuck)
  W.append({ "c", "2" }, say("done"))
  assert(files.c == "2")
  W.stop()
end
-- The Vita does without it
love._os, package.loaded["src.writer"], files.c = "Vita", nil, nil
love.thread = { newThread = function() error("no thread") end }
require("src.writer").append({ "c", "1" })
assert(files.c == "1")
print("ok")
