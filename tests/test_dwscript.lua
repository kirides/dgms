-- Scripts of Digimon World Dawn and Dusk, with a small made-up script instead of a ROM.
local Bytes = require("src.rom.bytes")
local dwscript = require("src.rom.dwscript")
local dwmaps = require("src.rom.dwmaps")

local words, labels, fixes = {}, {}, {}
local function emit(...)
  for _, v in ipairs({ ... }) do
    if type(v) == "string" then
      fixes[#fixes + 1] = { #words, v }
      words[#words + 1] = 0
      words[#words + 1] = 0
    else
      words[#words + 1] = v % 65536
    end
  end
end

local function at(name) labels[name] = 2 * #words end

at("home")
emit(0x14C, 5) -- picture 5
emit(0x1B, 0, 1, 2, 3, 4, 0x04, "exit") -- rectangle 0, walking down
emit(0x1B, 1, 10, 11, 12, 13, 0, 0, 0) -- rectangle 1: only a place to arrive in
emit(0x06, 13, 0x8000 + 77) -- with flag 77 ...
emit(0x150, 40, 100, 120, 4, 100, 0, 4, "person") -- ... somebody in slot 4
emit(0x14F, 41, 1, 1, 5, 0, 0, 5, 0, 0) -- and one on the upper screen
emit(0x1B, 2, 20, 21, 22, 23, 0x04, "ask") -- rectangle 2: a list of questions
at("loop")
emit(0x21)
emit(0x00, (2 * #words + 2 - labels.loop) / 2)
at("exit")
emit(0x30, "away", 9)
at("person")
emit(0x9A, 4, 0x9E, 12, 7, 0x9C)
emit(0xB2, 20, 21, 5)
emit(0x2A, 4, 0x000A, 0) -- the first answer:
emit(0x02, "gift")
emit(0xDA, 0xFFFF, 3, 0xFFFF, 4, 0xFFFF, 0xD7, 0x21, 0x158, 2, 0x158, 0x18, 0xD9, 18, 0xBA)
emit(0xD6, 3, 0x09, 90) -- lost: flag 90
emit(0x03)
at("ask")
emit(0x10A, 0, 0, 1, 0x10C, 10007, 0, 0, 0x10B, 0, 0x03)
at("gift")
emit(0xB4, 86, 0xF4, 0xFFFF, 0xFFFF, 0x03)
at("away")
emit(0x14C, 6, 0x18)
at("cup")
emit(0x8A, "fight", 3, 0x05, 9, 0x18) -- a side script directs a scene on the upper screen
at("lobby")
emit(0x14C, 6, 0x05, 20, 0x18)
at("fight")
emit(0x14B, 52, 0x05, 2, 0x17A, 0x18)
at("staff")
emit(0x26, 0x8012, 0x13, 0x26, 0x8020, 0x0F, 0x09, 91, 0x18)
for _, f in ipairs(fixes) do
  words[f[1] + 1] = labels[f[2]]
end
local bytes = {}
for i, v in ipairs(words) do
  bytes[i] = string.char(v % 256, math.floor(v / 256))
end
local code = Bytes.new(table.concat(bytes))
local size = dwscript.sizes(require("data.games.dawn.scriptops"))

local log, triggers = {}, {}
local host = setmetatable({}, {
  __index = function(_, name)
    return function(_, ...)
      local s = { name }
      for _, v in ipairs({ ... }) do
        s[#s + 1] = type(v) == "table" and "{}" or tostring(v)
      end
      log[#log + 1] = table.concat(s, " ")
      if name == "trigger" then triggers[(...)] = select(2, ...) end
    end
  end,
})
host.hero = function() return true end
local flags, vars = { [77] = true }, {}
local vm = dwscript.new({
  code = code,
  start = 0,
  mapOf = function(p) return p == labels.away and 3 or nil end,
  flags = flags,
  vars = vars,
  host = host,
  names = function(n) return "N" .. n end,
  itemName = function(n) return "I" .. n end,
  text = function(n) return "T" .. n end,
  member = function() end,
  group = 8,
  quiet = 50,
}, size)

local q = vm:resume()
assert(q.type == "idle")
local said = "\n" .. table.concat(log, "\n") .. "\n"
assert(
  said:find("\npicture 5\n")
    and said:find("\nzone 0 8\n")
    and said:find("\nplace 4 {}\n")
    and said:find("\ntop place 5 {}\n")
)
assert(triggers[0].dirs.down and not triggers[0].dirs.up and triggers[0].x2 == 3 and not triggers[1])

q = vm:resume(104) -- talk to the person
assert(q.type == "say" and q.text == "T12" and q.name == "N7" and q.slot == 4)
q = vm:resume()
assert(q.type == "choice" and q.options[1] == "T20" and q.options[2] == "T21")
log = {}
q = vm:resume(0)
assert(log[1] == "item 86 I86" and log[2] == "money -1")
assert(
  q.type == "battle" and q.members[2] == 4 and q.places[1] == 2 and q.places[2] == 4 and q.mayLose and q.music == 18
)
assert(
  q.locked.move and q.locked.guard and q.locked.run and not q.locked.skill and not q.locked.item,
  "the battle menu refuses these"
)
q = vm:resume("lose")
assert(q.type == "idle" and flags[90])
local text = vm.env.text
vm.env.text = function(n) return "a" .. n .. "\nb\nclose" end
q = vm:resume(2)
assert(q.type == "choice" and #q.options == 3 and q.options[1] == "a7" and q.options[3] == "close")
q = vm:resume(1)
assert(q.type == "idle" and vars[0x16] == 1)
vm:resume(2)
vm:resume()
assert(vars[0x16] == 2, "going back is the last line")
vm.env.text = text
q = vm:resume(99) -- nothing there
assert(q.type == "idle")
q = vm:resume(0)
assert(q.type == "map" and q.map == 3 and q.trigger == 9)

-- The same without running it
local seen = 0
dwmaps.follow(code, size, 0, {}, function(o)
  if o == 0x150 then seen = seen + 1 end
end)
assert(seen == 0)
dwmaps.follow(code, size, 0, { [77] = true }, function(o)
  if o == 0x150 then seen = seen + 1 end
  return o == 0x21
end)
assert(seen == 1)

-- The lift lists the places whose flag is set; whoever has no words does not answer.
do
  local w =
    { 0x1B, 0, 1, 2, 3, 4, 0x10, 40, 0, 0x21, 0x00, 2, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x172, 0x03 }
  local b = {}
  for i, v in ipairs(w) do
    b[i] = string.char(v % 256, math.floor(v / 256))
  end
  local vars = {}
  local lift = { back = "Stay", { flag = 1, name = "A" }, { flag = 2, name = "B" }, { flag = 3, name = "C" } }
  local s = dwscript.new({
    code = Bytes.new(table.concat(b)),
    start = 0,
    flags = { [1] = true, [3] = true },
    vars = vars,
    items = {},
    host = {},
    lift = lift,
    names = tostring,
    text = tostring,
  }, size)
  assert(s:resume().type == "idle")
  assert(s:answers(0) and not s:answers(1) and not s:answers(104))
  local ask = s:resume(0)
  assert(ask.type == "choice" and table.concat(ask.options, " ") == "A C Stay")
  s:resume(1)
  assert(vars[0x16] == 1)
  s:resume(0)
  s:resume(2)
  assert(vars[0x16] == 9999)
end

-- The gate lists the open areas, marks the ones not visited, and takes the player there; staying goes on with the
-- script.
do
  local w = { 0x26, 0x8012, 0x13, 0x26, 0x8020, 0x10, 0x170, 0x8024, 0x21, 0x00 }
  local b = {}
  for i, v in ipairs(w) do
    b[i] = string.char(v % 256, math.floor(v / 256))
  end
  local flags = { [1] = true, [3] = true, [13] = true }
  local areas = {
    back = "Stay",
    new = "!",
    { flag = 1, seen = 11, name = "A", map = 5, trigger = 6, x = 40, y = 8 },
    { flag = 2, seen = 12, name = "B", map = 7, trigger = 8 },
    { flag = 3, seen = 13, name = "C", map = 9, trigger = 4 },
  }
  local function open()
    return dwscript.new({
      code = Bytes.new(table.concat(b)),
      start = 0,
      flags = flags,
      vars = {},
      items = {},
      host = {},
      areas = areas,
      names = tostring,
      text = tostring,
    }, size)
  end
  local s = open()
  local asked = s:resume()
  assert(table.concat(asked.options, " ") == "A! C Stay")
  assert(
    #asked.areas == 2
      and asked.areas[1].new
      and asked.areas[1].x == 40
      and asked.areas[2].k == 2
      and not asked.areas[2].new,
    "what the map shows"
  )
  assert(asked.areas.goal == nil)
  assert(s:resume(2).type == "idle" and not flags[11])
  -- where the quest leads to has its sign, though the area is not open (Dawn in melonDS)
  areas[2].x, areas[2].y, flags[50] = 90, 30, true
  local vars = { quest = 4 }
  s = dwscript.new({
    code = Bytes.new(table.concat(b)),
    start = 0,
    flags = flags,
    vars = vars,
    items = {},
    host = {},
    areas = areas,
    names = tostring,
    text = tostring,
    union = { [4] = { area = 1, flags = { met = 50 } } },
  }, size)
  local goal = s:resume().areas.goal
  assert(#asked.areas == 2 and goal.x == 90 and goal.y == 30, "the sign of the quest")
  s = open()
  s:resume()
  local q = s:resume(1)
  assert(q.type == "map" and q.map == 9 and q.trigger == 4)
  s = open()
  s:resume()
  s:resume(0)
  assert(flags[11])
end

-- pictures of a scene: one on the map that plays once and moves, a see-through person, a flash over both screens
do
  local w = {
    0xA9,
    0x264,
    11600,
    11065,
    0,
    0,
    1,
    0xAE,
    0,
    1,
    0xAD,
    0,
    -60,
    0,
    0,
    0x314,
    0x160,
    4,
    1,
    0xFC,
    7,
    0x15C,
    0,
    100,
    -5,
    0x15E,
    0x125,
    0xFFFF,
    1,
    1,
    0xAC,
    0xAE,
    0,
    1,
    0x18,
  }
  local b, said = {}, {}
  for i, v in ipairs(w) do
    v = v % 65536
    b[i] = string.char(v % 256, math.floor(v / 256))
  end
  local host = setmetatable({}, {
    __index = function(_, name)
      return function(_, ...)
        local l = { name }
        for _, x in ipairs({ ... }) do
          l[#l + 1] = type(x) == "table" and (x[1] and "white" or "it") or tostring(x)
        end
        said[#said + 1] = table.concat(l, " ")
        if name == "blending" then return 20 end
      end
    end,
  })
  local counts = {
    [0xA9] = 6,
    [0xAE] = 2,
    [0xAD] = 5,
    [0x160] = 2,
    [0xFC] = 1,
    [0x15C] = 3,
    [0x15E] = 0,
    [0x125] = 3,
    [0xAC] = 0,
    [0x18] = 0,
  }
  local s = dwscript.new({
    code = Bytes.new(table.concat(b)),
    start = 0,
    flags = {},
    vars = {},
    items = {},
    host = host,
    names = tostring,
    text = tostring,
  }, dwscript.sizes(counts))
  local q = s:resume()
  assert(q.type == "wait" and q.ticks == 0x14, "it moves before the script goes on")
  q = s:resume()
  assert(q.type == "wait" and q.ticks == 20, "until the person is gone")
  s:resume()
  assert(
    table.concat(said, "|")
      == "effect it 612 600 65 true true|effectAnim it 0 1|effectMove it 20 0 -60 0 0 true true|ghost 4 true|ghost 7 true|blend 1 -0.05|top blend 1 -0.05|"
        .. "blending|fade true white|top fade true white|effectGone it",
    table.concat(said, "|")
  )
end

-- a picture beside a person: placed where he stands, goes with him, waits until told, gone when the script ends
do
  local w, b, said =
    {
      0x152,
      4,
      0,
      1,
      0xA9,
      0x280,
      0x8001,
      0x8002,
      0,
      0,
      1,
      0x16F,
      4,
      0xAE,
      0,
      1,
      0x154,
      0x16E,
      7,
      1,
      0x161,
      0,
      0xCF,
      4,
      0x421,
      0x18,
    }, {}, {}
  for i, v in ipairs(w) do
    b[i] = string.char(v % 256, math.floor(v / 256))
  end
  local host = setmetatable({ at = function() return 432, 128 end }, {
    __index = function(_, name)
      return function(_, ...)
        local l = { name }
        for i = 1, select("#", ...) do
          local x = select(i, ...)
          l[#l + 1] = type(x) == "table" and (x[1] and table.concat(x, ",") or "it") or tostring(x)
        end
        said[#said + 1] = table.concat(l, " ")
      end
    end,
  })
  local counts =
    { [0x152] = 3, [0xA9] = 6, [0x16F] = 1, [0xAE] = 2, [0x154] = 0, [0x16E] = 2, [0x161] = 1, [0xCF] = 2, [0x18] = 0 }
  local s = dwscript.new({
    code = Bytes.new(table.concat(b)),
    start = 0,
    flags = {},
    vars = {},
    items = {},
    host = host,
    names = tostring,
    text = tostring,
  }, dwscript.sizes(counts))
  local q = s:resume()
  assert(q.type == "arrive" and q.effect and not q.top, "until it has played")
  q = s:resume()
  assert(q.type == "wait" and s:resume().type == "wait", "nobody has said so yet")
  s.locals[7] = 1
  assert(s:resume().type == "stop")
  assert(
    table.concat(said, "|")
      == "effect it 640 432 128 true true|effectWith it 4|effectAnim it 0 1|effectGhost it false|top glow 4 1,1,1|effectGone it",
    table.concat(said, "|")
  )
end

-- persons 0 and 1 are the player's looks, others for each game and for the girl
do
  local w, b, got = { 0x1F, 0, 5, 6, 0, 0, 0, 3, 0x1F, 1, 5, 6, 0, 0, 0, 4, 0x18 }, {}, {}
  for i, v in ipairs(w) do
    b[i] = string.char(v % 256, math.floor(v / 256))
  end
  local h2 = setmetatable({ place = function(_, _, o) got[#got + 1] = o.sprite end }, {
    __index = function()
      return function() end
    end,
  })
  for _, girl in ipairs({ false, true }) do
    local s = dwscript.new({
      code = Bytes.new(table.concat(b)),
      start = 0,
      flags = { [9] = girl or nil },
      vars = {},
      host = h2,
      hero = { girlFlag = 9, boy = 4, girl = 5, actors = { boy = 8, girl = 9 } },
    }, function(r, p) return r:u16(p) == 0x18 and 0 or 7 end)
    s:resume()
  end
  assert(table.concat(got, " ") == "4 8 5 9", table.concat(got, " "))
end

-- the credits: the screen is asked for, then the story goes on
do
  local f2, v2 = {}, {}
  local s2 = dwscript.new(
    { code = code, start = labels.staff, mapOf = function() end, flags = f2, vars = v2, host = host },
    size
  )
  local r = s2:resume()
  assert(r.type == "mode" and r.mode == 0x13 and r.sub == 15 and not f2[91])
  s2:resume()
  assert(f2[91] and v2[9] == 1)
end

-- a scene on the upper screen goes on in the next place, told to the host there, until 0x17A
do
  local function place(start)
    local told = {}
    local h = setmetatable({}, {
      __index = function(_, name)
        return function(_, ...)
          told[#told + 1] = table.concat({ name, tostring((...)), tostring((select(2, ...))) }, " ")
        end
      end,
    })
    return dwscript.new({ code = code, start = start, mapOf = function() end, flags = {}, vars = {}, host = h }, size),
      told
  end
  local a, first = place(labels.cup)
  a.parallel = true
  a:resume()
  a:tick()
  assert(a:directs() and first[1]:match("^stage 52"))
  local b, second = place(labels.lobby)
  local c = place(labels.lobby)
  c:follow(a, nil)
  assert(not c:directs(), "without a scene above side scripts end with their place")
  b:follow(a, {})
  assert(b:directs())
  b:resume()
  for _ = 1, 8 do
    b:tick()
  end
  local all = table.concat(second, ",")
  assert(#first == 1 and all:find("top fade true", 1, true) and not b:directs(), all)
end
print("ok")
