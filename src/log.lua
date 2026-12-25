-- What the game notes for looking into faults: log.txt in the save folder. At every start, and when it gets long, it
-- becomes logs/1.txt, the one before that 2 and so on; Log.KEEP of them stay. Nothing of this ever leaves the device by
-- itself: a player sends it with a bug report (src/report.lua).
--   Log.info("save", "slot %d", 2)   what happens; written with the next line that matters, or after a moment
--   Log.warn("mod", ...)             something did not work, and the game goes on; written at once
--   Log.crash(message, trace)        the game stops here
-- No folders and no names of players in it: Log.clean() takes them out of paths.
local Writer = require("src.writer")
local Log = { FILE = "log.txt", KEEP = 3, LARGEST = 256 * 1024, on = false }
local WAIT = 3 -- s until lines are written that are not urgent
local PRESSES = 40 -- so many of the last presses stand in a crash
local SAME = 5 -- a warning is written so often in a run, then it is only counted

local pending, size, due = {}, 0, nil
local presses, at = {}, 0
local warned = {}

local function fs() return love.filesystem end
function Log.old(i) return ("logs/%d.txt"):format(i) end

-- Home folders hold the name of a person: only the last part of a path stays.
function Log.clean(text)
  text = tostring(text):gsub("%a:[/\\][^\n\"':]*[/\\]", ".../"):gsub("content://[^%s\"']*", "content://...")
  return (text:gsub("/[Hh]ome/[^\n\"':]*/", ".../"):gsub("/Users/[^\n\"':]*/", ".../"))
end

local function clock() return os.date("%H:%M:%S") end

-- Files can fail for many reasons (a full disk, a browser without storage). The log then does without them.
local function try(f, ...)
  local ok, a = pcall(f, ...)
  return ok and a or nil
end

local function roll()
  local text = try(fs().getInfo, Log.FILE) and try(fs().read, Log.FILE)
  if not text or text == "" then return end
  try(fs().createDirectory, "logs")
  for i = Log.KEEP, 2, -1 do
    local before = try(fs().getInfo, Log.old(i - 1)) and try(fs().read, Log.old(i - 1))
    if before then try(fs().write, Log.old(i), before) end
  end
  if try(fs().write, Log.old(1), text) then try(fs().write, Log.FILE, "") end
end

-- later: on the thread of src/writer.lua. Else it is written when this returns.
function Log.flush(later)
  due = nil
  if not later then try(Writer.wait) end
  if not Log.on or #pending == 0 then return end
  local text = table.concat(pending)
  pending = {}
  if size + #text > Log.LARGEST then
    try(Writer.wait)
    roll()
    size = 0
  end
  size = size + #text
  if later then
    Writer.append({ Log.FILE, text })
  else
    try(fs().append, Log.FILE, text)
  end
end

local function add(level, area, text, ...)
  if select("#", ...) > 0 then
    local ok, made = pcall(string.format, text, ...)
    text = ok and made or text
  end
  pending[#pending + 1] = ("%s %s %s: %s\n"):format(clock(), level, area, Log.clean(text))
  -- before Log.start and in tests without files
  if #pending > 500 then table.remove(pending, 1) end
end

function Log.info(area, text, ...)
  add("info", area, text, ...)
  due = due or WAIT
end

function Log.warn(area, text, ...)
  local key = area .. tostring(text) .. tostring((...))
  warned[key] = (warned[key] or 0) + 1
  if warned[key] > SAME then return end
  add("WARN", area, text, ...)
  if warned[key] == SAME then add("WARN", area, "(the same again is not written any more)") end
  Log.flush()
end

-- What the player does, in memory only: Log.crash writes the last ones.
function Log.press(what)
  at = at % PRESSES + 1
  presses[at] = what
end

function Log.presses()
  local out = {}
  for i = 1, PRESSES do
    out[#out + 1] = presses[(at + i - 1) % PRESSES + 1]
  end
  return table.concat(out, " ")
end

-- state: lines about where the game was (src/report.lua)
function Log.crash(message, trace, state)
  add("CRASH", "game", tostring(message))
  if trace then add("CRASH", "trace", trace) end
  if state then add("CRASH", "state", state) end
  add("CRASH", "presses", Log.presses())
  Log.flush()
end

-- At the start of the game. about: lines about the device and the version
function Log.start(about)
  if Log.on then return end
  roll()
  Log.on, size = true, 0
  table.insert(pending, 1, ("%s\n%s\n"):format(os.date("%Y-%m-%d %H:%M:%S"), about or ""))
  Log.flush()
end

function Log.update(dt)
  if not due then return end
  due = due - dt
  if due <= 0 then Log.flush(true) end
end

-- pcall that notes what went wrong, with the way there. For work after which the game goes on.
function Log.try(area, f, ...)
  local function failed(e)
    Log.warn(area, "%s", debug.traceback(tostring(e), 2))
    return e
  end
  local args, n = { ... }, select("#", ...)
  return xpcall(function() return f(unpack(args, 1, n)) end, failed)
end

-- { { name, text }, ... }: the log of this run and the ones kept, newest first
function Log.files()
  Log.flush()
  local out = {}
  for i = 0, Log.KEEP do
    local file = i == 0 and Log.FILE or Log.old(i)
    local text = try(fs().getInfo, file) and try(fs().read, file)
    if text and text ~= "" then out[#out + 1] = { (i == 0 and "log.txt" or ("log-%d.txt"):format(i)), text } end
  end
  return out
end

return Log
