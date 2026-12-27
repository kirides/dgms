-- People, bosses and quests of mods. They stand in a place next to what the game itself has there, and their talk is the
-- engine's own; scripts of the game are never changed. Written by mods as docs/modding.md says, put together by
-- src/modding/api.lua: content.stories = { people = { ... }, quests = { ... } }, a person = { key, mod, name, map, x, y,
-- look (field sprite) or kind (species), face, needs, boss or quest or words or talk }.
-- Kept in the save: state.modded[mod] = { quests = { [id] = { from = { [goal] = beaten before }, done } }, bosses =
-- { [id] = victories }, data = what the mod itself keeps }.
local Grown = require("src.grown")
local Items = require("src.items")
local Manifest = require("src.modding.manifest")
local Rules = require("data.rules")
local T = require("src.lang").text
local S = {}
local FIRST, LAST = 46, 24 -- slots of a place tried for them, from above; the scripts of the games begin at 4

function S.data(state, mod)
  if type(state.modded) ~= "table" then state.modded = {} end
  local all = state.modded
  if type(all[mod]) ~= "table" then all[mod] = {} end
  local d = all[mod]
  for _, k in ipairs({ "quests", "bosses", "data" }) do
    if type(d[k]) ~= "table" then d[k] = {} end
  end
  return d
end

function S.quest(state, q)
  local r = S.data(state, q.mod).quests[q.id]
  return type(r) == "table" and r or nil
end
function S.wins(state, mod, boss)
  local n = S.data(state, mod).bosses[boss]
  return type(n) == "number" and n or 0
end

local function owns(state, species)
  for _, l in ipairs({ state.party, state.reserve or {}, state.farm or {} }) do
    for _, m in ipairs(l) do
      if m.id == species then return true end
    end
  end
  return false
end

local function highest(state)
  local n = 0
  for _, l in ipairs({ state.party, state.reserve or {} }) do
    for _, m in ipairs(l) do
      n = math.max(n, m.level)
    end
  end
  return n
end

-- One condition or goal: how much of it there is and how much is needed. from: how many were beaten before
local function amount(state, g, from)
  if g.defeat then return (state.beaten and state.beaten[g.defeat] or 0) - (from or 0), g.count end
  if g.item then return Items.free(state, g.item), g.count end
  if g.have then return owns(state, g.have) and 1 or 0, 1 end
  if g.boss then return S.wins(state, g.mod, g.boss), g.count end
  if g.quest or g.accepted then
    local r = S.data(state, g.mod).quests[g.quest or g.accepted]
    return type(r) == "table" and (r.done or g.accepted) and 1 or 0, 1
  end
  if g.level then return highest(state), g.level end
  if g.rank then return state.rank or 0, g.rank end
  if g.flag then return state.flags[g.flag] and 1 or 0, 1 end
  if g.test then return g.test(state) and 1 or 0, 1 end
  return 1, 1
end

local function count(state, g, from)
  local have, want = amount(state, g, from)
  if g.no then return have < want and 1 or 0, 1 end -- is = false
  return have, want
end

function S.met(state, needs)
  for _, g in ipairs(needs or {}) do
    local have, want = count(state, g)
    if have < want then return false end
  end
  return true
end

local function named(content, kind, id) return content[kind][id] and content[kind][id].name or "?" end

-- A goal in words, with how far it is
function S.goal(state, content, g, from)
  local have, want = count(state, g, from)
  have = math.max(0, math.min(have, want))
  local text
  if g.text then
    text = Manifest.words(g.text)
  elseif g.defeat then
    text = T("modquest.defeat", named(content, "species", g.defeat))
  elseif g.item then
    text = T("modquest.bring", named(content, "items", g.item))
  elseif g.have then
    text = T("modquest.have", named(content, "species", g.have))
  elseif g.boss then
    text = T("modquest.boss", g.title and Manifest.words(g.title) or g.boss)
  elseif g.level then
    text = T("modquest.level", g.level)
  else
    text = T("modquest.other")
  end
  return want > 1 and not g.level and ("%s (%d/%d)"):format(text, have, want) or text, have >= want
end

-- What the quest pages show: { { quest, state = "active", "ready" or "done", steps = { text }, reward = { text } } }
function S.quests(state, content)
  local out = {}
  for _, q in ipairs(content.stories and content.stories.quests or {}) do
    local r = S.quest(state, q)
    if r then
      local row = { quest = q, state = "ready", steps = {}, reward = S.reward(content, q.reward) }
      for i, g in ipairs(q.goals) do
        local text, met = S.goal(state, content, g, type(r.from) == "table" and r.from[i])
        row.steps[i] = text
        if not met then row.state = "active" end
      end
      if r.done then row.state = "done" end
      out[#out + 1] = row
    end
  end
  table.sort(out, function(a, b) return (a.state == "done" and 1 or 0) < (b.state == "done" and 1 or 0) end)
  return out
end

function S.reward(content, r)
  local out = {}
  if not r then return out end
  if r.points then out[#out + 1] = T("points", r.points) end
  if r.money then out[#out + 1] = T("bit", r.money) end
  for _, i in ipairs(r.items or {}) do
    out[#out + 1] = named(content, "items", i.id) .. (i.n > 1 and " x" .. i.n or "")
  end
  if r.digimon then out[#out + 1] = named(content, "species", r.digimon.id) end
  return out
end

-- Is there room for all of it?
local function fits(state, content, r)
  for _, i in ipairs(r and r.items or {}) do
    if Items.room(state, content, i.id) < i.n then return false end
  end
  local size = Rules.partySize
  return not (r and r.digimon) or #state.party + #state.reserve + #state.farm < size.all
end

local function pay(state, content, r)
  if not r then return end
  if r.points then Items.points(state, r.points) end
  if r.money then Items.pay(state, r.money) end
  for _, i in ipairs(r.items or {}) do
    Items.add(state, content, i.id, i.n)
  end
  if r.digimon then require("src.state").join(state, content, r.digimon.id, r.digimon.level) end
end
S.pay = pay

-- talk -----------------------------------------------------------------------------------------------------------------

-- Says texts one after the other, then done()
local function say(events, list, who, done)
  local i = 0
  local function go()
    i = i + 1
    if list[i] then return events:ask(list[i], nil, go, who) end
    if done then done() end
  end
  go()
end

local function questTalk(state, content, field, p, who, over)
  local q, events = p.quest, field.events
  local r = S.quest(state, q)
  local function w(key, own) return q.words[key] and Manifest.words(q.words[key]) or own end
  if not r then
    local text = w("ask", T("modquest.ask"))
    return events:ask(text, { T("modquest.yes"), T("modquest.no") }, function(answer)
      if answer ~= 0 then return over() end
      local from = {}
      for i, g in ipairs(q.goals) do
        if g.defeat then from[i] = state.beaten and state.beaten[g.defeat] or 0 end
      end
      S.data(state, q.mod).quests[q.id] = { from = from }
      say(events, { w("accept", T("modquest.accept")) }, who, over)
    end, who)
  end
  if r.done then return say(events, { w("thanks", T("modquest.thanks")) }, who, over) end
  local left = {}
  for i, g in ipairs(q.goals) do
    local text, met = S.goal(state, content, g, type(r.from) == "table" and r.from[i])
    if not met then left[#left + 1] = text end
  end
  if #left > 0 then return say(events, { w("busy", T("modquest.busy")), table.concat(left, "\n") }, who, over) end
  if not fits(state, content, q.reward) then return say(events, { T("modquest.full") }, who, over) end
  for _, g in ipairs(q.goals) do
    if g.item and not (g.keep or g.no) then Items.remove(state, g.item, g.count) end
  end
  pay(state, content, q.reward)
  r.done, r.from = true, nil
  local texts, got = { w("done", T("modquest.done")) }, S.reward(content, q.reward)
  if #got > 0 then texts[2] = T("modquest.got", table.concat(got, ", ")) end
  say(events, texts, who, over)
end

local function bossTalk(state, content, field, p, who, over)
  local b, events = p.boss, field.events
  local function w(key, own) return b.words[key] and Manifest.words(b.words[key]) or own end
  events:ask(w("hello", T("modboss.hello")), { T("modboss.yes"), T("modboss.no") }, function(answer)
    if answer ~= 0 then return over() end
    events.busy = true
    local members, places = {}, nil
    for i, m in ipairs(b.members) do
      members[i] = m.id
      if m.place then
        places = places or {}
        places[i] = m.place
      end
    end
    if places and #places < #members then places = nil end
    events:battle({
      members = members,
      places = places,
      background = b.background,
      music = b.music,
      mod = { modboss = b },
    }, function()
      local d, texts = S.data(state, b.mod), { w("won", T("modboss.won")) }
      local first = S.wins(state, b.mod, b.id) == 0
      d.bosses[b.id] = S.wins(state, b.mod, b.id) + 1
      if (first or b.returns) and b.reward and fits(state, content, b.reward) then
        pay(state, content, b.reward)
        texts[2] = T("modquest.got", table.concat(S.reward(content, b.reward), ", "))
      end
      say(events, texts, who, over)
    end)
  end, who)
end

-- places ---------------------------------------------------------------------------------------------------------------

local here = setmetatable({}, { __mode = "k" }) -- [field] = { map, [key] = the object that stands there }

local function visible(state, p)
  if p.boss then return S.met(state, p.boss.needs) and (p.boss.returns or S.wins(state, p.boss.mod, p.boss.id) == 0) end
  if p.quest then
    local r = S.quest(state, p.quest)
    if r and r.done then return p.stays end
    return r ~= nil or S.met(state, p.quest.needs)
  end
  return S.met(state, p.needs)
end

local function slotOf(field, o)
  for slot, x in pairs(field.slots) do
    if x == o then return slot end
  end
end

local put
local function talk(state, content, field, p, object)
  local slot = slotOf(field, object)
  if not slot then return end
  object.dir = field.direction(field.p.x - object.x, field.p.y - object.y, true)
  local name = p.name and Manifest.words(p.name) or p.kind and named(content, "species", p.kind) or nil
  local face = p.face or p.kind and content.species[p.kind].face
  -- strip: which one of Lost Evolution (src/ui/strip.lua), below and with the name over it, with a portrait or without
  local who = { slot = slot, name = name, mon = p.kind, face = face, strip = { face and 7 or 5 } }
  local function over()
    field.events.busy = false
    put(state, content, field)
  end
  if p.boss then return bossTalk(state, content, field, p, who, over) end
  if p.quest then return questTalk(state, content, field, p, who, over) end
  local own = p.talk and p.talk(state) -- says something else than the words
  if type(own) ~= "table" or #own == 0 then own = Manifest.isWords(own) and { own } or p.words end
  local list = {}
  for _, w in ipairs(own or {}) do
    list[#list + 1] = Manifest.isWords(w) and Manifest.words(w) or nil
  end
  if #list > 0 then say(field.events, list, who, over) end
end

function put(state, content, field)
  local at = here[field]
  if not at or at.map ~= field.index then
    at = { map = field.index }
    here[field] = at
  end
  for _, p in ipairs(content.stories.people) do
    if p.map == field.index then
      local object = at[p.key]
      local slot = object and slotOf(field, object)
      if not visible(state, p) then
        if slot then field:put(slot, nil) end
        at[p.key] = nil
      elseif not slot then
        local free
        for s = FIRST, LAST, -1 do
          free = free or not field.slots[s] and s or nil
        end
        local sprite = p.look or p.kind and content.species[p.kind].walker
        if free and sprite then
          field:put(free, { sprite = sprite, x = p.x, y = p.y, dir = p.dir, open = true })
          object = field.slots[free]
          if object then
            object.reach = p.reach
            object.talk = function() talk(state, content, field, p, object) end
            at[p.key] = object
          end
        end
      end
    end
  end
end

-- The enemies of a boss get the level and strength it says
local function enemies(state, content, wild, list, rng)
  local b = wild.mod and wild.mod.modboss
  if not b then return end
  local St = require("src.state")
  for i, m in ipairs(list) do
    local own = b.members[i]
    if own and (own.level or own.strength) then
      local function record(id)
        local w = content.species[id].wild
        if own.level then w = Grown.level(content, w, own.level, true) end
        return own.strength and Grown.stronger(w, own.strength, true) or w
      end
      for place, part in pairs(m.parts or {}) do
        m.parts[place] = St.newWild(content, part.id, Rules.wildLevels, rng, record(part.id))
      end
      if content.species[m.id].wild then list[i] = St.newWild(content, m.id, Rules.wildLevels, rng, record(m.id)) end
    end
  end
end

-- Called once for all mods, after the last one (src/mods.lua)
function S.hooks(content, set)
  local hooks = {}
  for k, list in pairs(content.hooks or {}) do
    hooks[k] = list
  end
  for name, f in pairs({ place = put, enemies = enemies }) do
    local list = {}
    for i, g in ipairs(hooks[name] or {}) do
      list[i] = g
    end
    list[#list + 1] = name == "place" and function(state, c, field) f(state, c, field) end or f
    hooks[name] = list
  end
  set(content, "hooks", hooks)
end

return S
