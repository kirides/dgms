-- The log and the bug report, on a file system in memory: luajit tests/test_log.lua
package.path = "./?.lua;" .. package.path
require("src.lang") -- reads its words before there is an invented file system
local files, broken = {}, false
local function guard()
  if broken then error("the disk is gone") end
end
love = {
  getVersion = function() return 12, 0, 0 end,
  system = { getOS = function() return "Linux" end },
  graphics = {
    getRendererInfo = function() return "OpenGL", "4", "x", "y" end,
    getDimensions = function() return 640, 360 end,
    getDPIScale = function() return 1 end,
  },
  filesystem = {
    getInfo = function(f)
      guard()
      return files[f] and { type = "file" } or nil
    end,
    read = function(f)
      guard()
      return files[f]
    end,
    write = function(f, s)
      guard()
      files[f] = s
      return true
    end,
    append = function(f, s)
      guard()
      files[f] = (files[f] or "") .. s
      return true
    end,
    createDirectory = function() return true end,
  },
}
local function again()
  package.loaded["src.log"] = nil
  local Log = require("src.log")
  return Log
end

-- each start rolls, three stay
for i = 1, 6 do
  local Log = again()
  Log.info("early", "before the start") -- is kept
  Log.start("run " .. i)
  Log.info("test", "%d of %s", i, "six")
  assert(not files["log.txt"]:find("of six"), "waits a moment")
  Log.update(5)
  assert(files["log.txt"]:find(i .. " of six") and files["log.txt"]:find("early"))
end
assert(files["log.txt"]:find("run 6") and files["logs/1.txt"]:find("run 5") and files["logs/3.txt"]:find("run 3"))
assert(not files["logs/4.txt"] and not files["logs/0.txt"])

-- the same warning over and over does not fill the disk; a long log rolls
local Log = again()
Log.start("")
for _ = 1, 1000 do
  Log.warn("loop", "the same")
end
local _, count = files["log.txt"]:gsub("the same\n", "")
assert(count == Log.SAME or count == 5, count)
Log.warn("odd", "100% %d %s") -- no format, no error
Log.warn("odd", "%d", "word")
for i = 1, 3000 do
  Log.warn("long", "%d %s", i, ("x"):rep(200))
end
assert(#files["log.txt"] <= Log.LARGEST and #files["logs/1.txt"] <= Log.LARGEST and files["log.txt"]:find("3000 x"))

-- no names of people
assert(Log.clean([[C:\Users\Jane Doe\ROMs\a.nds: no]]) == ".../a.nds: no")
assert(Log.clean("could not read /home/jane/roms/a.nds") == "could not read .../a.nds")
assert(Log.clean("/Users/jane/a.nds") == ".../a.nds")
assert(not Log.clean("content://com.android/tree/secret name"):find("tree"))
assert(Log.clean("src/ui/farmview.lua:381: attempt") == "src/ui/farmview.lua:381: attempt")

-- the last presses, oldest first
for i = 1, 100 do
  Log.press("p" .. i)
end
assert(Log.presses():match("^p61 ") and Log.presses():match(" p100$"))
Log.crash("src/x.lua:1: broken", "stack traceback:\n\tsrc/x.lua:1", "scenes: field")
assert(files["log.txt"]:find("CRASH game: src/x.lua:1: broken", 1, true) and files["log.txt"]:find("p99 p100", 1, true))

-- pcall with a note, all results come back
assert(select("#", Log.try("x", function(...) return ... end, nil, 2, nil)) == 4)
local ok, why = Log.try("x", function() error("bad", 0) end)
assert(not ok and why == "bad" and files["log.txt"]:find("WARN x: bad\nstack traceback", 1, true))

-- the report, also when hardly anything works
local App, Report = require("src.app"), require("src.report")
App.content = { game = { id = "dwds" }, slot = 2 }
App.state = { map = 7, pos = { 1, 2 }, party = { { id = 5, level = 9 } }, name = "Secret" }
local zip, name = Report.zip()
assert(name:match("^bug%-report%-%d+%-%d+%.zip$"))
local names = {}
for _, f in ipairs(require("src.archive").files(zip)) do
  names[#names + 1] = f.name
  names[f.name] = f.read()
end
assert(table.concat(names, " ") == "report.txt log.txt log-1.txt log-2.txt log-3.txt", table.concat(names, " "))
local about = names["report.txt"]
assert(about:find("place: 7 at 1,2", 1, true) and about:find("team: 5/9", 1, true) and not about:find("Secret"))
assert(#Report.text() < 40000 and Report.whole():find("--- log-3.txt", 1, true))
App.state = { party = 5, pos = 3, map = {} }
love.graphics = nil
assert(Report.zip():find("report.txt", 1, true))
broken = true
Log.warn("test", "nothing can be written")
assert(#Report.zip() > 100, "a report without files")
print("ok")
