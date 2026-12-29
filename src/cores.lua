-- Phones have slow and fast processor cores. The game does most of its work in one thread, and rests between two
-- pictures, so Android often takes it for a small task and moves it to a slow core: there a battle took 18 instead of
-- 9 ms on a tablet, and every tenth picture came too late. While a game is played its thread therefore stays on the
-- faster cores.
--   Cores.update(limit)   for each picture; limit: pictures per second, 0 = as many as the display shows
-- With a limit of 30 or less there is time enough on any core, and the slow ones take less from the battery.
local Compiler = require("src.compiler")
local C = {
  on = love ~= nil and love._os == "Android",
  SLOW = 30,
  EVERY = 120, -- pictures: Android forgets it when another app was in front
}
local ALL = ("\255"):rep(8) -- up to 64 cores
local fast -- which cores, a bit for each; false: they are all alike, or nobody knows
local set -- set(which) -> whether the system did it
local count, pinned = 0, false

local function number(path)
  local f = io.open(path)
  local text = f and f:read("*l")
  if f then f:close() end
  return tonumber(text)
end

-- which(i): how fast core i is (0 is the first one), nil: there is none. Returns a bit for each core that is not of the
-- slowest kind, the first eight in the first byte. nil when all are alike, or only one is faster.
function C.faster(which)
  local speeds, least, most = {}, math.huge, 0
  while #speeds < 64 do
    local v = which(#speeds)
    if not v then break end
    speeds[#speeds + 1] = v
    least, most = math.min(least, v), math.max(most, v)
  end
  if most <= least then return nil end
  local bytes, n = { 0, 0, 0, 0, 0, 0, 0, 0 }, 0
  for i, v in ipairs(speeds) do
    if v > least then
      local b = math.floor((i - 1) / 8) + 1
      bytes[b], n = bytes[b] + 2 ^ ((i - 1) % 8), n + 1
    end
  end
  return n > 1 and string.char(unpack(bytes)) or nil
end

local function look()
  fast = false
  local ok, why = pcall(function()
    local cpu = "/sys/devices/system/cpu/cpu%d/"
    fast = C.faster(function(i) return number(cpu:format(i) .. "cpu_capacity") end)
      or C.faster(function(i) return number(cpu:format(i) .. "cpufreq/cpuinfo_max_freq") end)
      or false
    if not fast then return end
    local ffi = require("ffi")
    ffi.cdef("int sched_setaffinity(int thread, size_t size, const char *cores);")
    set = function(which) return ffi.C.sched_setaffinity(0, #which, which) == 0 end -- 0: the thread that asks
  end)
  if not ok then fast = false end
  local said = fast and ("fast ones: %02x"):format(fast:byte()) or tostring(why or "all alike")
  require("src.log").info("cores", "%s", said)
end

-- For tests: how to set them, and which are fast
function C.use(f, which) set, fast, count, pinned = f, which, 0, false end

function C.update(limit)
  if not C.on then return end
  local want = Compiler.playing and not (limit > 0 and limit <= C.SLOW)
  if want == pinned and not (want and count >= C.EVERY) then
    count = count + 1
    return
  end
  count = 0
  if fast == nil then look() end
  if want and not pinned then require("src.native").wake() end -- threads begin on the cores of the one that starts them
  pinned = want
  if fast then set(want and fast or ALL) end
end

return C
