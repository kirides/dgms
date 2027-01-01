-- The battle rules of Super Xros Wars (src/sxcombat.lua) with made-up Digimon
local L = require("src.sxcombat")

local function rng(list) -- the numbers of the list, then always the middle
  return function(n)
    local v = table.remove(list, 1) or math.ceil(n / 2)
    return math.min(n, v)
  end
end
local function skill(t)
  local s =
    { id = 1, name = "Hit", sp = 0, acc = 200, crit = 0, element = 1, look = 0, kind = 0, targets = 4, hits = 1 }
  s.does = { { kind = 0, chance = 100, value = 50 } }
  for k, v in pairs(t or {}) do
    s[k] = v
  end
  return s
end
local function one(t)
  local m = { id = 1, name = "A", level = 20, hp = 1000, sp = 100, skills = {} }
  m.stats = { hp = 1000, sp = 100, atk = 200, def = 100, spirit = 100, spd = 50 }
  for k, v in pairs(t) do
    m[k] = v
  end
  return m
end
local function following(units) -- who is next, and begins
  local m = L.next(units)
  L.beginTurn(m, rng({}))
  return m
end
local content = { species = { {}, {}, {}, [7] = {} }, items = {}, skills = { skill() }, game = {} }

do -- the fastest first, strong enemies several times, everybody once in a round
  local a, b, c = one({ name = "a" }), one({ name = "b", rear = true }), one({ name = "c", enemy = true })
  a.stats.spd, b.stats.spd, c.stats.spd = 10, 30, 20
  c.wild = { times = 2 }
  local units = { a, b, c }
  L.begin(content, units)
  local order = {}
  for i = 1, 8 do
    order[i] = following(units).name
  end
  assert(table.concat(order) == "bccabcca", table.concat(order))
end

do -- who stands behind and who guards: half of it; a weakness twice, a resistance a quarter
  local a, d = one({}), one({ enemy = true })
  L.begin(content, { a, d })
  local function n() return (L.damage(a, d, skill(), 50, rng({}))) end
  local full = n()
  a.rear = true
  assert(n() == math.floor(full / 2))
  a.rear, d.guarding = nil, true
  assert(n() == math.floor(full / 2))
  d.guarding, d.resist = nil, { [0] = 500, 400 }
  assert(n() == 2 * full)
  d.resist[1] = 600
  assert(n() == math.floor(full / 4))
end

do -- the last boss
  local strikes = {}
  for i = 1, 6 do
    content.skills[10 + i] = skill({ id = 10 + i, name = "Sword", element = i })
  end
  content.skills[20] = skill({ id = 20, name = "Later" })
  content.game.finale = { id = 2, into = 3, ally = 7, strikes = { 11, 16 }, texts = { 5, 1, 2, 3 } }
  content.message = function(file, i) return file .. "-" .. i end
  content.species[2].wild = { times = 1 }
  content.species[3].wild = { times = 3, level = 99, atk = 7, def = 8, spirit = 9, spd = 10, weights = { [20] = 100 } }
  content.species[3].wild.skills = { { id = 20 } }
  local a, b = one({ id = 7, name = "ally" }), one({ name = "b" })
  local boss = one({ id = 2, name = "boss", enemy = true, sp = -1, skills = { content.skills[1] } })
  boss.stats.spd = 99
  local units = { a, b, boss }
  L.begin(content, units)
  local function turn() -- a whole round: what was said after the boss acted
    assert(following(units) == boss)
    local s = L.choose(boss, { boss }, { a, b }, nil, rng({}))
    local words, changed = L.after(boss, units)
    while following(units) ~= b do
    end
    return s, words, changed
  end
  for round = 0, 7 do
    local s, words = turn()
    assert(#(s.parts or {}) == (round % 4 == 3 and 6 or 0), round)
    assert(words == (round % 4 == 2 and "ally: 5-3" or nil), round)
    if s.parts then strikes = s end
  end
  assert(L.hits(strikes) == 6)
  local r = L.use(boss, strikes, { a, b }, rng({}), { a, b })
  assert(#r.strikes == 6 and r.strikes[1].on[1].enemy == nil and r.strikes[6].to == #r)
  a.hp = 0
  for _, s in ipairs(L.use(boss, strikes, { a, b }, rng({}), { a, b }).strikes) do
    assert(s.on[1] == b, "nobody who has fallen")
  end
  a.hp, b.hp, boss.hp = 1000, 1000, 499
  local _, words, changed = turn()
  assert(changed and words == "boss: 5-1" and boss.stats.atk == 7 and boss.stats.hp == 1000 and boss.hp == 499)
  local seen = {}
  for i = 1, 5 do
    seen[i] = following(units).name
  end
  assert(table.concat(seen, " ") == "ally b boss boss boss", table.concat(seen, " "))
  assert(L.choose(boss, { boss }, { a, b }, nil, rng({})).id == 20)
  L.clear(units)
  assert(boss.finale == nil and a.sure == nil)
end
