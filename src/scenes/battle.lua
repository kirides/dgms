-- A battle: its course and what the player can choose. What happens in a fight is in src/combat.lua, numbers and
-- formulas in data/rules.lua, how it looks and where a click goes in src/ui/battle/ (the player chooses one in the
-- settings).
local Log = require("src.log")
local T = require("src.lang").text
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local App = require("src.app")
local G = require("src.gfx")
local St = require("src.state")
local Rules = require("data.rules")
local Encounter = require("src.encounter")
local Quests = require("src.quests")
local Combat = require("src.combat")
local OwnMove = require("src.ownmove")
local Ails = require("src.ails")
local Plans = require("src.plans")
local Items = require("src.items")
local Evolve = require("src.evolve")
local Farm = require("src.farm")
local Settings = require("src.settings")
local Mods = require("src.mods")
local Fixes = require("src.fixes")
local List = require("src.ui.list")
local Sound = require("src.sound")
local Cast = require("src.ui.cast")
local ItemText = require("src.ui.itemtext")
local Opening = require("src.ui.battle.opening")
local Relief = require("src.ui.battle.relief")
local Gauge = require("src.ui.battle.gauge")
local View = require("src.core.view")
local Layout = require("data.ui.battle")

local Battle = {}
Battle.__index = Battle
Battle.law = Combat -- the rules, unless the game has its own
local rng = love.math.random
-- phases in which the player chooses
local CHOICE = { command = true, skills = true, bag = true, target = true, move = true, relief = true }

local function pickWeighted(slots)
  local total = 0
  for _, s in ipairs(slots) do
    total = total + s.rate
  end
  local r = rng() * total
  for _, s in ipairs(slots) do
    r = r - s.rate
    if r <= 0 then return s end
  end
  return slots[#slots]
end

local function alive(list)
  local out = {}
  for _, m in ipairs(list) do
    if m.hp > 0 then out[#out + 1] = m end
  end
  return out
end

-- Mods may put others into the list of the enemies; those keep the place and what they carry (add.hook in src/mods.lua)
local function adjust(name, wild, enemies)
  local before = {}
  for i, m in ipairs(enemies) do
    before[i] = m
  end
  Mods.tell(App.content, name, App.state, App.content, wild, enemies, rng)
  for i, m in ipairs(enemies) do
    local old = before[i]
    if m ~= old then
      m.enemy, m.place, m.loot, m.parts = true, old.place, old.loot, old.parts
    end
  end
end

-- The enemies of a battle against `wild`, drawn by chance where it leaves a choice
function Battle.enemies(wild)
  local enemies = {}
  -- A slot from the ROM is a whole formation (members); data without members picks one species per enemy.
  if wild.pick then
    wild = setmetatable({
      slots = {
        Encounter.formation(
          wild,
          App.content.quest and App.content.quest(App.state) or App.content.game.noQuest,
          App.state.flags,
          rng
        ),
      },
    }, { __index = wild })
  end
  local formation = #wild.slots > 0 and pickWeighted(wild.slots) or nil
  local ids = {}
  if formation and formation.members then
    for _, id in ipairs(formation.members) do
      ids[#ids + 1] = id
    end
  else
    for i = 1, rng(Rules.wildPartySize[1], Rules.wildPartySize[2]) do
      ids[i] = #wild.slots > 0 and pickWeighted(wild.slots).species or 0
    end
  end
  local large = {} -- species with the HP -> its other parts by place, fighters of their own (src/combat.lua)
  for i, id in ipairs(ids) do
    local place, main =
      formation and formation.places and formation.places[i] or St.centred(i, #ids), App.content.species[id].partOf
    if main then
      large[main] = large[main] or {}
      large[main][place] = St.newWild(App.content, id, Rules.wildLevels, rng)
    else
      local m = St.newWild(App.content, id, Rules.wildLevels, rng)
      m.enemy, m.place, m.loot = true, place, formation and formation.loot and formation.loot[i]
      enemies[#enemies + 1] = m
    end
  end
  for _, m in ipairs(enemies) do
    m.parts = large[m.id]
  end
  adjust("drawn", wild, enemies)
  return enemies
end

-- Both sides stand in five places, left to right. The party is arranged in the menu (St.arrange).
-- wild: one encounter group, { slots = { { rate, members } } }. fixed = true: a battle of the story, no running.
-- locked: commands it refuses (opcode 0x158 in src/rom/dwscript.lua), { move = true, ... }
-- mayRun: one can run from this battle of the story; done gets true as its second value then
-- noMelody: the enemies leave no melodies (src/sxcombat.lua)
-- noItems, noReserve (those who wait earn nothing), noReward: rules of the arena, see opcode 0xE6 in
-- src/rom/mapscript.lua. done: called with true (won) or false when it is over; then losing does not send the player
-- back.
-- tune, background: what plays and the number of the picture behind, unless `wild` names others
-- wild.drawn: the enemies, when they are known already. wild.first: "team" or "enemies" when all of one side act before
-- the other, because that was taken by surprise
function Battle.new(wild, done, tune, background)
  local self = setmetatable({
    tune = wild.music or tune,
    background = wild.background or background,
    fixed = wild.fixed,
    done = done,
    rules = wild,
  }, Battle)
  self.enemies = wild.drawn or Battle.enemies(wild)
  adjust("enemies", wild, self.enemies)
  local ids = {}
  for i, m in ipairs(self.enemies) do
    ids[i] = m.id
  end
  Log.info("battle", "%s%s", table.concat(ids, ","), wild.fixed and ", story" or "")
  for _, m in ipairs(self.enemies) do
    m.boss = wild.fixed and #self.enemies == 1 -- alone in a battle of the story, see src/ui/battle/modern.lua
    Quests.meet(App.state, App.content, m.id)
    Quests.tally(App.state, App.content, "seen", m.id)
    for place, part in pairs(m.parts or {}) do
      part.main, part.enemy, part.place = m, true, place
    end
  end
  if App.content.game.law then self.law = require(App.content.game.law) end
  self.law.prepare(App.content, self.enemies, App.state, self.rules)
  self.party = App.state.party
  St.arrange(self.party)
  self.units = {}
  for _, m in ipairs(self.party) do
    self.units[#self.units + 1] = m
  end
  self.rear = self.law.rear and not self.rules.noReserve and App.state.reserve or nil
  for i, m in ipairs(self.rear or {}) do
    self.units[#self.units + 1] = m
    m.rear, m.place = true, St.centred(i, #self.rear)
  end
  for _, m in ipairs(self.enemies) do
    self.units[#self.units + 1] = m
    for place = 1, 5 do
      self.units[#self.units + 1] = m.parts and m.parts[place]
    end
  end
  self.units.reserve = not self.rear and not self.rules.noReserve and App.state.reserve or nil -- see src/combat.lua
  self.law.begin(App.content, self.units)
  if wild.first then self.law.surprise(self.units, wild.first == "enemies") end
  for _, m in ipairs(self.units) do
    m.sp = m.sp or m.stats.sp
  end
  self.phase = "intro"
  local scan = App.content.battleParts and App.content.game.classic and App.content.game.classic.scan
  local page = scan and scan.page -- the game has a page for all of them
  self.opening = (page and require("src.ui.battle.scanpage") or Opening).new(
    self.enemies,
    function(m) return self:scan(m) end,
    self:look().screens and self:look().screens() == 2,
    wild.fixed,
    page or self:look().landings and self:look().landings()
  )
  self.t, self.fx = 0, {}
  self.choice = nil
  self.did = {} -- [one of the team] = its last command
  Gauge.clear()
  return self
end

-- Scan data of enemy m. The original adds it when the number stands, not after the victory, so running away keeps it;
-- battles of the story and of the arena give none (0x0224D1EC and 0x02243828, seen in melonDS).
function Battle:scan(m)
  local state, content, more = App.state, App.content, 0
  if self.fixed or self.rules.noReward or content.species[m.id].boss and not content.species[m.id].of then
    return nil
  end
  local id = content.species[m.id].of or m.id -- an enemy with a record of its own is still one of its kind
  for _, l in ipairs({ self.party, state.reserve or {} }) do
    for _, p in ipairs(l) do
      local n = p.gear and p.gear.scan or 0
      if self.law.reward then
        more = more + (p.hp > 0 and n or 0)
      else
        more = math.max(more, n)
      end
    end
  end
  local gain = Evolve.scanGain(state, content, id, more)
  if gain == 0 then return nil end
  return Evolve.addScan(state, content, id, gain)
end

-- The tune of the battle; it begins behind the white, as in the original. The field plays its own again when it is
-- back.
function Battle:enter() Input.padVisible = false end
function Battle:music()
  local old = self.opening and self.opening:hush()
  if old then return Sound.fade(old) end
  self.plays = true
  if self.tune then
    Sound.music(self.tune)
  else
    Sound.scene("battle")
  end
end

-- What wild ones do when none of their skills will do: the first that costs nothing, or the rules' stand-in.
local function basicSkill(m)
  for _, s in ipairs(m.skills or {}) do
    if s.sp == 0 and s.kind == 0 then return s end
  end
  Rules.basicSkill.name = T("battle.attack")
  return Rules.basicSkill
end

-- How it is shown; the original screens need their parts from the ROM.
function Battle:look()
  if Settings.battle ~= "modern" and App.content.battleParts then return require("src.ui.battle.classic") end
  return require("src.ui.battle.modern")
end

-- What a figure does now { name, ticks since it began }, see G.pose
function Battle:pose(m)
  for _, f in ipairs(self.fx) do
    if f.hit and Combat.body(f.who) == m and f.t < 0.65 then return { "hurt", f.t * 60 } end
  end
  if self.strike and self.strike.who == m then return { self.strike.pose, self.strike.t * 60 } end
  return { "stand", self.t * 60 + 3 * (m.place or 0) }
end

-- Its figure attacks. A resource pack can have an animation for the move it is known for, which may take longer.
function Battle:strikes(a, skill)
  local who = Combat.body(a)
  local own = OwnMove.is(App.content, who.id, skill)
  local sp = own and App.content.sprite and App.content.sprite(who.id)
  local row = sp and sp.poses and sp.poses.special
  self.lunge = { who = who, t = 0 }
  self.strike =
    { who = who, t = 0, pose = row and "special" or "attack", life = row and math.max(1, row.ticks / 60) or 1 }
end

-- 3D models of resource packs are drawn before the picture is begun, see Scenes.prepare
function Battle:prepare()
  if Settings.models == "off" or Settings.models == "sprites" or not App.content.sprite then return end
  local party = Settings.battle ~= "classic" and self.party or {} -- the classic look shows only the enemies
  for _, list in ipairs({ self.enemies or {}, party }) do
    for _, m in ipairs(list) do
      local sp = App.content.sprite(m.id)
      if sp and sp.model and sp.model.wanted then
        local pose = self:pose(m)
        pose[3] = list == self.party or nil -- the team is seen from behind
        G.pose(App.content, m.id, pose)
      end
    end
  end
end

-- How long ago m was hit, while that is still shown
function Battle:struck(m)
  for _, f in ipairs(self.fx) do
    if f.hit and Combat.body(f.who) == m then return f.t end
  end
end

-- A message, and what the classic look shows of it: there the original writes only the name of what an enemy uses.
function Battle:say(message, short)
  self.message, self.short = message, { of = message, text = short }
end

function Battle:view()
  if self.opening and self.opening:onMap() then return nil end
  local v = self:look().view
  if v then return v(self) end
end

-- The scene this one lies on: the place where one walked
local function below(self)
  for i, s in ipairs(Scenes.stack) do
    if s == self then return Scenes.stack[i - 1] end
  end
end

function Battle:draw()
  local o = self.opening
  local place = o and o:onMap() and below(self)
  if place then
    place:draw()
  else
    self:look().draw(self)
  end
  if o then
    o:flash()
  else
    self:drawThumb()
  end
end

-- For a finger: one button A in one place for command, skill and target, so that A, A, A attacks. The look may say
-- where (thumb), and have a cross of directions and a button B as well (pads).
function Battle:drawThumb()
  if Input.device ~= "touch" then return end
  local at = Layout.thumb
  local x, y, r, shown, size = View.w - at.right, View.h - at.bottom, at.r, true, nil
  if self:look().thumb then
    x, y, r, shown, size = self:look().thumb(self)
  end
  Input.spot = { x = x, y = y, r = r, action = "primary" }
  if shown and CHOICE[self.phase] then
    Input.drawButton({ x = x, y = y, r = size or at.shown, label = "A", tint = { 0.45, 1, 0.6 }, action = "primary" })
  end
  Input.spots = {}
  self:drawFast()
  local cross, back = nil, nil
  if CHOICE[self.phase] and self:look().pads then
    cross, back = self:look().pads(self)
  end
  if not cross then return end
  table.insert(Input.spots, { x = cross.x, y = cross.y, r = cross.r, cross = true })
  Input.drawCross({ x = cross.x, y = cross.y, r = cross.shown })
  if self.phase == "command" then return end -- nothing to go back to
  table.insert(Input.spots, { x = back.x, y = back.y, r = back.r, action = "secondary" })
  Input.drawButton({
    x = back.x,
    y = back.y,
    r = back.shown,
    label = "B",
    tint = { 1, 0.62, 0.5 },
    action = "secondary",
  })
end

-- Does fast forward have a button or a sign on the screen? All the time while they fight, also while nothing is chosen
function Battle:hasFast() return not self.opening and self.phase ~= "results" end

-- The left edge of the sign at the top, w wide; nil: in the middle
function Battle:fastSign(w)
  if self:hasFast() then return self:look().fastSign(w) end
end

-- The button ">>" for a finger, beside A
function Battle:drawFast()
  if not self:hasFast() then return end
  local at = self:look().fast and self:look().fast() or Layout.fast
  local x, y = View.w - at.x, View.h - at.y
  table.insert(Input.spots, { x = x, y = y, r = at.r, action = "fast" })
  Input.drawButton({ x = x, y = y, r = at.shown, label = ">>", tint = { 1, 0.85, 0.4 }, action = "fast" })
end

-- A finger that moves goes through the skills and the bag, never through the commands.
local down = 0
function Battle:dragged(kind, _, _, dy)
  if self.phase ~= "skills" and self.phase ~= "bag" then return end
  down = kind == "move" and down + dy or 0
  while math.abs(down) >= 24 do
    Input.emit(down < 0 and "down" or "up", true)
    down = down + (down < 0 and 24 or -24)
  end
end

function Battle:pointer(x, y)
  if self.opening then
    self.opening:skip()
  else
    self:look().pointer(self, x, y)
  end
end

-- All of the team who fight. self.rear: in Super Xros Wars those of the reserve stand behind the others and act as well
function Battle:team()
  if not self.rear then return self.party end
  local out = {}
  for _, l in ipairs({ self.party, self.rear }) do
    for _, m in ipairs(l) do
      out[#out + 1] = m
    end
  end
  return out
end

-- What "Skill" shows. As in the originals there is no other way to attack: without MP a Digimon can only move, use
-- things or try to flee.
-- The row of the team where m stands, or an empty place beside it
function Battle:row(m)
  m = m and m.over or m
  return m and m.rear and self.rear or self.party
end

function Battle:skillList()
  if self.law.skills and not App.content.demo then
    if self.offered ~= self.actor then
      self.offers, self.offered = self.law.skills(App.content, self.actor, self:team()), self.actor
    end
    return self.offers
  end
  local list = self.actor.skills
  return App.content.demo and #list == 0 and { basicSkill(self.actor) } or list
end

function Battle:turnOrder(n, once) return self.law.preview(self.units, n, once) end

local CANNOT = {
  asleep = "battle.asleep",
  confused = "battle.confused",
  paralysed = "battle.paralysed",
  disobeys = "battle.disobeys",
  stunned = "battle.stunned",
}

function Battle:advance()
  -- lost only once those who wait are down as well, which is looked at first (World DS 0x022335A4)
  local stands = #alive(self.party) > 0
  if not stands and #self:waiting() == 0 then return self:lose() end
  if #alive(self.enemies) == 0 and (stands or not App.content.game.reliefFirst) then return self:win() end
  if self.thrown then return self:comeIn() end
  if not stands then return self:callRelief() end
  local a = self.law.next(self.units, rng)
  self.offered = nil
  self.acting, self.actor = a, Combat.body(a) -- which part of a large boss acts, and the one that is shown for it
  if self:look().turn then self:look().turn(self) end
  local goesOn = a.again -- Lost Evolution: another thing in the same turn
  local why = self.law.beginTurn(a, rng, not a.enemy and Evolve.tooStrong(App.state, App.content, a))
  self.law.guards(self.units)
  local ail = not a.main and not goesOn and a.ails and Ails.begin(a, rng)
  if ail and not why or Combat.body(a).hp <= 0 then return self:kept(a, ail) end
  if why then
    Plans.stop(a)
    self.last = nil
    if why == "confused" and self.law.confused then -- it does something all the same
      local own, foes = self.party, self.enemies
      if a.enemy then
        own, foes = foes, own
      end
      local skill, target = self.law.confused(a, own, foes, rng)
      if target then return self:use(a, skill, target) end
    end
    self.message = T(CANNOT[why], a.name)
    self.last = { words = self.message }
    return self:wait(0.7)
  end
  if a.enemy or a.plan then
    self.phase, self.actT = "enemy", 0
  else
    self.phase, self.choice = "command", self.did[a] and self:look().rests or nil
    self.message = T("battle.what", a.name)
  end
end

-- Something that a mod brought takes the turn (src/ails.lua)
function Battle:kept(a, one)
  Plans.stop(a)
  self:fallen()
  local words = one and (one.def.says or T("battle.kept", "{1}", one.def.name)) or "{1} ..."
  self:say((words:gsub("{1}", function() return a.name end)))
  self.last = { words = self.message }
  self:wait(0.7)
end

-- The next turn of a skill that takes several
function Battle:goOn(a)
  local plan = a.plan
  local what, skill = Plans.step(a)
  if what == "strike" then
    local target = plan.target
    local side = (a.enemy or false) == (skill.own or false) and self.enemies or self.party
    local gone = not target or target.hp and Combat.body(target).hp <= 0
    if not gone and not target.hp then gone = Combat.reach(side, skill, target)[1] == target end
    if gone and not Combat.effect(skill, 0x12) then
      target, plan.picked = alive(side)[1], nil
    end
    if not target then return self:wait(0.3) end
    plan.target = target
    return self:use(a, skill, target, plan.picked)
  end
  if what == "charge" and not plan.paid then
    if a.sp and a.sp >= 0 then a.sp = math.max(0, a.sp - self.law.cost(a, skill)) end
    plan.paid = true
  end
  self:say(what == "charge" and T("battle.charges", a.name, skill.name) or T("battle.rests", a.name), "")
  self.last = { words = self.message }
  self:wait(0.9)
end

function Battle:usable(s)
  local m = self.actor
  if s.recipe and not self:together(s) then return false end
  return m.sp < 0 or m.sp >= self.law.cost(m, s)
end

-- Those who take part in a DigiXros, nil while not all of them can
function Battle:together(s)
  local all, ready = self.law.partners(self.actor, s, self:team())
  return ready and all or nil
end

local STATUS = {
  [Combat.POISON] = "poison",
  [Combat.CONFUSION] = "confusion",
  [Combat.PARALYSIS] = "paralysis",
  [Combat.SLEEP] = "sleep",
}
local MOD = {
  atk = "stat.atk",
  def = "stat.def",
  spirit = "stat.spirit",
  spd = "stat.spd",
  resist = "battle.resist",
  counter = "battle.counter",
}

-- One floating text per result; the hits on one Digimon are added up.
function Battle:show(results)
  local sums, down, crit, word = {}, nil, false, nil
  local first, healed = #self.fx + 1, {}
  for _, r in ipairs(results) do
    if r.heal then healed[r.who] = true end
  end
  local function add(m, f)
    f.who, f.t = m, 0
    self.fx[#self.fx + 1] = f
    return f
  end
  for _, r in ipairs(results) do
    local m, f = r.who, sums[r.who]
    if r.damage then
      if not f then
        f = add(m, { n = 0, hit = true })
        sums[m] = f
      end
      f.n, f.crit, f.mark = f.n + r.damage, f.crit or r.crit, f.mark or r.mark
      f.text, crit = tostring(f.n), crit or r.crit
    elseif r.heal then
      add(m, { text = "+" .. r.heal, heal = true })
    elseif r.exp then
      add(m, { text = T("battle.exp", r.exp), heal = true })
    elseif r.sp then
      add(m, { text = T("battle.mp", r.sp), heal = true })
    elseif r.ail then
      add(m, { text = r.ail.name, heal = r.ail.kind == "buff" })
      word = r.ail.kind == "buff" and "up" or "status"
    elseif r.status and r.status ~= "ko" then
      add(m, { text = T(Rules.statusNames[r.status]), t = 0, kind = STATUS[r.status] })
      word = "status"
    elseif r.mod then
      add(m, { text = T(r.up and "battle.up" or "battle.down", T(MOD[r.mod])), heal = r.up, kind = r.mod, up = r.up })
      word = r.up and "up" or "down"
    elseif r.revived and healed[m] then -- the number says it
    elseif r.cured or r.revived then
      add(m, { text = r.revived and T("battle.revived") or T("battle.cured"), heal = true })
    elseif r.miss and not f then
      add(m, { text = T("battle.miss") })
      word = word or "miss"
    end
    if r.down then down = m end
    if r.damage and m.enemy then Quests.struck(App.state, r.damage) end
  end
  self:fallen()
  -- a look with `turns` shows one thing after the other over somebody: { until a number of damage is gone, a number, a
  -- word } in seconds
  local turns, taken = self:look().turns, {}
  self.late = 0
  if turns then
    for _, f in pairs(sums) do
      taken[f.who] = turns[1]
    end
    for i = first, #self.fx do
      local f = self.fx[i]
      if not f.hit then
        f.t = -(taken[f.who] or 0)
        self.late = math.max(self.late, -f.t)
        taken[f.who] = (taken[f.who] or 0) + (f.text:match("^%+?%d+$") and turns[2] or turns[3])
      end
    end
  end
  word = down and "falls" or crit and "critical" or word
  if word then Sound.word(word) end
  return down, crit
end

-- Shows the skill first, then what it does. picked: a target for each hit, else all go to `target`
function Battle:use(a, skill, target, picked)
  if skill.rounds then
    Plans.begin(a, skill, target, picked)
    return self:goOn(a)
  end
  -- see Combat.again
  self.last = { who = a, skill = skill, target = target, place = target and target.place, picked = picked }
  local aimed = picked and picked[#picked] or target
  if not a.enemy and aimed and aimed.enemy then self.focus = aimed.over or aimed end
  local onParty = (a.enemy or false) ~= (skill.own or false)
  if self.law.hits(skill) > 1 then return self:volley(a, skill, target, picked, onParty) end
  a.together = skill.recipe and not a.enemy and self:together(skill) or nil
  local reach = Combat.reach(onParty and self:row(target) or self.enemies, skill, target)
  self:casts(a, skill, reach, target, function() self:hit(a, skill, target) end)
end

-- The pictures of a skill over those it reaches, then `done`. silent: its name was shown already
function Battle:casts(a, skill, reach, target, done, silent)
  self.cast = Cast.new(skill, (a.enemy or false) ~= (skill.own or false))
  if not self.cast then return done() end
  self.castOn = #reach > 0 and Combat.whole(reach) or { target }
  -- one place of a large boss is hit: the picture plays there, not in the middle of the whole
  self.castPlace = reach.one and reach[1] and (reach[1].main or next(reach[1].parts or {})) and reach[1] or nil
  self.castDone = done
  self:strikes(a, skill)
  self.phase = "cast"
  local classic = App.content.game.classic
  local named = a.enemy or classic and classic.ownNames -- Lost Evolution names the skills of the team as well
  self:say(a.name .. ": " .. skill.name, named and not silent and skill.name or "")
end

local function put(states)
  for _, s in ipairs(states) do
    s.who.hp, s.who.sp, s.who.status = s.hp, s.sp, s.status
  end
end

-- All that at least one of the hits reached
local function reached(hits)
  local on, seen = {}, {}
  for _, s in ipairs(hits) do
    for _, m in ipairs(s.on) do
      if not seen[m] then
        on[#on + 1], seen[m] = m, true
      end
    end
  end
  return on
end

-- An attack with several hits: each has its own pictures and numbers, one after the other (seen in World DS and Dawn).
-- All of it is settled at the beginning, as in the original; until their hit is shown everybody stays as before.
function Battle:volley(a, skill, target, picked, onParty)
  local side = onParty and self.party or self.enemies
  local reach, first, last = Combat.reach(side, skill, target), {}, {}
  if picked then
    reach.picks = {}
    for n = 1, self.law.hits(skill) do
      reach.picks[n] = Combat.reach(side, skill, picked[n] or picked[#picked])
    end
  end
  local function note(states)
    for _, l in ipairs({ self.party, self.enemies }) do
      for _, m in ipairs(l) do
        states[#states + 1] = { who = m, hp = m.hp, sp = m.sp, status = m.status }
      end
    end
  end
  note(first)
  for _, s in ipairs(first) do -- it is paid at once
    if s.who == a and a.sp and a.sp >= 0 then s.sp = math.max(0, a.sp - self.law.cost(a, skill)) end
  end
  local results = self.law.use(a, skill, reach, rng, side, Fixes.fight(App.content.game), { self.party, self.enemies })
  note(last)
  put(first)
  local function show(n)
    local strike = results.strikes[n]
    local shown, final = {}, n >= #results.strikes
    for i = strike and strike.from or 1, strike and strike.to or 0 do
      shown[#shown + 1] = results[i]
    end
    put(final and last or strike.after)
    if final then
      local before = #results
      self:lands(a, skill, reached(results.strikes), results)
      for i = before + 1, #results do
        shown[#shown + 1] = results[i]
      end
    end
    self:shows(a, skill, shown, not final and function() self:volleyOn(a, skill, target, results, n + 1, show) end)
  end
  self:volleyOn(a, skill, target, results, 1, show)
end

function Battle:volleyOn(a, skill, target, results, n, show)
  local strike = results.strikes[n]
  if not strike then return show(n) end -- nobody was left
  self:casts(a, skill, strike.on, target, function() show(n) end, n > 1)
end

-- What mods add once a skill has done its work
function Battle:lands(a, skill, reach, results)
  if App.content.statuses then
    for _, m in ipairs(Combat.effect(skill, 0x14) and reach or {}) do
      if Ails.cure(m) then results[#results + 1] = { who = Combat.body(m), cured = true } end
    end
    Ails.land(App.content, a, skill, reach, results, rng, skill.kind == 0)
  end
  Mods.tell(App.content, "used", App.state, App.content, a, skill, results)
end

function Battle:hit(a, skill, target)
  local side = ((a.enemy or false) == (skill.own or false)) and self.enemies or self:row(target)
  local fixes = Fixes.fight(App.content.game)
  side.reserve = self.law.throws and #self:waiting() > 0 or nil
  side.behind = self.rear and side == self.party and #self:waiting() > 0 or nil
  local reach = Combat.reach(side, skill, target)
  local results = self.law.use(a, skill, reach, rng, side, fixes, { self.party, self.enemies })
  self:lands(a, skill, reach, results)
  side.reserve, side.behind, a.together = nil, nil, nil
  for _, r in ipairs(results) do
    if r.thrown then self.thrown = r.who end
  end
  self:shows(a, skill, results)
end

-- The numbers of a skill, then the end of the turn, or `on` when another hit follows
function Battle:shows(a, skill, results, on)
  local down, crit = self:show(results)
  if not self.cast then self:strikes(a, skill) end
  self.cast = nil
  self:say(a.name .. ": " .. skill.name .. (crit and " (critical!)" or ""), "")
  if down then self:say(T(down.enemy and "battle.defeated" or "battle.knocked", down.name), "") end
  local s = self.strike
  local rest = s and s.pose == "special" and s.life - s.t or 0 -- it is seen to its end
  local pause = math.max((self:look().pause or 0.75) + self.late, rest)
  if not on then return self:wait(pause) end
  self.phase, self.waitT, self.follows = "wait", pause, on
end

function Battle:enemyTurn(a)
  if a.plan then return self:goOn(a) end
  local game = App.content.game
  if self.law.change(a, game.changes, self, rng) then -- a large boss: the words, then it lights up (0x0223D804)
    self.message, self.changing = T("battle.change"), { who = Combat.body(a), t = -1.25 }
    return self:wait(1.75)
  end
  if self.law.fleesNow and self.law.fleesNow(a, rng) then
    a.hp, a.fled = 0, true
    self.message = T("battle.fled", a.name)
    return self:wait(1)
  end
  local skill, target = self.law.choose(a, self.enemies, self.party, basicSkill(a), rng, Fixes.on(game, "heal"))
  if skill then return self:use(a, skill, target) end
  return self:repeated(a)
end

-- The one whose turn it is did not choose anything: what was done last happens once more, whatever it was (seen in
-- melonDS, World DS): a skill, an item, of which another one is used up, the words of a lost turn, and a flight that
-- failed, which may succeed now. *Ours:* after an item the original stands still for ever.
function Battle:repeated(a)
  local last = self.last or {}
  if last.item and (App.state.items[last.item.id] or 0) > 0 then
    self.item = last.item
    if self:useItem(last.target, last.who) then return end
  elseif last.fled then
    return self:flee(last.who)
  end
  local who, skill, target, picked = self.law.again(last, self.units)
  if who then return self:use(who, skill, target, picked) end
  self.message = last.words or a.name .. " ..."
  self:wait(0.7)
end

-- How white a boss is that is changing, 0 to 1
function Battle:whiteOf(m)
  local c = self.changing
  return c and c.who == m and c.t >= 0 and math.max(0, 1 - c.t / 0.5) or 0
end

-- The status of m and what mods have put on it, in words; nil when it has nothing
function Battle:condition(m)
  local name = m.status and Rules.statusNames[m.status.id]
  if not m.ails then return name and T(name) end
  local all = Ails.names(m)
  if name then table.insert(all, 1, T(name)) end
  return table.concat(all, " ")
end

-- For a finger, which only presses A: the enemy that was the last target, or the next one if it is down. targets, at:
-- see Combat.places
function Battle:again(targets, at, skill)
  local m = self.focus
  if Input.device ~= "touch" or not m or skill.own then return at end
  if Combat.body(m).hp <= 0 then
    local after, first
    for _, e in ipairs(Combat.aims(self.enemies)) do
      first = first or e
      if e.place > m.place then after = after or e end
    end
    m = after or first
    if not m then return at end
  end
  -- it is hit already, together with the most others
  if targets[at] and Combat.covers(skill, targets[at])[m.place] then return at end
  return Combat.aimOn(targets, skill, m) or at
end

-- The skill the cursor begins on: the first. For a finger the first that can be used now, so that A does not get stuck.
function Battle:firstSkill()
  if Input.device ~= "touch" then return 1 end
  for i, s in ipairs(self:skillList()) do
    if self:usable(s) and not (Combat.effect(s, 0x12) and #alive(self.party) == #self.party) then return i end
  end
  return 1
end

function Battle:aim(skill)
  self.skill, self.item, self.chosen = skill, nil, {}
  local at
  self.targets, at = Combat.places(alive(skill.own and self.party or self.enemies), skill)
  if skill.itself then
    self.targets, at = { self.actor }, 1
  elseif skill.own and self.rear then
    self:behind(alive(self.rear), skill)
  end
  if Combat.effect(skill, 0x12) then
    self.targets = {}
    for _, m in ipairs(self:team()) do
      if m.hp <= 0 then self.targets[#self.targets + 1] = m end
    end
    if #self.targets == 0 then
      self.message = T("battle.nobody")
      return
    end
    at = 1
  end
  if #self.targets == 0 then
    self.message = T("battle.useless")
    return
  end
  self.phase, self.cursor, self.message = "target", self:again(self.targets, at, skill), skill.name
  self:asks()
end

-- Where what helps the own side can be aimed at among those behind as well
function Battle:behind(list, what, down)
  if #list == 0 then return end
  for _, t in ipairs((Combat.places(list, what, down))) do
    self.targets[#self.targets + 1] = t
  end
end

-- How many targets the player still chooses: one for each hit (World DS 0x0223B64C, Dawn 0x02241C44), but no more than
-- the originals have room for. 0: only one in all
local MOST_PICKS = 5
function Battle:left()
  if self.phase ~= "target" or self.item or self.protecting or not self.skill then return 0 end
  local hits = math.min(MOST_PICKS, self.law.hits(self.skill))
  return hits > 1 and hits - #self.chosen or 0
end

function Battle:asks()
  local n = self:left()
  if n > 0 then self.message = n == 1 and T("battle.selectlast") or T("battle.select", n) end
end

-- One target of several is chosen. The next choice begins at the same place.
function Battle:pick()
  self.chosen[#self.chosen + 1] = self.targets[self.cursor]
  self:asks()
end

-- "Change" (Lost Evolution): one from the reserve takes the place of anybody in front, fallen or not, as often as one
-- likes; all of it together is one turn, and who comes in acts from the next round on (seen in melonDS). A fallen one may
-- come in, too, but somebody in front has to stand before one can go back (0x0224BD54). The command needs somebody in
-- the reserve who stands (0x02250A04).
function Battle:waiting()
  local out = {}
  for _, m in ipairs(self.rules.noReserve and {} or alive(App.state.reserve or {})) do
    if not m.egg then out[#out + 1] = m end
  end
  return out
end

-- The same page serves for more; self.relieves says what for:
--   nil       the command above
--   "swap"    World DS, Dawn and Dusk (game.swapOnMove): a button on the page for moving. One in front, fallen or not,
--             trades places with one that waits and stands; that takes the turn, but not what follows an action, so
--             poison waits. Who comes in keeps its own clock (World DS 0x0223B64C, Dawn 0x02241C44; seen in DeSmuME).
--   "called"  all in front are down and somebody who waits still stands: as many changes as one likes, and one has to
--             stand in front before the battle goes on; that costs no turn (World DS 0x02231BC4 and 0x02233530, seen
--             there and in Dawn; Lost Evolution 0x022502B4).
function Battle:canSwap()
  return App.content.game.swapOnMove and not self.rules.noReserve and #(App.state.reserve or {}) > 0
end

-- May m come in now? Where somebody has to take over, World DS and Lost Evolution let fallen ones come as well.
function Battle:mayCome(m)
  local stands = self.relieves == "swap" or self.relieves and App.content.game.reliefStands
  return not m.egg and (not stands or m.hp > 0)
end

function Battle:callRelief()
  if not self.called then
    self.called = true
    self:say(T("battle.callrelief"))
    self.phase, self.waitT = "wait", 2 -- 120 frames
    return
  end
  self.called = nil
  self:openReserve("called")
end

-- The turn, or what came between two turns, is over, without what follows an action
function Battle:goesOn()
  self.relief, self.relieves, self.sure, self.swapped = nil, nil, nil, nil
  self:say(self.traded, "")
  self.traded = nil
  self.phase, self.waitT = "wait", self:look().pause or 0.5
end

function Battle:swapIn(old, m)
  St.swap(App.state, old, m)
  Gauge.forget(old)
  m.sp = m.sp or m.stats.sp
  self.law.replace(App.content, self.units, old, m)
  St.arrange(self.party)
  self.last = nil
  return T("battle.changed", old.name, m.name)
end

-- Somebody was thrown out of the fight: anybody of the reserve comes for it, fallen ones as well, without a choice
-- (0x0225E4A8).
function Battle:comeIn()
  local old, list = self.thrown, {}
  for _, m in ipairs(self.rules.noReserve and {} or App.state.reserve or {}) do
    if not m.egg then list[#list + 1] = m end
  end
  self.thrown = nil
  if #list > 0 then self.message = self:swapIn(old, list[rng(#list)]) end
  self.phase, self.waitT = "wait", self:look().pause or 0.75
end

-- The page for it. what: see Battle:canSwap
function Battle:openReserve(what)
  self.relieves = what
  local at = self.actor and self.actor.place -- none when they were down from the start
  if not at or self.actor.enemy or App.content.game.reliefFrom == "first" then at = self.party[1].place end
  local first = App.content.game.swapOnMove and function(m) return self:mayCome(m) end or nil
  self.relief = Relief.new(self.party, App.state.reserve, at, first)
  self.phase, self.swapped, self.message, self.sure = "relief", nil, nil, nil
  if self:look().called and what == "called" then self:look().called(self) end
end

-- Which buttons that page has now: to go back, to end it
function Battle:reliefButtons()
  if self.sure then return false, false end
  if self.relieves ~= "called" or not App.content.game.swapOnMove or self.relief.picked then return true, false end
  return false, #alive(self.party) > 0
end

-- Somebody or a place there was touched
function Battle:reliefAt(row, i)
  local r = self.relief
  if self.sure or not r:who(row, i) then return end
  if r.picked and row == r.picked.row then r:back() end -- another one of the same row
  if r.may and row == 2 and not (r.picked and r.may(r:who(row, i))) then return end
  r.row, r.col = row, i
  self:pressed("primary")
end

-- A change by the player: the turn stays with who comes in for the one that acts.
function Battle:takeOver(old, m)
  self.traded = self:swapIn(old, m)
  if old == self.actor then
    self.actor, self.acting = m, m
  end
end

-- The two cards trade places, `act` follows
function Battle:trade(old, m, act)
  local waits, to = 0, old.place
  for i, w in ipairs(App.state.reserve) do
    if w == m then waits = i + Relief.FIRST[2] - 1 end
  end
  self:flies(
    { { m = old, from = { 1, to }, to = { 2, waits } }, { m = m, from = { 2, waits }, to = { 1, to } } },
    function()
      self:takeOver(old, m)
      act()
    end
  )
end

-- World DS, Dawn and Dusk ask once more, "Cancel" is chosen at first. self.sure = { yes = is the other one chosen,
-- undo = { who came in, who left } }
function Battle:onSure(a)
  local s = self.sure
  if a == "left" or a == "right" then
    s.yes = a == "left"
  elseif a == "primary" and s.yes then
    self:goesOn()
  elseif a == "primary" or a == "secondary" then
    self.sure = nil
    if s.undo then self:trade(s.undo[1], s.undo[2], function() self:leaveRelief() end) end
  end
end

function Battle:onRelief(a)
  local r = self.relief
  self.message = nil -- that nobody stands
  if self.sure then return self:onSure(a) end
  local swap, called = self.relieves == "swap", self.relieves == "called" and App.content.game.swapOnMove
  if a == "primary" then
    local old, m = r:pick()
    if not old then return end
    if not self:mayCome(m) then return Sound.answer("no") end
    self:trade(old, m, function()
      if swap then
        self.sure = { undo = { m, old } }
        return
      end
      if called then r:back() end -- there the cursor goes back to who came in
      r.picked, self.swapped = nil, true
    end)
  elseif a == "menu" and called then
    if #alive(self.party) > 0 and not r.picked then self.sure = {} end
  elseif a == "secondary" or a == "menu" and not swap then
    if not r:back() and not called then self:leaveRelief() end
  else
    r:move(a)
  end
end

-- After a change nobody in front may be left who stands. Answers whether that keeps one on the page.
function Battle:nobodyStands()
  if not self.swapped and self.relieves ~= "called" or #alive(self.party) > 0 then return false end
  self.message = T(self.relieves == "called" and "battle.callrelief" or "battle.useless")
  Sound.answer("no")
  return true
end

function Battle:leaveRelief()
  if self:nobodyStands() then return end
  if self:parts(function() self:leaveRelief() end, self.relieves == "swap" and "move" or "command") then return end
  if self.relieves == "called" then return self:goesOn() end
  self.relief, self.sure = nil, nil
  if self.relieves == "swap" then return self:backToMove() end
  if not self.swapped then return self:menu() end
  self:say(self.traded, "")
  self.swapped, self.traded = nil, nil
  self:wait(self:look().pause or 0.5)
end

-- From the change to the page for moving, where it began
function Battle:backToMove()
  self.relieves, self.traded = nil, nil
  self.phase, self.cursor, self.message = "move", self:firstFree() or self.actor.place, T("battle.where")
end

-- Back from the list of the items to the commands
function Battle:leaveBag() self.phase = "command" end

-- "Auto" (Lost Evolution): it does something by itself, for this one turn (seen in melonDS)
function Battle:auto()
  local able, a = {}, self.actor
  if self.law.auto then
    local skill, target = self.law.auto(a, self.party, self.enemies)
    if skill and target then return self:use(a, skill, target) end
    return self:protect(a)
  end
  for _, helps in ipairs({ false, true }) do -- attacks, or if it has none for its MP what helps
    for _, s in ipairs(#able == 0 and self:skillList() or {}) do
      if self:usable(s) and (s.own or false) == helps then able[#able + 1] = s end
    end
  end
  local proxy = setmetatable({ skills = able, weights = false }, { __index = a })
  local skill, target
  if #able > 0 then
    skill, target = self.law.choose(proxy, self.party, self.enemies, basicSkill(a), rng)
  end
  if skill and target then return self:use(a, skill, target) end
  self:protect(a)
end

-- Items: pick one, then who gets it. Using one takes the turn.
function Battle:useful()
  local st, content = App.state, App.content
  return ItemText.bag(st, content, { use = true }, nil, function(_, it)
    if it.effect == "digivolve" then return not content.game.disk end
    for _, m in ipairs(self:team()) do
      if Items.helps(it, m, true) then return false end
    end
    return true
  end)
end

function Battle:openBag()
  local rows = self:useful()
  if #rows == 0 then
    self.message = T("battle.bagempty")
    return
  end
  if self:look().plain then table.remove(rows, 1) end -- without the title of the only group
  self.bag, self.first = List.new(rows), nil
  self.phase, self.message = "bag", T("battle.whichitem")
end

function Battle:pickItem()
  local row = self.bag:current()
  if row.dim then
    self.message = T("battle.useless")
    return
  end
  local it = App.content.items[row.id]
  if it.effect == "digivolve" then -- a Digivolve Disk: at once, on all five places
    local a, content = self.actor, App.content
    local base = content.species[a.id].base
    local skill = Combat.diskSkill(content, base.race, Evolve.stage(content, a.id))
    Items.remove(App.state, row.id)
    return self:use(a, skill, alive(skill.own and self.party or self.enemies)[1])
  end
  local down, what = it.effect == "revive", { targets = it.targets, all = it.all, own = true }
  local function those(row)
    local side = {}
    for _, m in ipairs(row) do
      if (m.hp <= 0) == down then side[#side + 1] = m end
    end
    return side
  end
  self.item = it
  self.targets, self.cursor = Combat.places(those(self.party), what, down)
  if self.rear then self:behind(those(self.rear), what, down) end
  self.phase, self.message = "target", it.name
end

-- who: uses it, nil: the one whose turn it is. Returns whether it was used.
function Battle:useItem(target, who)
  local reach, was = Combat.reach(self:row(target), self.item, target), {}
  if self.rear and self.item.team then
    for _, m in ipairs(Combat.reach(target.rear and self.party or self.rear, self.item)) do
      reach[#reach + 1] = m
    end
  end
  for i, m in ipairs(reach) do
    was[i] = { m.hp, m.sp }
  end
  local results = Items.use(App.state, App.content, self.item.id, reach, true)
  if not results then
    self.message = T("battle.useless")
    return false
  end
  who = who or self.actor
  self.last = { item = self.item, target = target, who = who }
  if results[1].exp then self.more = (self.more or 0) + results[1].exp end -- for the end of the battle (0x0225FB18)
  self:say(T("battle.uses", who.name, self.item.name), "")
  local function done()
    self.cast = nil
    self:show(results)
    self:wait((self:look().pause or 0.75) + self.late)
  end
  self.cast = Cast.new({ id = self.item.picture }, true)
  if not self.cast then
    done()
    return true
  end
  for i, m in ipairs(reach) do -- what it gave is seen after its picture, a fallen one stays down until then
    was[i], m.hp, m.sp = { m.hp, m.sp }, was[i][1], was[i][2]
  end
  local function given()
    for i, m in ipairs(reach) do
      m.hp, m.sp = was[i][1], was[i][2]
    end
    done()
  end
  self.castOn, self.castPlace, self.castDone, self.phase = reach, nil, given, "cast"
  return true
end

-- a: who tries it, see Battle:repeated
function Battle:flee(a)
  self.last = { fled = true, who = a }
  if self.law.canRun(a, self.enemies, rng, self.party, not self.rules.noReserve and App.state.reserve) then
    self.message, self.away = T("battle.away"), true
    App.state.vars.fled = (App.state.vars.fled or 0) + 1
    self.phase, self.leaveT = "leave", 0
  else
    self.message = T("battle.stuck")
    self:wait(0.6)
  end
end

-- Whoever went down counts as defeated, also when one runs away afterwards; not in a game that counts them when the
-- battle is won (Lost Evolution 0x020AE6E0)
function Battle:fallen()
  for _, m in ipairs(self.enemies) do
    local down = m.hp <= 0 and not m.fled
    if down and not m.counted and not App.content.game.countsWins then
      Quests.tally(App.state, App.content, "beaten", m.id)
    end
    if down and not m.counted then Mods.tell(App.content, "defeated", App.state, App.content, m) end
    m.counted = down or nil
  end
  for _, m in ipairs(App.content.statuses and self.units or {}) do
    if Combat.body(m).hp <= 0 then
      m.ails, m.plan = nil, nil
    end
  end
end

-- Ends the turn: poison, then a pause before the next one.
function Battle:wait(s)
  self.phase, self.waitT = "wait", s
  local n = self.law.endTurn(self.acting)
  if n then self:show({ { who = self.actor, damage = n } }) end
  if self.actor.ails and self.acting == self.actor and (self.acting.ahead or 0) <= 0 then
    self:show(Ails.finish(self.actor))
  end
  local words, changed
  if self.law.after then
    words, changed = self.law.after(self.acting, self.units)
  end
  if not words then return end
  self.follows = function() -- somebody says something before the next turn
    self.message, self.phase, self.waitT = words, "wait", 1.75
    if changed then self.changing = { who = self.actor, t = -0.5 } end
  end
end

function Battle:protect(m)
  self.last = nil
  local a = self.actor
  self.protecting = nil
  self.law.protect(self.units, a, m.place)
  self:say(m == a and T("battle.guards", a.name) or T("battle.protects", a.name, m.name), T("battle.hunker"))
  self:wait(self:look().pause or 0.5)
end

-- Moving takes no time: the menu is there again afterwards.
function Battle:move(place)
  self.cursor = place
  if App.content.game.moveEmpty then
    local was = self.actor.place
    if not self:free(place) then return end
    return self:flies({ { m = self.actor, from = { 1, was }, to = { 1, place } } }, function()
      self.law.move(self.units, self.actor, place)
      St.arrange(self.party)
      Sound.word("up")
      self.cursor = App.content.game.moveEmpty == "first" and self:nextFree(0, 1) or was
    end)
  end
  if self.law.move(self.units, self.actor, place) then
    St.arrange(self.party)
    Sound.word("up")
  end
end

-- Is there nothing the command could do now? For the crosses over the signs of the menu.
function Battle:cannot(id)
  if
    id == "run" and self.fixed and not self.rules.mayRun
    or id == "item" and self.rules.noItems
    or self:refuses(id)
  then
    return true
  end
  if id == "change" then return #self:waiting() == 0 end
  return id == "item" and #self:useful() == 0
end

-- Does this fight refuse the command? Ours: Guard is let through for one who has no MP left for any skill, else nobody
-- could end the turn.
function Battle:refuses(id)
  local locked = self.rules.locked
  if not (locked and locked[id]) then return false end
  if id ~= "guard" then return true end
  for _, s in ipairs(self:skillList()) do
    if self:usable(s) then return true end
  end
  return false
end

-- Does the look first let go what is on the screen? Then `act` comes later.
-- to: the page that follows
function Battle:parts(act, to)
  local parts = self:look().parts
  return parts and parts(self, act, to)
end

-- Lets cards fly to their new places if the look shows that; `act` follows.
function Battle:flies(cards, act)
  local fly = self:look().fly
  if not (fly and fly(self, cards, act)) then act() end
end

-- Does nobody of the team stand there?
function Battle:free(place)
  for _, m in ipairs(self.party) do
    if m.place == place then return false end
  end
  return true
end

-- Where the cursor for moving begins: World DS, Dawn and Dusk begin at the left ("first"), Lost Evolution at the right
function Battle:firstFree()
  local way = App.content.game.moveEmpty
  if way then return self:nextFree(way == "first" and 0 or 6, way == "first" and 1 or -1) end
end

-- The next free place from `from` on, that way; nil: none
function Battle:nextFree(from, by)
  for i = from + by, by > 0 and 5 or 1, by do
    if self:free(i) then return i end
  end
end

-- Back from aiming: to the skills or things it came from (seen in all four games), from "Guard" to the commands.
function Battle:unaim()
  local to = self.protecting and "command" or self.item and "bag" or "skills"
  local function act()
    self.phase, self.protecting = to, nil
    if to ~= "skills" then return end
    self.cursor, self.message = 1, T("battle.whichskill")
    for i, s in ipairs(self:skillList()) do
      if s == self.skill then self.cursor = i end
    end
  end
  if not self:parts(act, to) then act() end
end

local PAGE = { skill = "skills", item = "bag", guard = "target" } -- which page a command opens
function Battle:command(id)
  local a = self.actor
  if id == "move" and self.rear then id = "change" end -- one moves to the other row
  if self:refuses(id) then
    self.message = T("battle.locked")
    Sound.answer("no")
    return
  end
  -- the last command of each one counts as soon as it is chosen (seen in Lost Evolution)
  if not self:cannot(id) then
    self.did[a] = id
    if self:parts(function() self:command(id) end, PAGE[id] or id) then return end
  end
  if id == "skill" and #self:skillList() > 0 then
    self.phase, self.cursor, self.message = "skills", self:firstSkill(), T("battle.whichskill")
  elseif id == "guard" and App.content.game.protect == "self" then
    self:protect(a)
  elseif id == "guard" and App.content.game.protect then
    self.targets, self.skill, self.item, self.protecting = alive(self.party), nil, nil, true
    self.phase, self.cursor, self.message = "target", 1, T("battle.protect")
    for i, m in ipairs(self.targets) do
      if m == a then self.cursor = i end
    end
  elseif id == "move" then
    self.phase, self.cursor, self.message = "move", self:firstFree() or a.place, T("battle.where")
  elseif id == "run" and self.fixed and not self.rules.mayRun then
    self.message = T("battle.norun")
    self.last = { words = self.message }
    self:wait(0.6) -- trying costs the turn, as when it fails elsewhere (0x0224D8D4)
  elseif id == "run" then
    self:flee(a)
  elseif id == "item" and self.rules.noItems then
    self.message = T("battle.noitems")
  elseif id == "item" then
    self:openBag()
  elseif id == "auto" then
    self:auto()
  elseif id == "change" and #self:waiting() > 0 then
    self:openReserve()
  elseif id == "change" then
    self.message = T("battle.nochange")
    Sound.answer("no")
  end
end

-- What a battle brings, in parts. `gain` is for the pages of the classic look (src/ui/battle/results.lua): { items,
-- team, food, exp = { [family] = EXP }, total, money }; `lines` are the sentences of the other looks, lines.items[line]
-- = the thing whose picture stands beside it.

-- The best that somebody wears for `key`, like more EXP
local function bestGear(all, key)
  local n = 0
  for _, m in ipairs(all) do
    n = math.max(n, m.gear and m.gear[key] or 0)
  end
  return n
end

-- How a Digimon is before or after it grows
-- For the page of a new level: its own values, without what it wears (seen in World DS, Dawn and Lost Evolution)
local function snapshot(m)
  local s = St.baseStats(App.content, m)
  return { level = m.level, hp = m.hp, sp = m.sp, stats = s, aptitude = m.aptitude, loyalty = m.loyalty }
end

-- EXP by family, and in all
local function earned(beaten, more)
  local races, total = {}, 0
  for _, e in ipairs(beaten) do
    local wild = e.wild or App.content.species[e.id].wild
    for r, n in pairs(wild and wild.exp or { [0] = Rules.expReward(e) }) do
      n = math.floor(n * (100 + more) / 100)
      races[r], total = (races[r] or 0) + n, total + n
    end
  end
  return races, total
end

-- One of the team gets its EXP. Answers what the page about it shows.
function Battle:grow(m, races, lines)
  local content = App.content
  local sp = content.species[m.id]
  local function leaves(level) -- the EXP that a level takes, 0 on the last one
    return level < math.min(99, m.aptitude or 99) and Rules.expPerLevel(level, sp, content.growth) or 0
  end
  local one = {
    m = m,
    level = m.level,
    full = leaves(m.level),
    need = math.max(0, leaves(m.level) - (m.exp or 0)),
    levels = {},
    down = m.hp <= 0,
    before = snapshot(m),
  }
  if one.down then return one end
  if not self.law.friends then m.loyalty = math.min(100, (m.loyalty or Rules.loyalty) + 1) end
  local knew = m.moves and #m.moves
  if Farm.grow(App.state, content, m, races) > 0 then lines[#lines + 1] = T("battle.reached", m.name, m.level) end
  for i = (knew or 0) + 1, knew and #m.moves or 0 do
    one.learned = T("battle.learned", m.name, content.skills[m.moves[i]].name)
    lines[#lines + 1] = one.learned
    one.skills = one.skills or {}
    one.skills[#one.skills + 1] = content.skills[m.moves[i]].name
  end
  for level = one.level + 1, m.level do
    one.levels[#one.levels + 1] = leaves(level)
  end
  one.after = snapshot(m)
  return one
end

-- Money, food and things that the beaten ones carried, each with its own chance (0x0222D8F8). Answers the money.
local MOST_THINGS = 3 -- (Lost Evolution: law.things) of one battle, and one of each enemy: the second it can carry wins (0x0224D3A0)
local function spoils(beaten, all, gain, lines, law)
  local state, content = App.state, App.content
  local money, more, luck = 0, law.reward and 0 or bestGear(all, "money"), bestGear(all, "drop") / 1000
  for _, e in ipairs(beaten) do
    local w = e.wild or content.species[e.id].wild
    if w then
      if not e.fled then money = money + math.floor(w.money * (100 + more) / 100) end
      local food = math.max(0, w.food)
      for _, part in pairs(e.parts or {}) do
        food = food + math.max(0, content.species[part.id].wild.food)
      end
      state.food = math.min(Rules.maxMoney, (state.food or 0) + food)
      gain.food = gain.food + food
      local item
      for _, d in ipairs(w.drops) do
        if love.math.random() < d.rate + luck then item = d.item end
      end
      if e.loot then -- Dawn and Dusk: it depends on the place; Super Xros Wars: on who it is
        local bits
        local found
        found, bits = Encounter.loot(e.loot.own or content.loot[e.loot.list], e.loot.rare, rng)
        item = found or item
        bits = math.floor((bits or 0) * (e.wild and e.wild.bits or 1)) -- one that a mod has raised: src/grown.lua
        money = money + math.floor(bits * (100 + more) / 100)
      end
      if
        item
        and content.items
        and #gain.items < (law.things or MOST_THINGS)
        and Items.add(state, content, item) > 0
      then
        gain.items[#gain.items + 1] = item
        lines[#lines + 1] = T("battle.got", content.itemName(item))
        lines.items = lines.items or {}
        lines.items[#lines] = item
      end
    end
  end
  return law.reward and law.reward(all, "money", money) or money
end

-- A sentence before all others; the pictures of the things move down with their lines
local function putFirst(lines, text)
  local moved = {}
  for i, item in pairs(lines.items or {}) do
    moved[i + 1] = item
  end
  lines.items = lines.items and moved
  table.insert(lines, 1, text)
end

function Battle:win()
  Sound.scene(self.fixed and "win" or "winWild") -- of a battle of the story and of one with wild Digimon (0x0222E578)
  for _, e in ipairs(self.enemies) do
    if App.content.game.countsWins and not e.fled then Quests.tally(App.state, App.content, "beaten", e.id) end
  end
  if self.rules.noReward then
    self.message, self.results, self.phase, self.leaveT = T("battle.won"), {}, "leave", 0
    return
  end
  local all, beaten = {}, {}
  for _, l in ipairs({ self.party, not self.rules.noReserve and App.state.reserve or {} }) do
    for _, m in ipairs(l) do -- those who wait earn as much as those who fight
      all[#all + 1] = m
    end
  end
  for _, e in ipairs(self.enemies) do
    if not e.fled then beaten[#beaten + 1] = e end
  end

  local lines, gain = {}, { items = {}, team = {}, food = 0 }
  gain.exp, gain.total = earned(beaten, self.law.reward and 0 or bestGear(all, "exp"))
  if self.law.reward then
    gain.total = self.law.reward(all, "exp", gain.total) + (self.more or 0)
    gain.exp = { [0] = gain.total }
  end
  for i, m in ipairs(all) do
    local before = Evolve.ready(App.state, App.content, m)
    local own = self.law.share and { [0] = self.law.share(m, gain.total) } or gain.exp
    gain.team[i] = self:grow(m, own, lines)
    for id in pairs(Evolve.ready(App.state, App.content, m)) do
      if not before[id] and self:look().news then
        App.canDigivolve = App.canDigivolve or {} -- the field says so, once one can walk again
        App.canDigivolve[#App.canDigivolve + 1] = m.name
        break
      end
    end
  end
  -- What an enemy of Lost Evolution leaves is settled before the battle, so one that ran leaves it, too.
  gain.money = spoils(self.law.things and self.enemies or beaten, all, gain, lines, self.law)
  for _, name in ipairs(self.law.won and self.law.won(App.state, App.content, self.enemies) or {}) do
    lines[#lines + 1] = T("battle.melody", name)
  end
  Items.pay(App.state, gain.money)
  if gain.money > 0 then putFirst(lines, T("battle.money", gain.money)) end

  self.message, self.results = T("battle.victory", gain.total), lines
  self.phase, self.leaveT = "leave", -0.8
  local pages = self:look().results
  if pages then
    self.pages, self.phase = pages(gain), "results"
    if self:look().news then -- all of it is in the summary
      self.message, self.results = nil, nil
    end
  end
end

-- Nobody keeps what a skill did; those in the reserve were there as well.
function Battle:over()
  self.law.clear(self.party)
  if not self.rules.noReserve then self.law.clear(App.state.reserve or {}) end
end

function Battle:lose()
  self.message = T("battle.lost")
  self:over()
  self.cleared = true
  St.rest(self.party)
  if not self.rules.noReserve then St.rest(App.state.reserve or {}) end
  if not self.done then
    App.state.map, App.state.pos = nil, nil
  end
  self.lost = true
  self.phase, self.leaveT = "leave", 0
end

local SURPRISE = { team = "battle.first.team", enemies = "battle.first.enemies" }
function Battle:update(dt)
  self.t = self.t + dt
  local place = self.opening and self.opening:onMap() and below(self)
  if place and place.t then place.t = place.t + dt end -- everyone there goes on breathing while it turns white
  local c = self.changing
  if c then
    if c.t < 0 and c.t + dt >= 0 then Sound.effect(App.content.game.sounds.change) end
    c.t = c.t + dt
    if c.t > 0.5 then self.changing = nil end
  end
  for i = #self.fx, 1, -1 do
    self.fx[i].t = self.fx[i].t + dt
    if self.fx[i].t > (self:look().life or 0.9) then table.remove(self.fx, i) end
  end
  if self.lunge then
    self.lunge.t = self.lunge.t + dt
    if self.lunge.t > 0.3 then self.lunge = nil end
  end
  if self.strike then
    self.strike.t = self.strike.t + dt
    if self.strike.t > self.strike.life then self.strike = nil end
  end
  Gauge.update(self.enemies, dt, Layout.drain)
  Gauge.update(self.party, dt, Layout.drain)
  if self:look().update then self:look().update(self, dt) end
  if self.phase == "intro" then
    local over = self.opening:update(dt, Sound.opening)
    if not self.plays then self:music() end
    if over then
      self.opening = nil
      local first = self.rules.first
      if not first then return self:advance() end
      local words = T(SURPRISE[first])
      self:say(words, words)
      self.last = { words = self.message }
      self.phase, self.waitT = "wait", 1.4
    end
  elseif self.phase == "cast" then
    if self.cast:update(dt) then self.castDone() end
  elseif self.phase == "enemy" then
    self.actT = self.actT + dt
    local look = self:look()
    if self.actT > (look.ready or 0.45) + (look.held and look.held(self) or 0) then self:enemyTurn(self.acting) end
  elseif self.phase == "wait" then
    self.waitT = self.waitT - dt
    if self.waitT <= 0 then
      local on = self.follows
      self.follows = nil
      if on then
        on()
      else
        self:advance()
      end
    end
  elseif self.phase == "results" then
    local ran = self.pages:runs() and self.pages.left > 0
    if self.pages:update(dt) then Sound.word("levelUp") end
    local runs = self.pages:runs() and self.pages.left > 0
    if runs and not ran then
      Sound.word("count")
    elseif ran and not runs then
      Sound.hush("count")
    end
  elseif self.phase == "leave" then
    self.leaveT = self.leaveT + dt
    if self.leaveT > 1.2 then
      if not self.cleared then self:over() end
      St.save(App.state, App.content)
      Scenes.pop()
      if self.done then return self.done(not self.lost, self.away) end
      if self.lost then Scenes.switch(require("src.scenes.field").new()) end
    end
  end
end

-- Back to the commands.
function Battle:menu()
  self.phase, self.choice, self.message, self.protecting = "command", nil, T("battle.what", self.actor.name), nil
end

-- Only a choice answers with a sound: keys that do nothing, as while the battle begins or others act, are silent.
function Battle:quiet(_, isRepeat)
  return self.opening ~= nil or not CHOICE[self.phase] or isRepeat and self.phase ~= "bag"
end

function Battle:pressed(a, isRepeat)
  if isRepeat and self.phase ~= "bag" then return end -- holding a direction must not confirm the command it picked
  if self.opening then
    if a == "primary" or a == "secondary" then self.opening:skip() end
  elseif self.parting or self.flight or self.trans and not self.trans.ready then -- what was chosen is on its way, see Battle:parts and Battle:flies
    return
  elseif self.phase == "command" then
    self:look().pressed(self, a)
  elseif self.phase == "skills" then
    local list = self:skillList()
    if a == "up" then
      self.cursor = (self.cursor - 2) % #list + 1
    elseif a == "down" then
      self.cursor = self.cursor % #list + 1
    elseif a == "primary" then
      if self:usable(list[self.cursor]) then
        if self:parts(function() self:aim(list[self.cursor]) end, "target") then return end
        self:aim(list[self.cursor])
      else
        local s = list[self.cursor]
        self.message = T(s.recipe and not self:together(s) and "battle.notogether" or "battle.nomp")
      end
    elseif a == "secondary" then
      if self:parts(function() self.phase = "command" end, "command") then return end
      self.phase = "command"
    end
  elseif self.phase == "bag" then
    if a == "up" or a == "down" then
      local by = a == "up" and -1 or 1
      if not self.bag:move(by) and App.content.game.bagTurns then -- on from the other end
        self.bag.sel = by > 0 and 0 or #self.bag.rows + 1
        self.bag:move(by)
      end
    elseif a == "primary" then
      if not self.bag:current().dim and self:parts(function() self:pickItem() end, "target") then return end
      self:pickItem()
    elseif a == "secondary" then
      if self:parts(function() self:leaveBag() end, "command") then return end
      self:leaveBag()
    end
  elseif self.phase == "target" then
    local n, look = #self.targets, self:look()
    -- they move the view, see M.update there
    if (a == "up" or a == "down") and look.tilts and look.tilts(self) then return end
    if a == "up" or a == "left" then
      self.cursor = math.max(1, self.cursor - 1) -- it stops at the ends (0x02234658)
    elseif a == "down" or a == "right" then
      self.cursor = math.min(n, self.cursor + 1)
    elseif a == "primary" then
      local function act()
        if self.protecting then
          self:protect(self.targets[self.cursor])
        elseif self.item then
          self:useItem(self.targets[self.cursor])
        else
          local target, picked = self.targets[self.cursor], nil
          if self:left() > 0 then
            self:pick()
            target, picked = self.chosen[1], self.chosen
          end
          self:use(self.actor, self.skill, target, picked)
        end
      end
      if self:left() > 1 then
        if not self:parts(function() self:pick() end, "target") then self:pick() end
      elseif not self:parts(act, "act") then
        act()
      end
    elseif a == "secondary" then
      self:unaim()
    end
  elseif self.phase == "move" then
    local empty = App.content.game.moveEmpty
    if a == "left" then
      self.cursor = empty and (self:nextFree(self.cursor, -1) or self.cursor) or math.max(1, self.cursor - 1)
    elseif a == "right" then
      self.cursor = empty and (self:nextFree(self.cursor, 1) or self.cursor) or math.min(5, self.cursor + 1)
    elseif a == "primary" and self.cursor ~= self.actor.place then
      self:move(self.cursor)
    elseif a == "menu" and self:canSwap() then
      local function act() self:openReserve("swap") end
      if not self:parts(act, "relief") then act() end
    elseif a == "primary" or a == "secondary" or a == "menu" then
      if self:parts(function() self:menu() end, "command") then return end
      self:menu()
    end
  elseif self.phase == "relief" then
    self:onRelief(a)
  elseif self.phase == "cast" and a == "primary" then
    self.castDone()
  elseif self.phase == "results" and (a == "primary" or a == "secondary") then
    local how, up = self.pages:next()
    if how == "count" then
      Sound.hush("count")
      if up then Sound.word("levelUp") end
    elseif how == "page" then
      Sound.word("page")
    elseif how == "over" then
      self.phase, self.leaveT = "leave", 1.2
    end
  elseif self.phase == "leave" and a == "primary" then
    self.leaveT = math.max(self.leaveT, 1.2)
  end
end

return Battle
