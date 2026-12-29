-- The compiled files of the game, kept in the save folder for the next start. On a Vita it takes two to three seconds to
-- compile the 140 files a start needs, and a fraction of that to read them ready made. Only there: elsewhere it is fast
-- enough, and a changed file has to count at once. All lie in one file, since opening one takes 10 to 20 ms on the memory card.
--   Code.install()   before the first require   Code.update()   once for each frame
--   Code.warm()      while there is time
local Writer = require("src.writer")
-- REST: seconds without a new one until those that came are written; PIECE: bytes of them with one picture
local C = { FILE = "code.bin", REST = 3, PIECE = 0x4000 }
local had, all, new, last, head = {}, nil, {}, 0, nil -- had[name] = { first byte, last } in all
local old, early = {}, {} -- names in the file of another version; what C.warm() has compiled, by name

-- What is compiled depends on the version of the game and on LuaJIT. nil: nothing is kept.
local function mark()
  local version = love.filesystem.getInfo("version.txt") and love.filesystem.read("version.txt")
  return version and ("%s %s %s\n"):format((version:gsub("%s", "")), jit.version:gsub("%s", ""), jit.arch) or nil
end

local function find(name)
  local f = early[name]
  if f then
    early[name] = nil
    return f
  end
  local at = had[name]
  f = at and loadstring(all:sub(at[1], at[2]))
  if f then return f end
  local path = name:gsub("%.", "/") .. ".lua"
  local text = love.filesystem.getInfo(path) and love.filesystem.read(path)
  if not text then return nil end -- the usual ways find it, or say what is wrong
  local why
  f, why = loadstring(text, "@" .. path)
  if not f then error(why, 0) end
  new[#new + 1] = { name, string.dump(f) }
  last = love.timer.getTime()
  return f
end

function C.install()
  if love._os ~= "Vita" or not jit then return end
  head = mark()
  if not head then return end
  local s = love.filesystem.read(C.FILE)
  local mine = s and s:sub(1, #head) == head
  if s then
    local at = mine and #head + 1 or #s:match("^[^\n]*\n?") + 1
    while at <= #s do
      local name, n, from = s:match("^(%S+) (%d+)\n()", at)
      n = tonumber(n)
      if not n or from + n - 1 > #s then -- cut short, as after a loss of power: all of it is made anew
        if mine then love.filesystem.remove(C.FILE) end
        break
      end
      if mine then
        had[name] = { from, from + n - 1 }
      else
        old[#old + 1] = name
      end
      at = from + n
    end
  end
  if mine then
    all = s
  else
    love.filesystem.write(C.FILE, head)
  end
  table.insert(package.loaders, 2, find)
end

-- Compiles one of the files that the version before needed and this one has not compiled yet, while there is nothing else
-- to do. Answers false when there are none left.
function C.warm()
  while #old > 0 do
    local name = table.remove(old, 1)
    if not package.loaded[name] and not early[name] then
      local ok, f = pcall(find, name)
      if ok and f then
        early[name] = f
        return true
      end
    end
  end
  return false
end

-- A few with every picture: after a start with a new version there are 200, and all at once stopped a PS Vita for 0.2 s
local begun = false
function C.update()
  if #new == 0 or love.timer.getTime() - last < C.REST then return end
  if not begun then
    begun = true
    Writer.wait() -- for what this has written before: the first one brings the head
    if not love.filesystem.getInfo(C.FILE) then Writer.append({ C.FILE, head }) end
  end
  local out, size = {}, 0
  repeat
    local m = table.remove(new, 1)
    out[#out + 1] = ("%s %d\n%s"):format(m[1], #m[2], m[2])
    size = size + #m[2]
  until #new == 0 or size > C.PIECE
  Writer.append({ C.FILE, table.concat(out) })
end

return C
