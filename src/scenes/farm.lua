-- The farm: a picture with the Digimon and goods on their places, and next to it what can be done there. One does not
-- walk around on it. The rules are in src/farm.lua, src/evolve.lua and src/quests.lua.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local Sound = require("src.sound")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local Picture = require("src.ui.farmpicture")
local App = require("src.app")
local St = require("src.state")
local Farm = require("src.farm")
local Evolve = require("src.evolve")
local Quests = require("src.quests")
local Chat = require("src.chat")
local List = require("src.ui.list")
local Icons = require("src.ui.icons")
local Dialog = require("src.ui.dialog")
local Text = require("src.ui.farmtext")
local Training = require("src.ui.training")
local Tool = require("src.ui.farmtool")
local Walk = require("src.ui.farmwalk")
local U = require("data.ui.farm")
local Rules = require("data.rules")
local Typed = require("src.typed")

local F = {}
F.__index = F
local rng = love.math.random

-- done: called when the player leaves
function F.new(index, done)
  local self = setmetatable({ i = index or 1, t = 0, stack = {}, actors = {}, done = done }, F)
  self:open(self.main)
  return self
end

-- An island has a tune of its own
function F:tune()
  local f, boards = App.state.farms[self.i], App.content.farm.music
  local tune = f and boards and boards[f.music or 0].tune
  if tune then
    Sound.music(tune)
  else
    Sound.scene("farm")
  end
end

function F:enter()
  Input.padVisible = false
  self:tune()
end

function F:resume()
  Input.padVisible = false
  self:tune()
  self:refresh()
end

-- Pages: the panel shows the last one of the stack. build(self) returns title and rows; a row has act(), and optionally
-- m, good or place = number of a place for goods (lit up on the picture, which moves there), try = a good shown there
-- as it would look, and lines (text below the list). tool: what one has in the hand there, see src/ui/farmtool.lua
function F:open(build, tool)
  self.stack[#self.stack + 1] = { build = build, list = List.new(), tool = tool }
  self.note = nil
  self:refresh()
end

function F:back()
  if #self.stack > 1 then
    self.stack[#self.stack] = nil
    self:refresh()
  else
    Scenes.pop()
    if self.done then self.done() end
  end
end

function F:home()
  for k = #self.stack, 2, -1 do
    self.stack[k] = nil
  end
  self:refresh()
end

function F:page() return self.stack[#self.stack] end
function F:refresh()
  local p = self:page()
  local title, rows = p.build(self)
  p.title = title
  p.list:set(rows)
end

function F:farm() return App.state.farms[self.i] end
function F:switch(by)
  local n = #App.state.farms
  Sound.answer("turn")
  self.i = (self.i - 1 + by) % n + 1
  Farm.show(App.state, App.content, self.i)
  self:tune()
  self.stack = {}
  self:open(self.main)
end

-- The pages -------------------------------------------------------------------
-- The first page has a part for those who live here, one for the goods and one for the rest: each adds its rows.

function F:lodgerRows(rows)
  local st, content = App.state, App.content
  local all, room = Farm.digimon(st, self.i), (Farm.room(st, content, self.i))
  rows[#rows + 1] = { title = T("farm.digimon", #all, #all + math.max(0, room)) }
  for _, m in ipairs(all) do
    rows[#rows + 1] = {
      label = m.name,
      right = self:wants(m) and "!  " .. T("lv", m.level) or T("lv", m.level),
      m = m,
      act = function()
        self:open(function() return self:one(m) end)
      end,
    }
  end
  if room > 0 then
    rows[#rows + 1] = { label = T("farm.bring"), dim = true, act = function() self:open(self.bring) end }
  end
end

-- Each place for goods has its row, the empty ones too, with the number it has on the picture
function F:goodRows(rows)
  local st, content = App.state, App.content
  local _, space = Farm.room(st, content, self.i)
  local goods = Farm.goods(st, self.i)
  local places, at = math.max(Farm.places(st, content, self.i), #goods), {}
  for _, g in ipairs(goods) do
    at[g.place], places = g, math.max(places, g.place)
  end
  local taken, most = Farm.memory(st, content, self.i)
  rows[#rows + 1] = { title = T("farm.goods", #goods, places), right = most and T("farm.memoryof", taken, most) or nil }
  if content.game.farm.tool then
    local n = #Farm.trainings(st, content, self.i)
    rows[#rows + 1] = {
      label = T("farm.training"),
      right = tostring(n),
      dim = n == 0,
      lines = { T(n == 0 and "farm.goodstrain" or "farm.tooltext") },
      act = function()
        if n > 0 then return self:open(self.tools) end
        Sound.answer("no")
        self:say(T("farm.goodstrain"))
      end,
    }
  end
  for k = 1, places do
    local g = at[k]
    if g then
      rows[#rows + 1] = {
        label = k .. ". " .. content.farm.goods[g.kind].name,
        place = k,
        icon = Icons.good(g.kind, g.level),
        right = not content.farm.music and T("lv", g.level) or nil,
        good = g,
        lines = Text.goods(g.kind, g.level, g.left),
        act = function()
          self:open(function() return self:oneGood(g) end)
        end,
      }
    else
      rows[#rows + 1] = {
        label = k .. ". " .. T("farm.empty"),
        icon = false,
        dim = true,
        place = k,
        lines = { T(space > 0 and "farm.emptyplace" or "farm.nomemory") },
        act = function()
          if space > 0 then
            self:open(function() return self:putUp(k) end)
          else
            self:say(T("farm.nomemory"))
          end
        end,
      }
    end
  end
end

function F:farmRows(rows)
  local st, content = App.state, App.content
  local function add(row) rows[#rows + 1] = row end
  add({ title = T("farm.title") })
  local team = Farm.team(st, content)
  if team then
    add({
      label = T("farm.team"),
      right = T("farm.of", #team, content.game.farm.expedition.team),
      lines = { T("farm.teamtext") },
      act = function() self:open(self.team) end,
    })
  end
  if content.game.evolve and content.evolve then
    add({
      label = T("farm.create"),
      right = tostring(#Evolve.convertible(st, content)),
      act = function() self:open(self.create) end,
    })
  end
  local function rename(name, kept)
    local f = self:farm()
    f.name, f.kept = name, kept
  end
  add({
    label = T("farm.rename"),
    act = function()
      self:rename(T("farm.newname"), Farm.longest(content), Farm.name(st, content, self.i), rename, self:farm().kept)
    end,
  })
  if App.farmReport then
    local function refresh() self:refresh() end
    add({
      label = T("farm.last"),
      act = function() Scenes.push(require("src.scenes.report").new(App.farmReport, refresh, self.i)) end,
    })
  end
  add({ label = T("farm.leave"), act = function() self:back() end })
end

function F:main()
  local rows = {}
  self:lodgerRows(rows)
  self:goodRows(rows)
  self:farmRows(rows)
  return nil, rows
end

function F:rename(title, max, text, set, kept)
  Scenes.push(require("src.scenes.naming").new({
    title = title,
    max = max,
    text = #text <= max and text or "",
    kept = #text <= max and kept or nil,
    ask = true,
    back = true,
    done = function(name, kept)
      if name then set(name, kept) end
      self:refresh()
    end,
  }))
end

-- Does it have something to say about a favour?
function F:wants(m)
  local st, content = App.state, App.content
  if not content.quests then return false end
  local q = Quests.active(st, content)
  if m.favor then return q ~= nil and Quests.ready(st, q) end
  return Quests.offer(st, content, m) ~= nil
end

function F:one(m)
  local st, content, rows = App.state, App.content, {}
  local function add(label, act, dim, right)
    rows[#rows + 1] = { label = label, act = act, m = m, dim = dim, right = right }
  end
  local island = content.farm.music ~= nil -- there is no stress there
  local drills = content.game.farm.trainings_a_day -- 0: nobody trains in this game
  add(T("farm.talk"), function() self:talk(m) end, false, self:wants(m) and "!" or nil)
  local trainings = Farm.trainings(st, content, self.i)
  if drills ~= 0 and not content.game.farm.tool then
    add(T("farm.train"), function()
      self:open(function() return self:training(m) end)
    end, #trainings == 0, tostring(#trainings))
  end
  if content.game.farm.meal then
    add(T("farm.meal"), function() self:feed(m) end, m.egg or m.fed or (m.trained or 0) == 0)
  end
  if content.game.evolve and content.evolve then
    add(m.egg and T("farm.hatch") or T("farm.change"), function() Scenes.push(require("src.scenes.evolve").new(m)) end)
  end
  add(T("farm.along"), function()
    self:open(function() return self:along(m) end)
  end, m.favor)
  add(T("farm.renameone"), function()
    self:rename(
      T("farm.nameone", content.species[m.id].name),
      Rules.names.digimon,
      m.name,
      function(name, letters) St.rename(content, m, name, letters) end,
      Typed.kept(content, m)
    )
  end)
  if Farm.team(st, content) and not m.egg then
    add(T("farm.send"), function()
      self:say(Farm.send(st, content, m, true) and T("farm.sent", m.name) or T("farm.teamfull"))
      self:home()
    end)
  end
  if #st.farms > 1 then add(T("farm.moveone"), function()
    self:open(function() return self:move(m) end)
  end) end
  for _, r in ipairs(rows) do
    r.lines = {
      T("farm.level", m.level, m.aptitude or 99, m.stats.hp, m.stats.sp),
      App.has("spirit") and T("farm.values", m.stats.atk, m.stats.def, m.stats.spirit or 0, m.stats.spd)
        or T("farm.valuesshort", m.stats.atk, m.stats.def, m.stats.spd),
      drills == 0 and T("farm.friendonly", m.loyalty or Rules.loyalty)
        or content.game.farm.meal and T("farm.strength", m.loyalty or Rules.loyalty, drills - (m.trained or 0), drills)
        or island and T("farm.friendtrain", m.loyalty or Rules.loyalty, m.trained or 0, drills)
        or T("farm.stressfriend", m.stress or 0, m.loyalty or 33),
      m.favor and T("farm.favor") or nil,
    }
  end
  return m.name, rows
end

function F:training(m)
  local st, content, rows = App.state, App.content, {}
  local most = content.game.farm.trainings_a_day
  for _, t in ipairs(Farm.trainings(st, content, self.i)) do
    rows[#rows + 1] = {
      label = t.name,
      right = t.stress and T("farm.stressby", t.stress),
      m = m,
      dim = most and (m.trained or 0) >= most or t.stress and (m.stress or 0) + t.stress > content.game.farm.maxStress,
      lines = {
        Text.flow(t.text or ""),
        { text = Text.effect(t.effect), color = { 0.6, 1, 0.7 } },
        most and content.game.farm.meal and T("farm.strong", most - (m.trained or 0), most)
          or most and T("farm.today", m.trained or 0, most)
          or T("farm.stressnow", m.stress or 0),
      },
      act = function()
        local ok, got, levels, outcome = Farm.train(st, content, m, t.id, rng)
        self.scene = ok and outcome and Training.new(m, t, outcome) or nil
        if not ok then
          self:say(got == "stress" and T("farm.tired", m.name) or T("farm.nothere"))
        elseif not got then
          self:say(T("farm.tried", m.name))
        elseif outcome == 1 then
          self:say(m.name .. ": " .. T("effect.wrong") .. " " .. Text.change(got))
        else
          self:say(T(levels > 0 and "farm.trainedlevel" or "farm.trained", m.name, Text.change(got), m.level))
        end
        self:refresh()
      end,
    }
  end
  if #rows == 0 then
    rows[1] = { label = T("farm.nothingtrain"), dim = true, m = m, lines = { T("farm.goodstrain") } }
  end
  return T("farm.training"), rows
end

-- Where a training begins with its tool: the tools that the goods here offer, then whom one uses it on
function F:tools()
  local content, rows = App.content, {}
  for _, t in ipairs(Farm.trainings(App.state, content, self.i)) do
    rows[#rows + 1] = {
      label = t.name,
      right = T("farm.stressby", t.stress),
      icon = content.trainingIcon and content.trainingIcon(t.id) or false,
      lines = { Text.flow(t.text or ""), { text = Text.effect(t.effect), color = { 0.6, 1, 0.7 } } },
      act = function()
        self:open(function() return self:partners(t) end, Tool.new(t, self:right(), 60))
      end,
    }
  end
  return T("farm.training"), rows
end

function F:partners(t)
  local rows = {}
  for _, m in ipairs(Farm.digimon(App.state, self.i)) do
    rows[#rows + 1] = {
      label = m.name,
      right = (m.stress or 0) .. "%",
      m = m,
      dim = (m.stress or 0) + t.stress > App.content.game.farm.maxStress,
      lines = {
        { text = t.name .. ": " .. Text.effect(t.effect), color = { 0.6, 1, 0.7 } },
        T("farm.stressby", t.stress),
        T("farm.stressfriend", m.stress or 0, m.loyalty or Rules.loyalty),
      },
      act = function() self:use(t, m) end,
    }
  end
  if #rows == 0 then rows[1] = { label = T("farm.nobody"), dim = true } end
  return T("farm.whotrains"), rows
end

-- The tool stays in the hand afterwards. That somebody is too tired is told by the bar, a failure by the bubble.
function F:use(t, m)
  local ok, got, levels, outcome = Farm.train(App.state, App.content, m, t.id, rng)
  if not ok then return Sound.answer("no") end
  self.scene = Training.new(m, t, outcome)
  if got then
    self:say(T(levels > 0 and "farm.trainedlevel" or "farm.trained", m.name, Text.change(got), m.level))
  elseif not self.scene then
    self:say(T("farm.tried", m.name))
  end
  self:refresh()
end

function F:feed(m)
  local how, why = Farm.feed(App.state, App.content, m, rng)
  self:say(T(how and "farm.meal" .. how or "farm.meal" .. why, m.name), how and m.name)
  self:refresh()
end

local function travellers()
  local out = {}
  for _, l in ipairs({ "party", "reserve" }) do
    for _, m in ipairs(App.state[l]) do
      out[#out + 1] = m
    end
  end
  return out
end

function F:along(m)
  local st, content, rows = App.state, App.content, {}
  for _, l in ipairs({ { "party", "front", T("farm.joinfight") }, { "reserve", "reserve", T("farm.joinreserve") } }) do
    if #st[l[1]] < Rules.partySize[l[2]] then
      rows[#rows + 1] = {
        label = l[3],
        m = m,
        act = function()
          if St.swap(st, m, nil, l[1], content) then
            self:say(T("farm.comes", m.name))
            self:home()
          else
            self:say(T("notpossible"))
          end
        end,
      }
    end
  end
  rows[#rows + 1] = { title = T("farm.ortrade") }
  for _, o in ipairs(travellers()) do
    rows[#rows + 1] = {
      label = o.name,
      right = T("lv", o.level),
      m = m,
      act = function()
        if St.swap(st, m, o, nil, content) then
          self:say(T("farm.trades", m.name, o.name))
          self:home()
        else
          self:say(T("notpossible"))
        end
      end,
    }
  end
  return T("farm.take", m.name), rows
end

function F:move(m)
  local st, content, rows = App.state, App.content, {}
  for k, f in ipairs(st.farms) do
    if k ~= self.i then
      local room = Farm.room(st, content, k)
      rows[#rows + 1] = {
        label = Farm.name(st, content, k),
        right = T("farm.free", room),
        dim = room < 1,
        m = m,
        lines = Text.farm(f.type, f),
        act = function()
          if Farm.place(st, content, m, k) then
            self:say(T("farm.moved", m.name))
            self:home()
          else
            self:say(T("farm.full"))
          end
        end,
      }
    end
  end
  return T("farm.where"), rows
end

function F:bring()
  local st, content, rows = App.state, App.content, {}
  for _, m in ipairs(travellers()) do
    rows[#rows + 1] = {
      label = m.name,
      right = T("lv", m.level),
      act = function()
        if St.swap(st, m, nil, "farm", content) then
          Farm.place(st, content, m, self.i)
          self:home()
          self:say(T("farm.stays", m.name))
        else
          self:say(#st.party == 1 and T("farm.fighter") or T("notpossible"))
        end
      end,
    }
  end
  local others = {}
  for _, m in ipairs(st.farm) do
    if m.farm ~= self.i then others[#others + 1] = m end
  end
  if #others > 0 then rows[#rows + 1] = { title = T("farm.elsewhere") } end
  for _, m in ipairs(others) do
    rows[#rows + 1] = {
      label = m.name,
      right = m.farm and T("farm.number", m.farm) or m.away and T("farm.team") or T("farm.waiting"),
      act = function()
        if Farm.place(st, content, m, self.i) then
          self:home()
        else
          self:say(T("farm.full"))
        end
      end,
    }
  end
  return T("farm.whocomes"), rows
end

-- The Expedition Team: who is in it, and who could join from this farm
function F:team()
  local st, content, rows = App.state, App.content, {}
  local team = Farm.team(st, content)
  local full = #team >= content.game.farm.expedition.team
  rows[1] = { title = T("farm.team"), right = T("farm.of", #team, content.game.farm.expedition.team) }
  for _, m in ipairs(team) do
    rows[#rows + 1] = {
      label = m.name,
      right = T("lv", m.level),
      m = m,
      lines = { T("farm.callback") },
      act = function()
        self:say(Farm.send(st, content, m, false) and T("farm.isback", m.name) or T("farm.full"))
        self:refresh()
      end,
    }
  end
  rows[#rows + 1] = { title = T("farm.whogoes") }
  for _, m in ipairs(Farm.digimon(st, self.i)) do
    if not m.egg then
      rows[#rows + 1] = {
        label = m.name,
        right = T("lv", m.level),
        m = m,
        dim = full,
        lines = { T("farm.teamtext") },
        act = function()
          if not Farm.send(st, content, m, true) then self:say(T("farm.teamfull")) end
          self:refresh()
        end,
      }
    end
  end
  return T("farm.team"), rows
end

-- Who is to work in the workshop g, with the chance that something comes of it
function F:work(g)
  local st, content, rows = App.state, App.content, {}
  local now = Farm.worker(st, content, g)
  for _, m in ipairs(Farm.digimon(st, self.i)) do
    if not m.egg then
      rows[#rows + 1] = {
        label = m.name,
        right = Farm.chance(st, content, g, m) .. "%",
        m = m,
        lines = { m == now and T("farm.works") or m.job and T("farm.worksat", m.job) or T("farm.worktext") },
        act = function()
          Farm.assign(st, content, g, m)
          self:back()
        end,
      }
    end
  end
  if now then
    rows[#rows + 1] = {
      label = T("farm.nowork"),
      act = function()
        Farm.assign(st, content, g, nil)
        self:back()
      end,
    }
  end
  if #rows == 0 then rows[1] = { label = T("report.growthnone"), dim = true } end
  return T("farm.work"), rows
end

function F:oneGood(g)
  local st, content, rows = App.state, App.content, {}
  if Farm.workshop(st, content, g) then
    local m = Farm.worker(st, content, g)
    rows[1] = {
      label = T("farm.work"),
      right = m and m.name or "-",
      good = g,
      place = g.place,
      lines = { T("farm.worktext") },
      act = function()
        self:open(function() return self:work(g) end)
      end,
    }
  end
  rows[#rows + 1] = {
    label = T("farm.store"),
    good = g,
    place = g.place,
    lines = Text.goods(g.kind, g.level, g.left),
    act = function()
      Farm.take(g)
      self:home()
    end,
  }
  return content.farm.goods[g.kind].name, rows
end

-- What to put up at place k
function F:putUp(k)
  local st, content, rows = App.state, App.content, {}
  local taken, most = Farm.memory(st, content, self.i)
  for _, g in ipairs(Farm.goods(st)) do
    local size = content.farm.goods[g.kind].size
    local big = most and size > most - taken and T("farm.toobig", size, most - taken)
    rows[#rows + 1] = {
      dim = big and true or nil,
      label = content.farm.goods[g.kind].name,
      icon = Icons.good(g.kind, g.level),
      right = size and T("farm.memory", size) or not content.farm.music and T("lv", g.level) or nil,
      lines = big and { big } or Text.goods(g.kind, g.level, g.left),
      place = k,
      try = g,
      act = function()
        if big then return self:say(big) end
        if Farm.put(st, content, g, self.i, k) then
          self:home()
        else
          self:say(T("farm.full"))
        end
      end,
    }
  end
  if #rows == 0 then rows[1] = { label = T("farm.storeempty"), dim = true, place = k, lines = { T("farm.sold") } } end
  return T("farm.what", k), rows
end

function F:create()
  local st, content, rows = App.state, App.content, {}
  for _, c in ipairs(Evolve.convertible(st, content)) do
    local sp = content.species[c.id]
    rows[#rows + 1] = {
      label = sp.name,
      right = c.scan .. "%",
      id = c.id,
      lines = { T("farm.uses") },
      act = function()
        self:open(function()
          return T("farm.createone", sp.name),
            {
              {
                label = T("yes"),
                id = c.id,
                act = function()
                  local m, why = Evolve.convert(st, content, c.id, self.i)
                  self:home()
                  if m then
                    return require("src.scenes.naming").digimon(m, function()
                      self:say(T("farm.born", m.name))
                      self:home()
                    end)
                  end
                  self:say(why == "full" and T("farm.noroomhere") or T("farm.nodata"))
                end,
              },
              { label = T("no"), id = c.id, act = function() self:back() end },
            }
        end)
      end,
    }
  end
  if #rows == 0 then rows[1] = { label = T("farm.nonecomplete"), dim = true, lines = { T("farm.defeat") } } end
  return T("farm.creating"), rows
end

-- Talking ---------------------------------------------------------------------
function F:say(text, name)
  self.dialog = Dialog.say(text, name)
  self.script = nil
end

function F:talk(m)
  local st, content = App.state, App.content
  self.talker, self.spoke = m, false
  local union = content.union and require("src.union").of(content)
  self.script = Quests.talk(st, content, m, {}) or union and union.talk and union.talk(st, content, m)
  if self.script then return self:go() end
  self:chat()
end

-- It has no favour to ask.
function F:chat()
  local st, content, m = App.state, App.content, self.talker
  self.spoke = true
  if content.quests then
    self.script = Quests.chat(st, content, m)
  elseif content.chatText then
    self.script = Chat.talk(
      st,
      content,
      m,
      function(file, id, slots) return content.chatText(file, id, slots, st.name) end
    )
  end
  if self.script then return self:go() end
  local first = Farm.greet(st, content, m)
  self:say(first and T("farm.happy", m.name) or T("farm.nonews", m.name), Typed.mon(content, m))
end

function F:go(answer)
  local q = self.script:resume(answer)
  self.ticks = nil
  self.spoke = self.spoke or q.type == "say" or q.type == "choice"
  if q.type == "say" then
    self.dialog = Dialog.say(q.text, q.name or Typed.mon(App.content, self.talker))
  elseif q.type == "choice" then
    self.dialog = Dialog.choice(q.options, self.dialog)
  elseif q.type == "wait" then
    self.ticks = q.ticks
  elseif q.type ~= "stop" and q.type ~= "idle" then
    return self:go() -- nothing to see here
  else
    local got = self.script.got
    self.script, self.dialog = nil, nil
    if not self.spoke then return self:chat() end
    local what, reward
    if App.content.quests then
      what, reward = Quests.finish(App.state, App.content, self.talker)
    end
    if what == "done" and reward then
      local out = {}
      if reward.points > 0 then out[#out + 1] = T("points", reward.points) end
      if reward.money > 0 then out[#out + 1] = T("bit", reward.money) end
      if reward.item then out[#out + 1] = App.content.itemName(reward.item) end
      self:say(T("farm.got", table.concat(out, ", ")))
    elseif got then
      self:say(T("farm.got", App.content.itemName(got)))
    end
    self:refresh()
  end
end

function F:answer(a)
  if a == nil then return end
  if self.script then
    self:go(a)
  else
    self.dialog = nil
    if self.scene and self.scene:free() then self.scene = nil end
  end
end

-- Input -----------------------------------------------------------------------
-- While somebody trains the words stay until it is over, or as long as the original keeps them.
function F:watches() return self.scene ~= nil and not (self.dialog and self.scene:free()) end

-- Who or what stands at x, y of the view, one of self.spots; for a tool only Digimon count
function F:spotAt(x, y)
  local tool = self:page().tool
  for _, s in ipairs(self.spots or {}) do
    if math.abs(x - s.x) < 20 and y > s.y - 44 and y < s.y + 8 and (s.m or not tool) then return s end
  end
end

-- Chooses the row that belongs to a spot and returns it
function F:choose(s)
  local list = self:page().list
  for k, r in ipairs(s and list.rows or {}) do
    if s.m and r.m == s.m or s.good and r.good == s.good or s.place and r.place == s.place then
      list.sel = k
      return r
    end
  end
end

-- A finger that carries the tool uses it where it lets go
function F:dragged(kind, x, y)
  if not self:page().tool then return false end
  if kind == "end" and not self.dialog and not self.scene and x < self:right() then
    local r = self:choose(self:spotAt(x, y))
    if r then r.act() end
  end
end

function F:pressed(a, isRepeat)
  if self:watches() then return end
  if self.dialog then
    if not isRepeat or self.dialog.options then self:answer(self.dialog:pressed(a)) end
    return
  end
  if self.script then return end
  local list, tool = self:page().list, self:page().tool
  if tool then -- to the one before or the next, as with L and R in the original
    a = (a == "left" or a == "tab_prev") and "up" or (a == "right" or a == "tab_next") and "down" or a
  end
  if a == "up" or a == "down" then
    if tool then tool:let() end
    list:move(a == "up" and -1 or 1)
  elseif isRepeat then
    return
  elseif a == "primary" then
    local r = list:current()
    if r and r.act then
      r.act()
    else
      Sound.answer("no")
    end
  elseif a == "secondary" or a == "menu" then
    self:back()
  elseif #App.state.farms > 1 and #self.stack == 1 then
    self:switch((a == "left" or a == "tab_prev") and -1 or 1)
  end
end

function F:pointer(x, y)
  if self:watches() then return end
  if self.dialog then return self:answer(self.dialog:pointer(x, y)) end
  if self.script then return end
  for _, r in ipairs(self.rects or {}) do
    if Layout.holds(r, x, y) then return r.act() end
  end
  local again = self:page().list:click(x, y)
  if again then return self:pressed("primary") end
  if again == nil and (#self.stack == 1 or self:page().tool) then -- someone on the picture
    local r = self:choose(self:spotAt(x, y))
    if r then return r.act() end
  end
end

function F:update(dt)
  self.t = self.t + dt
  App.state.clock = App.state.time -- the day stands still here, see Field:passed
  self.late = (self.late or 0) + dt * 60
  while self.late >= 1 do
    self.late = self.late - 1
    if self.scene and self.scene:step() then self.scene = nil end
    if App.content.game.farm.tool and self.places then self:walk() end
    if self:page().tool then self:carry(self:page().tool) end
    if self.dialog then self.dialog:tick() end
    if self.ticks then
      self.ticks = self.ticks - 1
      if self.ticks <= 0 then self:go() end
    end
  end
end

-- Who is chosen, or has the tool over it
function F:aimed()
  local tool, row = self:page().tool, self:page().list:current()
  if tool and tool.at and not self.scene and not self.dialog then
    local s = self:spotAt(tool.at[1], tool.at[2])
    return s and s.m
  end
  return row and row.m
end

-- One tick of those who live there: they walk about, but one that is aimed at or trains stands still, so that it is easy
-- to hit (measured in World DS: +0xFC of the figure, 0x020C4790).
function F:walk()
  local aimed = self:aimed()
  for _, s in ipairs(Picture.spots(self.i, self.places)) do
    if s.m and s.at and not s.m.egg then Walk.step(Walk.actor(self.actors, s.m, s.at), s.m == aimed) end
  end
end

-- One tick with a tool in the hand: it aims at whoever stands where mouse or finger carry it, and at the borders the
-- picture moves on
function F:carry(tool)
  tool:glide(Farm.digimon(App.state, self.i))
  if self.scene or self.dialog or not self.seen then return end
  local row, x, y = self:page().list:current(), nil, nil
  for _, s in ipairs(self.spots) do
    if row and s.m and s.m == row.m then
      x, y = s.x, s.y - U.tool.above * self.seen.zoom
    end
  end
  if not tool:move(self:right(), x, y) then return end
  self:choose(self:spotAt(tool.at[1], tool.at[2]))
  local dx, dy = tool:scroll(self:right(), View.h)
  local function go(v, by, view, size) return view >= size and v or Layout.clamp(v + by, view / 2, size - view / 2) end
  if dx ~= 0 or dy ~= 0 then
    self.look = { go(self.look[1], dx, self.seen.w, self.map.w), go(self.look[2], dy, self.seen.h, self.map.h) }
  end
end

-- Drawing ---------------------------------------------------------------------
function F:panelWidth() return math.min(U.panel, math.floor(View.w * 0.46)) end
function F:right() return View.w - self:panelWidth() - 12 end -- where the picture ends

function F:picture()
  local n = Picture.number(self.i)
  if self.shown ~= n then
    self.shown = n
    self.map, self.places = Picture.load(n)
  end
  if self.walkers ~= self.i then -- another farm
    self.walkers, self.actors = self.i, {}
  end
  return self.map, self.places
end

-- Digimon and goods on the island, and the empty places for goods while one chooses; there the chosen one is tried.
-- row: what is chosen in the list, which is what the camera looks at
function F:whatStands(places, row)
  local spots = Picture.spots(self.i, places)
  if #self.stack == 1 or row and row.place then -- the empty places for goods; there the chosen one is tried
    local taken = {}
    for _, s in ipairs(spots) do
      if s.good then taken[s.good.place] = true end
    end
    for k = 1, Farm.places(App.state, App.content, self.i) do
      if not taken[k] then
        local try = row and row.place == k and row.try
        spots[#spots + 1] = {
          at = places.goods[k],
          place = k,
          good = try or nil,
          alpha = 0.65,
          draw = not try and function() end or nil,
        }
      end
    end
  end
  local tool = self:page().tool
  for _, s in ipairs(spots) do
    if self.actors[s.m] then Walk.stand(s, self.actors[s.m]) end
    if row and s.at and (s.m and row.m == s.m or s.good and row.good == s.good or s.place and row.place == s.place) then
      s.lit = true
      if not (tool and tool.at) then self.look = s.at end -- carried by hand it does not pull the picture
    end
  end
  return spots
end

-- At first the camera shows the middle of what is there; later the last one chosen
function F:lookAtAll(map, places)
  local x, y, n = 0, 0, 0
  for _, s in ipairs(Picture.spots(self.i, places)) do
    if s.at then
      x, y, n = x + s.at[1], y + s.at[2], n + 1
    end
  end
  self.look, self.cam = n > 0 and { x / n, y / n } or { map.w / 2, map.h / 2 }, nil
end

-- The upper left corner of what is seen, `wide` x `high` px of the map, of which the header covers the upper `header`:
-- it glides to where one looks, in steps of whole px of the screen, `fine` for one of the map
function F:moveCamera(map, wide, high, header, fine)
  local function axis(p, view, size)
    if view >= size then return (size - view) / 2 end
    return Layout.clamp(p - view / 2, 0, size - view)
  end
  local cx, cy = axis(self.look[1], wide, map.w), axis(self.look[2], high, map.h)
  -- in the middle of what the header leaves
  if map.h < high then cy = math.max(cy - header / 2, map.h - high) end
  if not self.cam then
    self.cam, self.camFor = { cx, cy }, self.i
  end
  self.cam[1], self.cam[2] = self.cam[1] + (cx - self.cam[1]) * 0.12, self.cam[2] + (cy - self.cam[2]) * 0.12
  return math.floor(self.cam[1] * fine) / fine, math.floor(self.cam[2] * fine) / fine
end

-- The island, in the `free` px beside the panel
function F:drawIsland(map, places, free, row)
  local lg, H = love.graphics, View.h
  -- A picture lower than the view gets larger, as long as enough of its width is seen (the camera goes where one
  -- chooses).
  local zoom = View.mapZoom(U.view.w, U.view.h, free, H)
  if zoom * map.h < H then
    local fills = math.ceil(H * View.density() / map.h) / View.density()
    zoom = Layout.clamp(fills, zoom, View.mapZoom(U.view.least, 1, free, H))
  end
  if self.camFor ~= self.i then self:lookAtAll(map, places) end
  local spots = self:whatStands(places, row)
  local cx, cy = self:moveCamera(map, free / zoom, H / zoom, U.header / zoom, zoom * View.density())
  local tool = self:page().tool
  self.seen = { w = free / zoom, h = H / zoom, zoom = zoom }
  lg.push()
  lg.scale(zoom)
  Picture.draw(map, spots, cx, cy, self.t * 60, function(s, x, y)
    self.spots[#self.spots + 1] = { x = x * zoom, y = y * zoom, m = s.m, good = s.good, place = s.place, lit = s.lit }
    local r = s.m and U.ring or U.foot -- goods stand behind their point, which is the front corner of their foot
    local ry = y - r.up
    if s.place then
      local c = U.empty
      lg.setColor(c[1], c[2], c[3], s.lit and 0.45 or 0.3)
      lg.ellipse("fill", x, ry, r.w, r.h)
      lg.setColor(c[1], c[2], c[3], 0.85)
      lg.ellipse("line", x, ry, r.w, r.h)
    end
    if s.lit then
      lg.setColor(1, 0.85, 0.3, 0.6 + 0.3 * math.sin(self.t * 5))
      lg.ellipse("line", x, ry, r.w, r.h)
    end
  end, function(s, x, y)
    if self.scene and s.m == self.scene.m then return self.scene:draw(x, y) end
    if s.m and not tool and self:wants(s.m) then
      lg.setFont(App.fonts.normal)
      lg.setColor(1, 0.85, 0.2)
      lg.printf("!", x - 10, y - U.character - 14, 20, "center")
    end
  end)
  for _, s in ipairs(tool and self.spots or {}) do
    if s.m then tool:bar(s.m, s.x / zoom, s.y / zoom) end
  end
  lg.pop()
  if tool and not self.scene and not self.dialog then tool:draw(zoom) end
  for _, s in ipairs(self.spots) do -- the numbers of the empty places, as in the list
    if s.place and not s.good then
      local font = App.fonts.small
      lg.setFont(font)
      local tx, ty = s.x - font:getWidth(s.place) / 2, Layout.middle(s.y - U.foot.up * zoom - 8, 16, font)
      lg.setColor(0, 0, 0, 0.7)
      lg.print(s.place, tx + 1, ty + 1)
      lg.setColor(1, 1, 1)
      lg.print(s.place, tx, ty)
    end
  end
end

-- The name of the island and its food; arrows to the next one
function F:drawHeader(free)
  local st, content = App.state, App.content
  local food, short = Text.food(st, content)
  local text = T(
    food and "farm.nextday" or "farm.nextonly",
    food or "",
    math.ceil(math.max(0, content.game.farm.day - (st.dayTime or 0)) / 3600)
  )
  -- the arrows stand in the way: below them
  local under = #st.farms > 1 and 16 + App.fonts.small:getWidth(text) > free - 64
  Skin.card("green", 8, 8, free - 12, under and 44 or 38)
  G.text(("%d. %s"):format(self.i, Farm.name(st, content, self.i)), 16, 13, { 1, 0.9, 0.5 }, App.fonts.normal)
  local state, font = Layout.fit(text, free - 28, App.fonts.small, App.fonts.tiny)
  G.text(state, 16, under and 35 or 29, short and { 1, 0.7, 0.6 } or nil, font)
  if #st.farms > 1 then
    for k, by in ipairs({ -1, 1 }) do
      local wide = Input.touchMode and 34 or 24
      local r = {
        free - 4 - (3 - k) * (wide + 4),
        12,
        wide,
        20,
        act = function()
          if #self.stack == 1 then self:switch(by) end
        end,
      }
      self.rects[#self.rects + 1] = r
      Skin.button(k == 1 and "<" or ">", r[1], r[2], r[3], false)
    end
  end
end

-- The list at the right, below it what there is to say about its chosen row
function F:drawPanel(panel, row)
  local lg, W, H = love.graphics, View.w, View.h
  local page, px = self:page(), W - panel - 8
  Skin.card("list", px, 8, panel, H - 16)
  local y = 16
  if page.title then
    G.text(page.title, px + 10, y, nil, App.fonts.normal)
    y = y + 22
  end
  local note = row and (row.lines or row.id)
  local touch = Input.touchMode
  local below = note and 122 or touch and 4 or 24
  if touch then
    y = 48
    Skin.cross()
  end -- the large cross stands beside the title
  local r = { px + panel - 28, 12, 20, 18, act = function() self:back() end }
  local small = not touch and Input.device ~= "pad" -- a cross for the mouse
  if small then self.rects[#self.rects + 1] = r end
  page.list:draw(px + 8, y, panel - ((page.title or touch) and 20 or 44), H - 16 - y - below, not self.dialog)
  if small then
    lg.setColor(Skin.colours.cross)
    lg.rectangle("fill", r[1], r[2], r[3], r[4], 4, 4)
    lg.setFont(App.fonts.normal)
    lg.setColor(1, 1, 1)
    lg.printf("X", r[1], r[2] + 2, r[3], "center")
  end
  if note then
    local ly = H - 16 - below + 8
    local c = Skin.colours.keyLine
    lg.setColor(c[1], c[2], c[3], 0.4)
    lg.line(px + 8, ly - 4, px + panel - 8, ly - 4)
    local lw = panel - 20
    if row.id then
      lw = lw - 70
      G.digimon(App.content, row.id, px + panel - 42, ly + 72, 64)
    end
    Text.lines(row.lines or {}, px + 10, ly, lw)
  end
  if not touch then
    G.text(Skin.keys("primary", "choose", "secondary", "back"), px + 10, H - 26, { 0.7, 0.8, 0.9 }, App.fonts.small)
  end
end

function F:draw()
  local lg, W, H = love.graphics, View.w, View.h
  local panel, free, row = self:panelWidth(), self:right(), self:page().list:current()
  lg.setColor(U.ground)
  lg.rectangle("fill", 0, 0, W, H)
  local map, places = self:picture()
  self.spots, self.rects = {}, {}
  if map and places then self:drawIsland(map, places, free, row) end
  self:drawHeader(free)
  self:drawPanel(panel, row)
  if self.dialog then self.dialog:draw() end
end

return F
