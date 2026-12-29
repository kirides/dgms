-- The mod "Boss Rematch" with made-up places: which boss comes back and when, the banner, the talk, the battle and what
-- a boss becomes. luajit tests/test_rematch.lua
package.path = "./?.lua;" .. package.path
local Mods = require("src.mods")
local M = require("data.mods.rematch.mod")
local T = require("src.lang").text

-- Bosses of species 1 to 5 in the places 11 to 15, one for each area; 6 is a second one in the first area
package.loaded["tests.bosses"] = {
  { 1, 0, 200, 11, 100, 100, 160, 100, 301, { 1 }, { 3 }, 7, 17 },
  { 2, 1, 201, 12, 100, 100, 160, 100, 302, { 8, 2, 9 }, { 2, 3, 4 }, 7, 17 },
  { 3, 2, 202, 13, 100, 100, 160, 100, 303, { 3 }, { 3 }, 7, 17 },
  { 4, 3, 203, 14, 100, 100, 160, 100, 304, { 4 }, { 3 }, 7, 17 },
  { 5, 4, 204, 15, 100, 100, 160, 100, 305, { 5 }, { 3 }, 7, 17 },
  { 6, 0, 200, 16, 100, 100, 160, 100, 306, { 6 }, { 3 }, 7, 17 },
}
M.bosses.dwds, M.common = "tests.bosses", { 3, 3, 3, 3 }
local function species(id, stage, evolutions, more)
  local stats = { hp = 100, sp = 10, atk = 20, def = 20, spirit = 20, spd = 20 }
  local sp =
    { id = id, name = "S" .. id, stage = stage, sprite = id, walker = id, evolutions = {}, base = { race = 1 } }
  sp.base.level, sp.base.statType, sp.base.skills = 1, 0, {}
  sp.wild = { level = 10, skills = { { id = 1 } }, weights = {}, traits = {}, resist = {}, drops = {} }
  sp.wild.exp, sp.wild.expTotal, sp.wild.money, sp.wild.food = { [0] = 100 }, 100, 100, 0
  for k, v in pairs(stats) do
    sp.base[k], sp.wild[k] = v, v
  end
  for i, t in ipairs(evolutions or {}) do
    sp.evolutions[i] = { target = t, level = 25, needs = {} }
  end
  for k, v in pairs(more or {}) do
    sp[k] = v
  end
  return sp
end
local gains = {}
for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
  gains[k] = { range = 1, min = 10 }
end
local scenes = {} -- [place] = { arrive = requests on arriving, people = { [slot] = person }, [event] = requests }
local maps = {
  script = function(map, _, host)
    local s, plan, at, list = { TALK = 100 }, scenes[map] or {}, 0, nil
    function s.resume(_, answer)
      if not list then
        list = plan.arrive or {}
        for slot, o in pairs(plan.people or {}) do
          host:place(slot, o)
        end
      elseif answer and plan[answer] then
        list, at = plan[answer], 0
      end
      at = at + 1
      return { type = list[at] or "idle" }
    end
    return s
  end,
  info = function() return { triggers = { [0] = {}, [1] = {} } } end,
  arrival = function() return 10, 10 end,
}
local content = {
  game = { id = "dwds" },
  count = 9,
  growth = { gains = { [0] = gains } },
  skills = {},
  maps = maps,
  species = {
    [0] = species(0, 0),
    species(1, 1, { 3, 5 }),
    species(2, 2, {}, { boss = true }),
    species(3, 2, { 4 }),
    species(4, 3),
    species(5, 2),
    species(6, 1),
    species(7, 1),
    species(8, 2, {}, { partOf = 2 }),
    species(9, 2, {}, { partOf = 2 }),
  },
}
Mods.values = { rematch = true }
Mods.apply(content)
assert(not content.modError, content.modError)

local function new(seed)
  local state = { seed = seed, flags = {}, vars = {}, items = {}, map = 1 }
  for i = 0, 4 do
    state.flags[200 + i] = true
  end
  return state
end
local function day(state) Mods.tell(content, "day", state, content) end
local function kept(state) return state.modded.rematch.data end
local function waiting(state) return table.concat(kept(state).now, " ") end

-- only beaten ones come back, three at most, each in another area; the same seed gives the same ones
local s = new(7)
day(s)
assert(waiting(s) == "")
s.flags[302] = true
day(s)
assert(waiting(s) == "2@12")
for i = 301, 306 do
  s.flags[i] = true
end
for _ = 1, 9 do
  day(s)
end
assert(#kept(s).now == 3 and not (waiting(s):find("1@11") and waiting(s):find("6@16")))
local seen = {}
for seed = 1, 40 do
  local a, b = new(seed), new(seed)
  for i = 301, 306 do
    a.flags[i], b.flags[i] = true, true
  end
  day(a)
  day(b)
  assert(waiting(a) == waiting(b))
  seen[waiting(a)] = true
end
for i = 1, 6 do
  assert(seen[i .. "@" .. 10 + i], "every boss comes back in some playthrough: " .. i)
end

-- not where the player is, nor where the way is shut
s = new(7)
s.flags[301], s.map = true, 11
day(s)
assert(waiting(s) == "")
s.map, s.flags[200] = 1, nil
day(s)
assert(waiting(s) == "")
s.flags[200] = true

-- not where the story goes on: a scene, a battle, somebody to fight, the boss itself. Doors with a button only talk.
local function free(scene)
  scenes[11] = scene
  s.modded = nil
  day(s)
  return waiting(s) == "1@11"
end
assert(free(nil))
assert(not free({ arrive = { "say" } }) and not free({ arrive = { "battle" } }) and not free({ arrive = { "map" } }))
assert(not free({ [1] = { "say" } }) and not free({ [1] = { "battle" } }) and free({ [1] = { "map" } }))
assert(not free({ people = { [5] = { x = 300, y = 300 } }, [105] = { "say", "battle" } }))
assert(free({ people = { [5] = { x = 300, y = 300 } }, [105] = { "say" } }))
assert(not free({ people = { [5] = { x = 300, y = 300, sprite = 1 } } }))
assert(free({ people = { [5] = { x = 104, y = 96 } } }), "beside a machine")
assert(not free({ people = { [5] = { x = 104, y = 96 }, [6] = { x = 160, y = 100 } } }))
assert(free({ people = { [5] = { x = 104, y = 96 } } }))

-- in the field: beside the machine, it does not block the way; the talk, the battle, and what comes after a victory
local asked, fought
local field = { index = 11, p = { x = 160, y = 120 }, slots = {}, direction = function() return 3 end, events = {} }
function field:put(slot, o) self.slots[slot] = o end
function field.events:ask(text, options, done, who) asked = { text = text, options = options, done = done, who = who } end
function field.events:battle(q, done) fought = { q = q, done = done } end
local function enter()
  field.slots = {}
  Mods.tell(content, "place", s, content, field)
  return field.slots[M.slot]
end
local boss = enter()
assert(boss.x == 160 and boss.y == 100 and boss.sprite == 1 and boss.open)
boss.talk()
assert(
  #asked.options == 2 and asked.who.mon == 1 and boss.dir == 3 and asked.text:find("^rematch.hello") == 1 or asked.text
)
fought = nil
asked.done(1)
assert(not fought and field.slots[M.slot], "not now")
asked.done(0)
assert(fought.q.members[1] == 1 and fought.q.background == 7 and fought.q.music == 17)

local function rng(a) return a and 1 or 0 end
local function enemies(q, ...)
  local list = {}
  for i, id in ipairs({ ... }) do
    list[i] = require("src.state").newWild(content, id, { 1, 1 }, rng)
  end
  Mods.tell(content, "enemies", s, content, { fixed = true, mod = q and q.mod }, list, rng)
  return list
end
assert(enemies(nil, 1)[1].stats.hp == 100, "other battles stay as they are")
local e = enemies(fought.q, 1)[1]
assert(e.level == 11 and e.stats.hp > 115 and e.stats.hp < 160, "stronger by its level and by 15 %: " .. e.stats.hp)
assert(e.wild.expTotal > 115 and e.wild.exp[0] == e.wild.expTotal and e.wild.money > 115 and e.wild.food == 0)
fought.done(true)
asked.done()
assert(kept(s).wins["1@11"] == 1 and waiting(s) == "" and not field.slots[M.slot])

-- the second one is stronger again
kept(s).now = { "1@11" }
enter().talk()
asked.done(0)
local second = enemies(fought.q, 1)[1]
assert(second.level == 12 and second.stats.hp > e.stats.hp * 1.15 and second.wild.money > e.wild.money * 1.15)

-- After four victories the boss digivolves, one step at a time, and not beyond the last form; but only when three beaten
-- bosses are on that stage and three on the level the form needs
local function win()
  kept(s).now = { "1@11" }
  enter().talk()
  asked.done(0)
  fought.done(true)
  kept(s).now = { "1@11" }
  return enter().sprite
end
local function story(level, ...)
  for i = 1, 6 do
    s.flags[300 + i] = i == 1
    content.species[i].wild.level = 10
  end
  for _, i in ipairs({ ... }) do
    s.flags[300 + i], content.species[i].wild.level = true, level
  end
end
kept(s).wins["1@11"] = 2
story(30, 2, 3, 5)
assert(win() == 1, "not after three")
story(24, 2, 3, 5)
assert(win() == 1, "the others are not on the level it needs")
story(30, 2, 3)
assert(win() == 1, "only two are on its stage")
story(30, 2, 3, 5)
local to = enter().sprite
assert(kept(s).wins["1@11"] == 5 and (to == 3 or to == 5), "one of its next forms")
field.slots[M.slot].talk()
assert(asked.text == T("rematch.grown", "S1", "S" .. to), asked.text)
asked.done(0)
e = enemies(fought.q, 1)[1]
assert(e.id == to and e.level == 25 and e.stats.hp > second.stats.hp * 1.15, "on the level the form needs")
assert(e.wild.money > second.wild.money and content.species[1].wild.money == 100)
win()
field.slots[M.slot].talk()
asked.done(0)
assert(asked.text == T("rematch.again") and enemies(fought.q, 1)[1].level == 26, "it rises on from there")
story(30)
assert(enter().sprite == to, "it stays what it has become")
kept(s).grown["1@11"] = { id = 3, step = 1, at = 6, level = 24 }
kept(s).wins["1@11"] = 9
story(30, 2, 3, 5)
assert(win() == 3, "nobody is on the stage above yet")
for _, i in ipairs({ 2, 5, 6 }) do
  content.species[i].stage = 3
end
story(30, 2, 5, 6)
assert(win() == 4 and kept(s).grown["1@11"].step == 2)
content.species[2].stage, content.species[5].stage, content.species[6].stage = 2, 2, 1
seen = {}
story(30, 2, 3, 5)
for seed = 1, 30 do
  s.seed = seed
  kept(s).wins["1@11"], kept(s).grown = 3, {}
  seen[win()] = true
end
assert(seen[3] and seen[5], "the seed decides")
kept(s).wins["1@11"], kept(s).grown = 2, nil
assert(enter().sprite == 1, "a save from before with a form that came too early")
kept(s).wins["1@11"], kept(s).grown = 4, nil
story(30, 2, 3, 5)
to = enter().sprite
assert(to == 3 or to == 5, "a save from before with victories enough: one step")
kept(s).wins["1@11"] = 2
for _, g in ipairs({ 5, { id = 99, step = 1, at = 1, level = 9 }, { id = 3 }, { id = 3, step = 1, at = 7, level = 9 } }) do
  kept(s).grown = { ["1@11"] = g }
  assert(enter().sprite == 1, "a damaged one")
end

-- A form that another mod brought: the save has its name, as its number is another one in the next run. It waits while
-- that mod is off.
local Kept, Numbers = require("src.modding.kept"), require("src.modding.numbers")
local ours = Numbers.of("species", "other:7")
content.species[ours] = species(ours, 2)
local lines = content.species[1].evolutions
content.species[1].evolutions = { { target = ours, level = 25, needs = {} } }
story(30, 2, 3, 5)
kept(s).wins["1@11"], kept(s).grown = 4, {}
assert(enter().sprite == ours and kept(s).grown["1@11"].id == "other:7", "its name in the save")
field.slots[M.slot].talk()
assert(asked.text == T("rematch.grown", "S1", "S" .. ours))
s.modded = Kept.out({}, s, content).modded
assert(enter().sprite == ours, "after saving")
content.species[ours], content.species[1].evolutions = nil, lines
kept(s).wins["1@11"] = 9
assert(enter().sprite == 1 and kept(s).grown["1@11"].id == "other:7", "it waits")
content.species[ours] = species(ours, 2)
assert(enter().sprite == ours, "and comes back")
kept(s).grown["1@11"].id, kept(s).wins["1@11"] = ours, 4
to = enter().sprite
assert(to == 3 or to == 5, "a number from an older version says nothing")
content.species[ours] = nil

-- a boss whose species another mod brings digivolves like that one
content.species[1].kind, content.species[1].evolutions = 7, {}
content.species[7].evolutions = lines
kept(s).grown = {}
to = enter().sprite
assert(to == 3 or to == 5, "by the lines of its kind")
content.species[1].kind, content.species[1].evolutions, content.species[7].evolutions = nil, lines, {}
kept(s).grown = {}
story(10)

-- a giant: its parts get stronger with it
kept(s).now, field.index = { "2@12" }, 12
enter().talk()
asked.done(0)
assert(#fought.q.members == 3 and fought.q.places[1] == 2)
local giant = require("src.state").newWild(content, 2, { 1, 1 }, rng)
giant.parts = { [2] = require("src.state").newWild(content, 8, { 1, 1 }, rng) }
Mods.tell(content, "enemies", s, content, { mod = fought.q.mod }, { giant }, rng)
assert(giant.parts[2].level == 11 and giant.parts[2].stats.hp > 115)

-- the gate shows it; when the story has come to the place, another one takes the turn
local function gate()
  local areas = { { k = 0 }, { k = 1 }, { k = 2 } }
  Mods.tell(content, "areas", s, content, areas)
  return (areas[1].boss and "x" or "-") .. (areas[2].boss and "x" or "-") .. (areas[3].boss and "x" or "-")
end
assert(gate() == "-x-")
s.flags[303] = true
scenes[12] = { arrive = { "say" } }
s.flags[301] = nil
assert(gate() == "--x" and waiting(s) == "3@13")
scenes[13] = { [0] = { "battle" } }
assert(gate() == "---" and waiting(s) == "")

-- what a damaged save holds does no harm
for _, r in ipairs({ 5, {}, { days = "x", wins = 3, now = { 7, "no", "3@13", false } }, { wins = { ["3@13"] = {} } } }) do
  s.modded = { rematch = { data = r } }
  day(s)
  gate()
end
scenes[13] = nil
s.modded = { rematch = { data = { now = { "3@13" }, wins = { ["3@13"] = "x" } } } }
field.index = 13
assert(enter().sprite == 3)
Mods.undo(content)
assert(content.hooks == nil)
print("rematch ok")
