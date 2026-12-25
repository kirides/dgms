-- What a Digimon on the farm says when it has no favour to ask (Digimon World DS, 0x02285050, 0x022853EC, 0x0228478C;
-- Dawn 0x022841D8, 0x02283E94, 0x02284628, where its trainings and its friendship count instead of stress). Everybody
-- speaks from the file for its personality. News come first, each once: it is new there itself, somebody or something
-- else is, the player got another farm, or it does not like the player. Otherwise a topic by chance: small talk, its
-- friendship, stress, the food, the rank of the tamer, the time played, the forms known, a present, a question with a
-- prize, its next form.
--   m.news = { intro, mon, good, farm, plain = true }, farm.guest = { name, race } and farm.novelty = kind of goods,
--     state.newFarm = number of the farm
--   m.told = the friendship it has complained about
local Rules = require("data.rules")
local Items = require("src.items")
local Quests = require("src.quests")
local Num = require("src.num")
local C = {}

local TOPIC = {
  random = 16,
  friendship = 0x10,
  stress = 0x13,
  food = 0x17,
  rank = 0x1A,
  time = 0x20,
  forms = 0x21,
  gift = 0x22,
  quiz = 0x23,
  wish = 0x27,
  ready = 0x28,
  unready = 0x29,
  intro = 0x2A,
  own = 0x2C,
  hate = 0x38,
  dislike = 0x39,
  farm = 0x3A,
  mon = 0x3D,
  good = 0x40,
}
-- What new goods are about: topic - 0x40. Those for EXP and growth are news for their race only.
local GOODS = { hp = 0, sp = 0, exp = 1, atk = 2, def = 3, spd = 4, stress = 5, loyalty = 6, food = 7 }
local QUIZ = { [0] = 0, 0, 1, 2, 3, 2 } -- by stage

local function on(content) return content.farm and content.farm.chat end
local function race(content, m)
  local sp = content.species[m.id]
  return sp.base and sp.base.race or 0
end

local function neighbours(state, i, but, what)
  for _, o in ipairs(state.farm) do
    if o.farm == i and o ~= but then
      o.news = o.news or {}
      o.news[what] = true
    end
  end
end

-- m now lives on farm i
function C.arrived(state, content, m, i)
  if not on(content) then return end
  m.news = { intro = true }
  state.farms[i].guest = { name = m.name, race = race(content, m) }
  neighbours(state, i, m, "mon")
end

-- goods were placed on farm i
function C.placed(state, content, good, i)
  if not on(content) then return end
  state.farms[i].novelty = good.kind
  neighbours(state, i, nil, "good")
end

-- the player got farm i
function C.founded(state, content, i)
  if not on(content) then return end
  state.newFarm = i
  for _, l in ipairs({ state.party, state.reserve, state.farm }) do
    for _, m in ipairs(l) do
      m.news = m.news or {}
      m.news.farm = true
    end
  end
end

-- News m has: a topic and what to put into the text, or nil. Those that are out of date are forgotten.
local function news(state, content, m, inserts, rng)
  local n, f, r = m.news or {}, state.farms[m.farm or 0] or {}, race(content, m)
  local races = content.game.races
  if n.intro then
    n.intro = nil
    for k, id in pairs(on(content)[m.personality or 0].own or {}) do
      if id == m.id then return TOPIC.own + k end
    end -- some have words of their own
    return TOPIC.intro
  end
  local friend = m.loyalty or Rules.loyalty
  if friend < 20 and m.told ~= friend then
    m.told = friend
    return friend < 10 and TOPIC.hate or TOPIC.dislike
  end
  if n.farm then
    n.farm = nil
    local new = state.farms[state.newFarm or 0]
    local t = new and content.farm.types[new.type]
    if t then
      inserts[0], inserts[1] = new.name or t.name, races[r]
      return TOPIC.farm + (t.good == r and 0 or t.bad == r and 1 or 2)
    end
  end
  if n.mon then
    n.mon = nil
    local here = false
    for _, o in ipairs(state.farm) do
      here = here or f.guest and o ~= m and o.farm == m.farm and o.name == f.guest.name
    end
    if here then
      inserts[0] = f.guest.name
      return TOPIC.mon + (f.guest.race == r and 0 or 2)
    end
  end
  if n.good then
    n.good = nil
    for _, g in ipairs(state.goods or {}) do
      if g.farm == m.farm and g.kind == f.novelty then
        local e = content.farm.goods[g.kind].levels[1].effect
        local k = GOODS[e.what]
        if k and (e.what ~= "exp" or e.race == "all" or e.race == r) then
          inserts[0] = races[r]
          return TOPIC.good + k
        end
      end
    end
  end
  if n.plain then
    n.plain = nil
    return rng(TOPIC.random) - 1
  end -- after a present or a question: small talk
end

-- A topic by chance
local function topic(state, content, m, inserts, rng)
  local roll, k = rng(on(content)[m.personality or 0].weights[11]) - 1, 0
  local weights = on(content)[m.personality or 0].weights
  while weights[k + 1] <= roll do
    k = k + 1
  end
  if k >= 7 and k <= 9 and m.talked then k = 0 end -- presents and questions once a day
  if k == 1 then
    local v = m.loyalty or Rules.loyalty
    return TOPIC.friendship + (v < 50 and 0 or v < 90 and 1 or 2)
  elseif k == 2 and on(content).trains then
    local v = m.trained or 0
    return TOPIC.stress + (v < 1 and 0 or v < 3 and 1 or v < 5 and 2 or 3)
  elseif k == 2 then
    local v = m.stress or 0
    return TOPIC.stress + (v < 20 and 0 or v < 50 and 1 or v < 90 and 2 or 3)
  elseif k == 3 and on(content).trains then -- what the goods of its island bring and what is eaten there
    local eat, have = require("src.farm").food(state, content, m.farm)
    if eat > 0 and (have == eat or have <= math.floor(eat / 2) or have >= 2 * eat) then
      return TOPIC.food + (have == eat and 1 or have < eat and 0 or 2)
    end
  elseif k == 3 then
    local eat, yield = require("src.farm").food(state, content)
    local have = (state.food or 0) + yield
    return TOPIC.food + (have < eat and 0 or have > 2 * eat and 2 or 1)
  elseif k == 4 and not on(content).trains then
    return TOPIC.rank + math.min(5, state.rank or 0)
  elseif k == 5 then
    local minutes = math.floor((state.time or 0) / 60)
    inserts[0], inserts[1] = ("%2d"):format(math.floor(minutes / 60)), ("%2d"):format(minutes % 60)
    return TOPIC.time
  elseif k == 6 then
    local n = 0
    for _ in pairs(state.owned or {}) do
      n = n + 1
    end
    inserts[0] = ("%3d"):format(n)
    return TOPIC.forms
  elseif k == 7 then
    return TOPIC.gift
  elseif k == 8 then
    return TOPIC.quiz + (QUIZ[Quests.stage(content, m.id)] or 0)
  elseif k == 9 then
    return TOPIC.wish
  elseif k == 10 then
    local options, able = require("src.evolve").options(state, content, m), {}
    for _, o in ipairs(options) do
      if o.ok then able[#able + 1] = o end
    end
    if #able > 0 then
      if on(content).trains then inserts[0] = content.species[able[#able > 1 and rng(#able) or 1].id].name end
      return TOPIC.ready
    end
    if #options > 0 or not on(content).trains then return TOPIC.unready end
  end
  return rng(TOPIC.random) - 1
end

-- A talk to run like a script (requests say, choice, stop); after "stop" .got is the number of an item m gave. nil when
-- the game has none. text(file, i, inserts) -> string; rng(n) -> 1..n
function C.talk(state, content, m, text, rng)
  local chat = on(content)
  if not chat then return nil end
  rng = rng or love.math.random
  local own, sp = chat[m.personality or 0], content.species[m.id]
  local inserts = { [0] = content.game.races[race(content, m)], sp.name, m.name }
  local t = news(state, content, m, inserts, rng) or topic(state, content, m, inserts, rng)
  local lines, self = own.lines[t], {}
  local file = chat.files + (m.personality or 0)
  local function say(i) coroutine.yield({ type = "say", text = text(file, i, inserts), name = m.name }) end
  local function present(i)
    self.got = own.gifts[i]
    Items.add(state, content, self.got)
  end
  local co = coroutine.create(function()
    if t >= TOPIC.quiz and t <= TOPIC.wish then -- question, right answer, wrong one, what it says to each
      say(lines[1])
      local swap = rng(2) == 2
      local a, b = text(file, lines[2], inserts), text(file, lines[3], inserts)
      local picked = coroutine.yield({ type = "choice", options = swap and { b, a } or { a, b } })
      local right = (picked == 0) ~= swap
      if t == TOPIC.wish and chat.trains then
        m.loyalty = Num.clamp((m.loyalty or Rules.loyalty) + (right and 5 or -5), 0, 100)
      elseif t == TOPIC.wish then
        m.stress = Num.clamp((m.stress or 0) + (right and -5 or 5), 0, 100)
      elseif right then
        present(t - TOPIC.quiz + 1)
      end
      say(lines[right and 4 or 5])
    else
      for _, i in ipairs(lines) do
        say(i)
      end
      if t == TOPIC.gift then present(5) end
    end
    if t >= TOPIC.gift and t <= TOPIC.wish then
      m.news = m.news or {}
      m.news.plain = true
    end -- marks 0x80 to 0x200, DS 0x02292624, Dawn 0x0228F95C
    require("src.farm").greet(state, content, m)
    return { type = "stop" }
  end)
  function self:resume(answer)
    if coroutine.status(co) == "dead" then return { type = "stop" } end
    local ok, q = coroutine.resume(co, answer)
    if not ok then error(q, 0) end
    return q
  end
  self.topic = t
  return self
end

return C
