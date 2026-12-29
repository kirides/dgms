-- The compiled files of the game, kept in the save folder for the next start. On a Vita it takes two to three seconds to
-- compile the 140 files a start needs, and a fraction of that to read them ready made. Only there: elsewhere it is fast
-- enough, and a changed file has to count at once. All lie in one file, since opening one takes 10 to 20 ms on the memory card.
--   Code.install()   before the first require   Code.update()   once for each frame
local Writer = require("src.writer")
-- REST: seconds without a new one until those that came are written; PIECE: bytes of them with one picture
local C = { FILE = "code.bin", REST = 3, PIECE = 0x4000 }
local had, all, new, last, head = {}, nil, {}, 0, nil -- had[name] = { first byte, last } in all

-- What is compiled depends on the version of the game and on LuaJIT. nil: nothing is kept.
local function mark()
  local version = love.filesystem.getInfo("version.txt") and love.filesystem.read("version.txt")
  return version and ("%s %s %s\n"):format((version:gsub("%s", "")), jit.version:gsub("%s", ""), jit.arch) or nil
end

local function find(name)
  local at = had[name]
  local f = at and loadstring(all:sub(at[1], at[2]))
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
  if s and s:sub(1, #head) == head then
    local at = #head + 1
    while at <= #s do
      local name, n, from = s:match("^(%S+) (%d+)\n()", at)
      n = tonumber(n)
      if not n or from + n - 1 > #s then -- cut short, as after a loss of power: all of it is made anew
        love.filesystem.remove(C.FILE)
        break
      end
      had[name], at = { from, from + n - 1 }, from + n
    end
    all = s
  else
    love.filesystem.write(C.FILE, head)
  end
  table.insert(package.loaders, 2, find)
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
    local m = table.remove(new)
    out[#out + 1] = ("%s %d\n%s"):format(m[1], #m[2], m[2])
    size = size + #m[2]
  until #new == 0 or size > C.PIECE
  Writer.append({ C.FILE, table.concat(out) })
end

return C
