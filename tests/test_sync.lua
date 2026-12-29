-- Playthroughs, and saves shared by several devices through a folder: luajit tests/test_sync.lua
package.path = "./?.lua;" .. package.path
require("src.lang")
-- Each device has files of its own; what is in "crosssave/" lies in the shared folder while that is open
local shared, disk, open, broken = {}, nil, nil, nil
local function where(f)
  local name = f:match("^crosssave/(.*)$")
  if name then
    assert(open, "the folder is not open: " .. f)
    return shared, name
  end
  return disk, f
end
love = {
  _os = "Linux",
  filesystem = {
    getSaveDirectory = function() return "/home/x/save" end,
    mountFullPath = function(path, point, how)
      assert(point == "crosssave" and how == "readwrite" and not open)
      open = path == "/sync"
      return open
    end,
    unmountFullPath = function(path)
      assert(open and path == "/sync")
      open = false
      return true
    end,
    getInfo = function(f)
      local d, n = where(f)
      return d[n] and { type = "file", modtime = 5 } or nil
    end,
    read = function(f)
      local d, n = where(f)
      return d[n]
    end,
    write = function(f, s)
      if broken and f:find(broken) then return nil, "full" end
      local d, n = where(f)
      d[n] = s
      return true
    end,
    remove = function(f)
      local d, n = where(f)
      d[n] = nil
      return true
    end,
    createDirectory = function() return true end,
    load = function(f) return assert(loadstring(disk[f])) end,
    getDirectoryItems = function(dir)
      local d, out = dir == "crosssave" and shared or disk, {}
      for f in pairs(d) do
        if d == shared or dir == "" and not f:find("/") then
          out[#out + 1] = f
        elseif dir ~= "" and f:sub(1, #dir + 1) == dir .. "/" then
          out[#out + 1] = f:sub(#dir + 2)
        end
      end
      return out
    end,
  },
}

local Play = require("src.playthrough")
local St = require("src.state")
local Saves = require("src.saves")
local Sync = require("src.sync")
local GAMES = { "dawn", "dusk" }

-- Playthroughs ------------------------------------------------------------------

local A, B, C = ("a"):rep(32), ("b"):rep(32), ("c"):rep(32)
assert(Play.compare({}, {}) == "same" and Play.compare({ [A] = 1 }, {}) == "newer")
assert(Play.compare({ [A] = 1 }, { [A] = 1, [B] = 1 }) == "older")
assert(Play.compare({ [A] = 2 }, { [A] = 1, [B] = 1 }) == "both")
local m = Play.merge({ [A] = 2 }, { [A] = 1, [B] = 1 })
assert(m[A] == 2 and m[B] == 1 and Play.sum(m) == 3)
local seen = {}
for _ = 1, 5000 do
  local id = Play.unique()
  assert(Play.isId(id) and not seen[id])
  seen[id] = true
end
for _, bad in ipairs({
  1,
  {},
  { id = "x", by = {} },
  { id = A },
  { id = A, by = { x = 1 } },
  { id = A, by = { [B] = 0.5 } },
}) do
  assert(Play.read(bad) == nil)
end
do -- an old save: its id comes from what is in it, whatever order that is read in
  local one = { name = "Q", party = { { id = 1, exp = 5 } }, flags = { [3] = true, x = false }, time = 1.5 }
  local two = { time = 1.5, flags = { x = false, [3] = true }, party = { { exp = 5, id = 1 } }, name = "Q" }
  assert(Play.saved(one).id == Play.saved(two).id and Play.isId(Play.saved(one).id))
  two.party[1].exp = 6
  assert(Play.saved(one).id ~= Play.saved(two).id)
end

-- Devices -----------------------------------------------------------------------

local function device()
  local d = { files = {} }
  return d
end
local function on(d)
  disk = d.files
  Play.reset()
  Sync.reset()
end
local function state(name) return { name = name, time = 1, party = { { id = 1, level = 5 } }, flags = {}, money = 0 } end
local function save(slot, s, id) -- as the game does it
  s.play = Play.count(s.play)
  assert(love.filesystem.write(St.file(id or "dawn", slot), St.text(s)))
end
local function load(slot, id)
  local text = disk[St.file(id or "dawn", slot)]
  return text and loadstring(text)()
end
local function play(slot, money) -- goes on playing
  local s = load(slot)
  s.money = money
  save(slot, s)
end
local function run()
  local out, why = Sync.run(GAMES)
  assert(out, why)
  assert(not open, "the folder is let go of")
  return out
end
local function quiet(out)
  assert(
    #out.taken + #out.added + #out.removed + #out.conflicts + #out.others + #out.newer == 0 and not next(out.waiting)
  )
end
local function backups() return #Saves.backups("dawn") end

local pc, vita, phone = device(), device(), device()
on(pc)
assert(select(2, Sync.run(GAMES)) == "sync.nofolder")
assert(select(2, Sync.set("/nowhere")) == "sync.badfolder" and not Sync.folder())
assert(select(2, Sync.set("/home/x/save/")) == "sync.badfolder")
for _, d in ipairs({ pc, vita, phone }) do
  on(d)
  assert(Sync.set("/sync") and Sync.folder() == "/sync" and not open)
end

-- there and back
on(pc)
save(1, state("One"))
assert(next(shared) == nil, "nothing leaves the device before it is asked to")
quiet(run())
on(vita)
save(1, state("Mine"))
local out = run()
assert(#out.added == 1 and out.added[1].slot == 2 and load(2).name == "One" and #out.devices == 1)
quiet(run())
play(2, 50)
quiet(run())
on(pc)
out = run()
assert(#out.taken == 1 and load(1).money == 50 and backups() == 1 and #out.added == 1 and load(2).name == "Mine")
quiet(run())
do -- each file has one owner, and no old ones stay
  local n = 0
  for f in pairs(shared) do
    n = n + 1
  end
  assert(n == 2 * 3, n)
end

-- nothing happens twice, whoever asks first
on(phone)
assert(#run().added == 2)
on(vita)
quiet(run())

-- both were played on: a question, and nothing changes before the answer
on(pc)
play(1, 100)
run()
on(vita)
play(2, 200)
out = run()
assert(#out.conflicts == 1 and #out.taken == 0 and load(2).money == 200)
local c = out.conflicts[1]
assert(c.mine.money == 200 and c.theirs.money == 100 and c.slot == 2)
on(phone)
out = run() -- has neither: it follows one and asks about the other
assert(#out.taken == 1 and #out.conflicts == 1)
on(vita)
assert(Sync.settle(c, true) == 3 and load(2).money == 100 and load(3).money == 200)
assert(load(2).play.id == c.id and load(3).play.id ~= c.id)
quiet(run())
on(pc)
out = run()
assert(#out.conflicts == 0 and #out.added == 1 and load(1).money == 100 and load(3).money == 200)
on(phone)
out = run()
assert(#out.conflicts == 0 and #out.added == 1)
quiet(run())
on(pc)
quiet(run())
-- and the other answer
play(1, 1)
run()
on(vita)
play(2, 2)
c = run().conflicts[1]
local free = Sync.settle(c, false)
assert(load(2).money == 2 and load(free).money == 1)
run()
on(pc)
out = run()
assert(#out.conflicts == 0 and load(1).money == 2 and #out.added == 1)

-- the same twice is no question
on(phone)
run()
on(pc)
play(1, 7)
run()
on(phone)
local at
for i = 1, 9 do
  if load(i) and load(i).play.id == c.id then at = i end
end
play(at, 7)
out = run()
assert(#out.conflicts == 0 and #out.taken == 0)
on(pc)
quiet(run())

-- the list is there before the save, or that is damaged: wait
play(1, 8)
run()
local file, text
for f, t in pairs(shared) do
  if f:find(Play.device() .. "-" .. c.id, 1, true) then
    file, text = f, t
  end
end
for _, bad in ipairs({ false, text:sub(1, -30), "return os.exit()" }) do
  shared[file] = bad or nil
  on(phone)
  out = run()
  assert(out.waiting[c.id] and #out.taken == 0 and load(at).money == 7)
end
shared[file] = text
assert(#run().taken == 1 and load(at).money == 8)

-- deleted here only
local s = Saves.list("dawn")[at]
Sync.forget(s, false)
assert(Saves.remove(s))
out = run()
assert(#out.added == 0 and #out.others == 1 and out.others[1].id == c.id)
on(pc)
quiet(run())
on(phone)
assert(Sync.want(c.id) and #run().added == 1)
-- everywhere, but not where it was played on since
on(vita)
run()
on(phone)
run()
for _, x in ipairs(Saves.list("dawn")) do
  if load(x.slot).play.id == c.id then s = x end
end
on(pc)
play(1, 9)
on(phone)
Sync.forget(s, true)
assert(Saves.remove(s))
quiet(run())
on(vita)
local before = backups()
out = run()
assert(#out.removed == 1 and backups() >= before)
on(pc)
out = run()
assert(#out.removed == 0 and load(1).money == 9)
on(vita)
assert(#run().added == 1, "it lives on where it is newer")
on(phone)
assert(#run().added == 1)
on(pc)
quiet(run())

-- an empty folder deletes nothing
shared = {}
local n = #Saves.list("dawn")
quiet(run())
assert(#Saves.list("dawn") == n and next(shared))

-- a copy in another slot is a playthrough of its own, also when the file was copied by hand
assert(Saves.duplicate(Saves.list("dawn")[1]))
disk["save-dawn-20.lua"] = disk["save-dawn.lua"]
run()
local ids = {}
for _, x in ipairs(Saves.list("dawn")) do
  local id = load(x.slot).play.id
  assert(not ids[id])
  ids[id] = true
end

-- the folder of the game was copied to another device: both go on, and nothing is taken for the same
local twin = device()
for f, t in pairs(pc.files) do
  twin.files[f] = t
end
on(twin)
run()
on(pc)
play(1, 1000)
run()
local first = Play.device()
on(twin)
play(1, 2000)
out = run()
assert(Play.device() ~= first and #out.conflicts == 1 and load(1).money == 2000)

-- a later version of the game: not touched
shared, broken = {}, nil
local new, old = device(), device()
on(new)
Sync.set("/sync")
save(1, state("Later"))
Play.FORMAT = 2
play(1, 1)
run()
Play.FORMAT = 1
on(old)
Sync.set("/sync")
out = run()
assert(#out.newer == 1 and #out.added == 0)
local ok, why = pcall(St.restore, load(1) or loadstring(new.files["save-dawn.lua"])(), {})
assert(not ok and tostring(why):find("newer"), why)

-- no room: said, and the folder is let go of
broken = "^crosssave/"
save(1, state("Full"))
out, why = Sync.run(GAMES)
assert(not out and why == "sync.notwritten" and not open)
broken, shared = nil, {}
quiet(run())

-- what others put there: names that lead elsewhere, wrong types, programs
for _, bad in ipairs({
  "return os.exit()",
  "return 5",
  "",
  'return { ["plays"] = { ["../../x"] = { ["by"] = {}, ["n"] = 1, ["game"] = "dawn" } } }',
  ('return { ["plays"] = { ["%s"] = { ["by"] = { ["x"] = 1 }, ["n"] = 1, ["game"] = "dawn" } } }'):format(A),
  ('return { ["plays"] = { ["%s"] = { ["by"] = {}, ["n"] = "/../", ["game"] = "dawn" } } }'):format(A),
  ('return { ["plays"] = { ["%s"] = { ["by"] = {}, ["n"] = 1, ["game"] = "other" } }, ["gone"] = 7 }'):format(A),
  'return { ["plays"] = 1, ["gone"] = { [5] = 6 }, ["name"] = {} }',
}) do
  shared[C .. ".dwsync"] = bad
  quiet(run())
end
print("sync tests passed")
