-- Phones have slow and fast processor cores. The game does most of its work in one thread, and rests between two
-- pictures, so Android often takes it for a small task and moves it to a slow core. That is enough for 60 pictures per
-- second, but new places take longer to load there. While a game is played its thread therefore stays on the faster
-- cores, or with the setting "saving" on the slowest ones, which take less from the battery.
--   Cores.mixed()   whether there are both
--   Cores.update(limit, dt)   for each picture; limit: pictures per second, 0 = as many as the display shows; dt: s that
--     the last picture took
-- With a limit of 30 or less there is time enough on any core, so Android may choose.
-- With "saving" the fast ones help out for some seconds when pictures keep coming late, and during fast forward.
local C = {
  on = love ~= nil and love._os == "Android",
  SLOW = 30,
  EVERY = 120, -- pictures: Android forgets it when another app was in front
  LATE = 1.3, -- a picture that took so many times as long as it may is late
  MANY = 20, -- so many late ones close together: the fast cores help
  FORGET = 0.25, -- how much of one late picture each good one makes up for: one in six may be late for ever
  HELP = 10, -- s that they help; twice as long each time that was not enough
  MOST = 80,
}
local ALL = ("\255"):rep(8) -- up to 64 cores
local fast, slow -- which cores, a bit for each; false: they are all alike, or nobody knows
local set -- set(which) -> whether the system did it
local count, now = 0, ALL
local late, help, length, calm = 0, 0, C.HELP, math.huge -- s left of help, s the last one lasted, s since it ended

local function number(path)
  local f = io.open(path)
  local text = f and f:read("*l")
  if f then f:close() end
  return tonumber(text)
end

-- which(i): how fast core i is (0 is the first one), nil: there is none. Returns a bit for each core that is not of the
-- slowest kind, the first eight in the first byte, and the same for the others. nil when all are alike, or only one is
-- faster.
function C.faster(which)
  local speeds, least, most = {}, math.huge, 0
  while #speeds < 64 do
    local v = which(#speeds)
    if not v then break end
    speeds[#speeds + 1] = v
    least, most = math.min(least, v), math.max(most, v)
  end
  if most <= least then return nil end
  local quick, others, n = { 0, 0, 0, 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 0, 0, 0, 0 }, 0
  for i, v in ipairs(speeds) do
    local bytes, b = v > least and quick or others, math.floor((i - 1) / 8) + 1
    bytes[b] = bytes[b] + 2 ^ ((i - 1) % 8)
    if v > least then n = n + 1 end
  end
  if n > 1 then return string.char(unpack(quick)), string.char(unpack(others)) end
end

local function look()
  fast = false
  local ok, why = pcall(function()
    local cpu = "/sys/devices/system/cpu/cpu%d/"
    fast, slow = C.faster(function(i) return number(cpu:format(i) .. "cpu_capacity") end)
    if not fast then
      fast, slow = C.faster(function(i) return number(cpu:format(i) .. "cpufreq/cpuinfo_max_freq") end)
    end
    if not fast then return end
    local ffi = require("ffi")
    ffi.cdef("int sched_setaffinity(int thread, size_t size, const char *cores);")
    set = function(which) return ffi.C.sched_setaffinity(0, #which, which) == 0 end -- 0: the thread that asks
  end)
  if not ok or not fast then fast = false end
  local said = fast and ("fast ones: %02x"):format(fast:byte()) or not ok and tostring(why) or "all alike"
  require("src.log").info("cores", "%s", said)
end

function C.mixed()
  if not C.on then return false end
  if fast == nil then look() end
  return fast ~= false
end

-- For tests: how to set them, and which are fast and slow
function C.use(f, quick, others)
  set, fast, slow, count, now = f, quick, others, 0, ALL
  late, help, length, calm = 0, 0, C.HELP, math.huge
end

-- Whether the slow ones are too slow at the moment
local function tooSlow(limit, dt)
  if help > 0 then
    help, late, calm = help - dt, 0, 0
    return help > 0
  end
  calm = calm + dt
  late = dt > C.LATE / (limit > 0 and limit or 60) and late + 1 or math.max(0, late - C.FORGET)
  if late < C.MANY then return false end
  length = calm < C.HELP and math.min(length * 2, C.MOST) or C.HELP
  help = length
  return true
end

function C.update(limit, dt)
  if not C.on then return end
  local want = ALL
  if not require("src.compiler").playing then
    late, help = 0, 0
  elseif require("src.settings").saving then
    if fast == nil then look() end
    want = (require("src.speed").now > 1 or tooSlow(limit, dt)) and fast or slow
  elseif limit == 0 or limit > C.SLOW then
    if fast == nil then look() end
    want = fast
  end
  want = want or ALL
  count = count + 1
  if want == now and (want == ALL or count <= C.EVERY) then return end
  count = 0
  if now == ALL then require("src.native").wake() end -- threads begin on the cores of the one that starts them
  now = want
  if fast then set(want) end
end

return C
