-- Plays the script of a place in the field: moves people, shows talk and choices, starts battles.
-- content.maps.script(index, state, host) returns the script; its requests are described in src/rom/mapscript.lua.
-- This object is the script's host. While `busy` is true the player cannot walk.
local T = require("src.lang").text
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Dialog = require("src.ui.dialog")
local Strip = require("src.ui.strip")
local Upper = require("src.ui.upperscene")
local Credits = require("src.scenes.credits")
local Saves = require("src.saves")
local Mods = require("src.mods")
local Gate = require("src.ui.gate")
local WorldMap = require("src.ui.worldmap")
local PartMap = require("src.ui.partmap")
local PortMap = require("src.ui.portmap")
local Balloon = require("src.ui.balloon")
local St = require("src.state")
local Rest = require("src.rest")
local Items = require("src.items")
local Sprites = require("src.rom.fieldsprites")
local Farm = require("src.farm")
local Evolve = require("src.evolve")
local Sound = require("src.sound")
local Union = require("src.union")
local Walk = require("src.walk")

local Rules = require("data.rules")
local Num = require("src.num")

local BUBBLE = 70 -- ticks that a bubble stays over a head, if the game has no `emoteTicks`
local SCREEN = require("data.ui.field").screen
local Typed = require("src.typed")
local STILL = 150 -- so long the window stays over a picture in which nothing moves

local E = {}
E.__index = E

-- field: the scene; it has p (player position), slots { [slot] = object }, triggers, groups and dir
-- before: the events of the place one comes from, nil at the start and after a defeat
function E.new(field, index, before)
  local self = setmetatable({
    field = field,
    moves = {},
    routes = {},
    emotes = {},
    effects = {},
    alpha = 1,
    dark = 0,
    darkTo = 0,
    busy = true,
    late = 0,
  }, E)
  local maps = App.content.maps
  self.script = maps.script and maps.script(index, App.state, self) or nil
  if self.script then
    self.script.parallel = true
    if before and before.script then self.script:follow(before.script, before.upper) end
  end
  self.window = before and before.window or Upper.new()
  self.upper = before and before.upper or nil -- a scene on the upper screen goes on while those below change the place
  self.talk = self.script and self.script.TALK or 100
  if not self.script then self.busy = false end
  return self
end

-- The script's next request, after `answer` to the last one.
function E:go(answer)
  if not self.script then return end
  local q = self.script:resume(answer)
  self.request, self.busy = q, q.type ~= "idle" and q.type ~= "stop"
  local ending = App.content and App.content.game.maps and App.content.game.maps.ending
  if ending and q.type == "stop" and App.state.map == ending.map or self.over and not self.busy then
    return Scenes.switch(require("src.scenes.title").new())
  end
  -- it would stand in the way of the player
  if self.upper and not self.busy and not self.script:directs() then self.upper = nil end
  if q.type == "say" then
    self.dialog = Dialog.say(q.text, q.name, self:speaker(q))
  elseif q.areas and #q.areas > 0 then
    Mods.tell(App.content, "areas", App.state, App.content, q.areas)
    local page = Gate
    for _, p in ipairs({ PartMap, PortMap, WorldMap }) do
      if p.fits(q.areas) then
        page = p
        break
      end
    end
    q.areas.back = self.field.back
    self.dialog = page.new(q.areas)
  elseif q.type == "choice" then
    self.dialog = Dialog.choice(q.options, q.question and Dialog.say(q.question) or self.dialog)
  else
    self.dialog = nil
    if q.type == "wait" then
      self.ticks = q.ticks
    elseif q.type == "battle" then
      self:battle(q)
    elseif q.type == "map" then
      self.field:arrive(q.map, q.trigger) -- replaces this object
    elseif q.type == "mode" then
      self:screen(q)
    elseif not self.busy and self:hero() then
      Mods.tell(App.content, "place", App.state, App.content, self.field)
    end
  end
end

-- Goes on at another place of the script while no scene plays: false when one does.
function E:jump(at)
  if self.busy or not self.script then return false end
  self.script.stack, self.script.pc = {}, at
  self:go()
  return true
end

-- A question of the engine's own while no scene plays, in the same balloon: done(index of the option, from 0). Without
-- options something is only said, then done(). who: { slot, name, mon = species } of the speaker, else the player
function E:ask(text, options, done, who)
  self.busy, self.asking = true, { options = options, done = done }
  if who then
    self.dialog = Dialog.say(text, who.name, self:speaker(who))
    return
  end
  local t = App.content.game.talk
  local p = t and t.player -- the player says it, as in the original
  self.dialog = Dialog.say(
    text,
    p and Typed.player(App.content, App.state),
    { fixed = 4, face = p and (App.state.flags[p.flag] and p.girl or p.boy) }
  )
end

function E:asked(answer)
  local a = self.asking
  if a.options and not self.dialog.options then
    self.dialog = Dialog.choice(a.options, self.dialog)
    return
  end
  self.asking, self.dialog, self.busy = nil, nil, false
  a.done(answer)
end

-- Tell the script what the player did: entered rectangle k, or spoke to slot s (talk + s).
function E:fire(event)
  if self.busy or not self.script then return false end
  -- someone without words: what is behind counts
  if self.script.answers and not self.script:answers(event) then return false end
  if self:hero() then Rest.mark(self.field) end
  self:go(event)
  return true
end

-- Another screen of the game. Those that do not exist yet are skipped (link play and so on).
function E:screen(q)
  local def = q.shop and App.content.shops and App.content.shops[q.shop]
  local function done() self.showing = false end
  local shop
  if def and def.type == "goods" and App.content.farm then
    shop = require("src.scenes.counter").goods(q.shop, done)
  elseif def and def.type == "farm" and App.content.farm then
    shop = require("src.scenes.counter").service(q.shop, done)
  elseif def then
    shop = require("src.scenes.shop").new(q.shop, done)
  end
  if q.farm and App.content.farm and #(App.state.farms or {}) > 0 then
    shop = require("src.scenes.farm").new(App.state.shown, done)
  end
  if q.union and App.content.union then
    shop = require("src.scenes.union").new(Union.of(App.content).counter(App.content, q.union), done)
  end
  if q.lab and App.content.lab then
    local menu = App.content.game.lab.menu
    shop = require(App.content.game.lab.scene or menu and "src.scenes.digilab" or "src.scenes.lab").new(done)
  end
  if q.name then shop = self:naming(q.name, done) end
  if q.staff and App.content.staff then shop = require("src.scenes.staff").new(done) end
  local credits = App.content.game.credits
  if credits and q.mode == 0x13 and q.sub == 15 and Credits.has() then
    shop = Credits.new(function()
      for _, flag in ipairs(credits.flags or {}) do
        App.state.flags[flag] = true
      end
      done()
    end)
  end
  if shop then
    self.showing = true
    Scenes.push(shop)
  else
    self.skipped = q
  end
end

-- The keyboard: a name for the Digimon that joined last, or a password.
function E:naming(what, done)
  local st, content = App.state, App.content
  local Naming = require("src.scenes.naming")
  if what == "password" then
    local p = content.game.passwords and content.passwords
    return p
        and Naming.new({
          title = T("name.password"),
          max = p.digits,
          digits = not p.letters,
          exact = true,
          back = true,
          done = function(text)
            if text and p.flags and p.flags[text] then st.flags[p.flags[text]] = true end
            -- Lost Evolution: the script wants its number, 0 without an answer
            st.vars.password = text and (p.numbers and p.numbers[text:upper()] or -1) or 0
            done()
          end,
        })
      or nil
  end
  if what == "farm" then
    local f = st.farms and st.farms[#st.farms]
    -- World DS: up to five letters, the game adds the rest (0x02081A5C)
    local tail = content.game.farm and content.game.farm.surname
    if f and tail then
      return Naming.new({
        title = T("name.farm", tail.text),
        max = tail.max,
        text = "",
        ask = true,
        back = true,
        done = function(name)
          if name and name ~= "" then f.name = name .. tail.text end
          done()
        end,
      })
    end
    return f
        and Naming.new({
          title = T("name.island"),
          max = Farm.longest(content),
          text = f.name or content.farm.suggested and content.farm.suggested(#st.farms) or "",
          default = function() return Naming.cut(Farm.unnamed(st, content, #st.farms), Farm.longest(content)) end,
          ask = true,
          back = true,
          kept = f.kept,
          done = function(name, kept)
            if name then
              f.name, f.kept = name, kept
            end
            done()
          end,
        })
      or nil
  end
  local m = st.newest or st.party[1]
  return m
      and Naming.new({
        title = T("name.digimon", content.species[m.id].name),
        max = Rules.names.digimon,
        text = Naming.cut(m.name, Rules.names.digimon),
        default = Naming.cut(content.species[m.id].name, Rules.names.digimon),
        ask = content.species[m.id].name,
        back = true,
        kept = Typed.kept(content, m),
        done = function(name, kept)
          if name then St.rename(content, m, name, kept) end
          done()
        end,
      })
    or nil
end

-- won: true, or false when the script goes on after a defeat. wild: against those that live here. done(won): for a
-- battle that no script asked for; not called when the defeat leads elsewhere
function E:battle(q, done)
  if q.wild then
    self.field:wild(function(won) self.result = won and "win" or "lose" end)
    return
  end
  local wild = {
    slots = { { rate = 1, members = q.members, places = q.places } },
    fixed = true,
    noReward = q.noReward,
    noReserve = q.noReserve,
    noItems = q.noItems,
    locked = q.locked,
    mayRun = q.mayRun,
    noMelody = q.noMelody,
    music = q.music,
    background = q.background,
    mod = q.mod,
  }
  self.field:fought()
  Scenes.push(require("src.scenes.battle").new(wild, function(won, fled)
    self:fade(false) -- a scene that went dark before is seen again: no script says so itself
    if won or q.mayLose or not self.field:defeat() then
      if done then return done(won) end
      self.result = fled and q.mayRun and "run" or won and "win" or "lose"
    end
  end, nil, self.field:battlefield()))
end

-- The script opens the farm view or puts it away
function E:farmView(on)
  if self.field and self.field.farm then self.field.farm:put(not on) end
end

-- Who says it, for the balloon: what he covers of the view, or one of the fixed places (numbers from -1 down)
function E:speaker(q)
  if q.strip and Strip.has() then
    return { strip = Strip.kind(q.strip[1], q.strip[2], self.upper and self.window), face = q.face }
  end
  local f = self.field
  if not App.content.game.talk or not q.slot or not f.camera then return nil end
  local face = q.face or q.mon and Balloon.face(q.mon)
  -- the balloon stays below the window of a scene
  local top = self.upper and self.window and self.window:bottom() or nil
  local k = q.slot < 0 and -1 - q.slot or q.slot > 0xFFF0 and 0xFFFF - q.slot
  if k and k <= 5 then return { fixed = k, face = face, top = top } end
  local o = f.p
  if q.slot ~= 0 then o = f.slots[q.slot] end
  if not o or o.hidden then return { fixed = 4, face = face, top = top } end
  local w, h = f:size(o)
  if not top then f:makeRoom(o, h, Dialog.room()) end
  local cx, cy, zoom = f:camera(true)
  if f.land then
    local x, y, by = require("src.ui.landview").at(f, o)
    if x then return { at = { x - w / 2 * by, y - h * by, w * by, h * by }, face = face, top = top } end
  end
  return { at = { (o.x - cx - w / 2) * zoom, (o.y - cy - h) * zoom, w * zoom, h * zoom }, face = face, top = top }
end

local function who(self, slot)
  if slot == 0 then return self.field.p end
  return self.field.slots[slot]
end

-- Whether what an "arrive" request waits for is over.
function E:arrived(q)
  if q.top then return not self.upper or self.upper:arrived(setmetatable({ top = false }, { __index = q })) end
  if q.effect then return self:effectOver(q.effect) end
  if q.pose then return self:posed(q.pose) end
  if q.bubble then return not self.emotes[who(self, q.bubble) or false] end
  return not (q.route and self.routes[q.slot] or self.moves[q.slot])
end

-- Does someone who strolls about say something right now?
function E:talking(slot)
  local q, r = self.request, self.routes[slot]
  return self.dialog ~= nil and q ~= nil and q.slot == slot and r ~= nil and r.forever
end

-- People on a route: the next thing they do.
function E:walkRoutes()
  for slot, r in pairs(self.routes) do
    local s = r.steps[r.at]
    if self:talking(slot) then -- stands still
    elseif not s then
      if r.forever and #r.steps > 0 then
        r.at = 1
      else
        self.routes[slot] = nil
      end
    elseif not r.begun then
      r.begun, r.left = true, s.ticks
      if s.type == "walk" then
        self:walk(slot, s.x, s.y, s.speed, s.straight)
      elseif s.type == "face" then
        local walks = s.dir >= 8 and s.dir < 16 and not who(self, slot).fixed -- walking on the spot is not shown
        self:face(slot, walks and s.dir - 8 or s.dir)
      end
    end
    if r.begun and not self.moves[slot] and not self:talking(slot) then
      if r.left then r.left = r.left - 1 end
      if not r.left or r.left <= 0 then
        r.at, r.begun = r.at + 1, false
      end
    end
  end
end

-- What happens in one sixtieth of a second, in parts ---------------------------------------------------------------

local function less(v, by) return v * (v - by) > 0 and v - by or 0 end
local function glides(self, m)
  local r = m.rest
  r.x, r.y = less(r.x, m.dx), less(r.y, m.dy)
  if r.x == 0 and r.y == 0 then
    self.moves.camera, self.field.glide = nil, nil
  end
end

-- People and the view go where a script sent them
function E:moveAll()
  for key, m in pairs(self.moves) do
    if m.rest then
      glides(self, m)
    else
      self:toGoal(key, m)
    end
  end
end

function E:toGoal(key, m)
  local o = m.who
  local dx, dy = m.x - o.x, m.y - o.y
  if key ~= "camera" and (dx ~= 0 or dy ~= 0) and not o.fixed then
    self:face(key, self.field.direction(dx, dy, m.straight))
  end
  local far = m.straight and math.sqrt(dx * dx + dy * dy) or math.max(math.abs(dx), math.abs(dy))
  if self:talking(key) then
    o.walking = false
  elseif far <= m.speed then
    o.x, o.y, o.walking = m.x, m.y, false
    self.moves[key] = nil
  elseif m.straight then
    o.x, o.y, o.walking = o.x + dx * m.speed / far, o.y + dy * m.speed / far, true
  else
    o.x, o.y, o.walking = Num.toward(o.x, m.x, m.speed), Num.toward(o.y, m.y, m.speed), true
  end
end

-- Effects go with a person, or on a curve: from, by (which only pulls) and to
function E:tickEffects()
  for i = #self.effects, 1, -1 do
    local p = self.effects[i]
    local o = p.with and who(self, p.with)
    if o then
      p.x, p.y = o.x + p.dx, o.y + p.dy
    elseif p.with then -- it goes away with that person, too
      table.remove(self.effects, i)
    end
    p.ticks = p.ticks + 1
    local m = p.move
    if m then
      m.at = m.at + 1
      local u = m.at / m.ticks
      local a, b, c = (1 - u) * (1 - u), 2 * u * (1 - u), u * u
      p.x, p.y = a * m.from[1] + b * m.by[1] + c * m.to[1], a * m.from[2] + b * m.by[2] + c * m.to[2]
      if m.at >= m.ticks then p.move = nil end
    end
  end
end

-- Everything that only counts on: darkness, shades, bubbles, glow, movements, how clear the effects are
function E:tickLooks()
  if self.dark ~= self.darkTo then self.dark = Num.toward(self.dark, self.darkTo, self.darkBy or 0.1) end
  for _, s in pairs(self.shades or {}) do
    s.at = s.at + 1
  end
  local most = App.content.game.maps and App.content.game.maps.emoteTicks or BUBBLE
  for o, e in pairs(self.emotes) do
    e.ticks = e.ticks + 1
    if e.ticks >= most then self.emotes[o] = nil end
  end
  for _, o in pairs(self.field.slots) do
    if o.glow then o.glow.at = o.glow.at + 1 end
    if o.pose then o.pose.at = o.pose.at + 1 end
  end
  local hero = self.field.p
  if hero and hero.pose then hero.pose.at = hero.pose.at + 1 end
  if self.alphaBy then
    self.alpha = Num.clamp(self.alpha + self.alphaBy, 0, 1)
    if self.alpha == (self.alphaBy > 0 and 1 or 0) then self.alphaBy = nil end
  end
end

-- The script goes on when what it waits for is over
function E:tickScript()
  local q, script = self.request, self.script
  if not q or self.asking then return end
  if script.tick then
    self.reached = self.reached or function(r) return self:arrived(r) end
    script:tick(self.reached)
    if self.field.events ~= self then return end -- it has led to another place
    if not self.busy and script:parked() then return self:go() end
  end
  if not self.busy then return end
  if q.type == "wait" then
    self.ticks = self.ticks - 1
    if self.ticks <= 0 then self:go() end
  elseif q.type == "arrive" then
    if self:arrived(q) then self:go() end
  elseif q.type == "mode" then
    if not self.showing then self:go() end
  elseif q.type == "battle" and self.result then
    local r = self.result
    self.result = nil
    self:go(r)
  end
end

function E:tick()
  if self.dialog then self.dialog:tick() end
  if self.dialog and self.dialog.over then self:go(self.dialog.over) end -- a page that answers late
  if self.upper then self.upper:tick() end
  local upper = self.upper
  if upper and upper.still then -- only a picture, like the sky: gone after a while when nothing moves in it
    local moves = #upper.effects > 0
    for _, slide in pairs(upper.field.slides or {}) do
      moves = moves or slide.to ~= nil
    end
    upper.still = moves and 0 or upper.still + 1
    if upper.still > STILL then upper = nil end
  end
  if self.window then self.window:tick(upper) end
  local f = self.field
  local o = f.look or f.p
  local x, y = o.x, o.y
  self:walkRoutes()
  self:moveAll()
  if self.busy or f.look then
    local goes = o == (f.look or f.p) and o.walking
    f:hurry(goes and o.x - x or 0, goes and o.y - y or 0)
  end
  self:tickLooks()
  self:tickEffects()
  self:tickSlides()
  self:tickScript()
end

function E:pressed(a)
  local d = self.dialog
  if not d then return end
  local answer = d:pressed(a)
  if answer ~= nil then
    if self.asking then
      self:asked(answer)
    else
      self:go(answer)
    end
  end
end

function E:pointer(x, y)
  local d = self.dialog
  local answer = d and d:pointer(x, y)
  if answer ~= nil then
    if self.asking then
      self:asked(answer)
    else
      self:go(answer)
    end
  end
end

-- What the script asks for without waiting ------------------------------------
function E:trigger(k, rect) self.field.triggers[k] = rect end
function E:zone(z, group) self.field.groups[z] = group end
function E:place(slot, o)
  self.routes[slot], self.moves[slot] = nil, nil
  self.field:put(slot, o)
end

function E:remove(slot) self:place(slot, nil) end
function E:sprite(slot, n)
  local o = self.field.slots[slot]
  if o then self.field:put(slot, { sprite = n, x = o.x, y = o.y, dir = o.dir }) end
end

function E:face(slot, dir)
  if slot == 0 then
    -- 16 and more: poses of the tamer, sitting at a desk and the like; until he walks again
    self.field.dir = dir >= 16 and self.field:poses(dir) and dir or dir % 8
  elseif self.field.slots[slot] then
    Sprites.turn(self.field.slots[slot], dir)
  end
end

function E:show(slot, on)
  local o = who(self, slot)
  if o then o.hidden = not on end
end

function E:turning(slot, on)
  local o = who(self, slot)
  if o then o.fixed = not on end
end

function E:depth(slot, n)
  local o = who(self, slot)
  if o then o.depth = n end
end

function E:backdrop(r, g, b) self.field.back = { r, g, b } end
function E:emote(slot, n)
  local o = who(self, slot)
  if o then self.emotes[o] = { n = n, ticks = 0 } end
end

function E:route(slot, forever, steps)
  if who(self, slot) then self.routes[slot] = { forever = forever, steps = steps, at = 1 } end
end

function E:enter(slot, k, speed, straight)
  local t = self.field.triggers[k]
  if t then self:move(slot, (t.x1 + t.x2 + 1) * 4, (t.y1 + t.y2 + 1) * 4, speed, straight) end
end

function E:move(slot, x, y, speed, straight)
  self.routes[slot] = nil
  self:walk(slot, x, y, speed, straight)
end

function E:walk(slot, x, y, speed, straight)
  local o = who(self, slot)
  if not o then return end
  if o.behind then o.away = true end -- a follower on its own errand, until the scene is over: Field:gather
  if speed then
    self.moves[slot] = { who = o, x = x, y = y, speed = speed, straight = straight }
  else
    o.x, o.y = x, y
    self.moves[slot] = nil
  end
end

-- The player was put where it had left the place: the rectangle there must be left before it fires
function E:rest()
  local f = self.field
  f.inside = Walk.trigger(f.triggers, f.p.x, f.p.y)
end

function E:shift(slot, dx, dy, speed, straight)
  local o = who(self, slot)
  if o then self:move(slot, o.x + dx, o.y + dy, speed, straight) end
end

function E:follow(slot, to, speed)
  local o = who(self, to)
  if o then self:move(slot, o.x, o.y, speed) end
end

-- The view leaves the person it follows and becomes a point of its own.
local function point(f)
  local x, y = f:corner()
  f.look, f.glide = { x = x + SCREEN.w / 2, y = y + SCREEN.h / 2, free = true }, nil
end

-- What is left of the way gets shorter by the same amount each step, however the one it goes to moves (0x020C2440).
-- The game divides by the distance from the corner of the view instead of its centre, so it is slower than `speed`.
function E:glide(slot, speed)
  local f, o = self.field, who(self, slot)
  if not o then return end
  if not speed then return self:center(slot) end
  local x, y = f:corner()
  local far = math.max(1, math.floor(math.sqrt((o.x - x) ^ 2 + (o.y - y - SCREEN.h / 2) ^ 2)))
  self:center(slot)
  f.glide = { x = o.x - SCREEN.w / 2 - x, y = o.y - SCREEN.h / 2 - y }
  self.moves.camera = { rest = f.glide, dx = f.glide.x * speed / far, dy = f.glide.y * speed / far }
end

function E:camera(x, y, speed, relative)
  local f = self.field
  point(f)
  if relative then
    x, y = f.look.x + x, f.look.y + y
  end
  if speed then
    self.moves.camera = { who = f.look, x = x, y = y, speed = speed, straight = true }
  else
    f.look.x, f.look.y = x, y
  end
end

-- It no longer follows that person and stays where it is, also when it was still on its way there
function E:unfollow(slot)
  local f = self.field
  if (f.look or f.p) == who(self, slot) then
    self.moves.camera = nil
    point(f)
  end
end

-- It follows nobody, but a way it is on goes on (Super Xros Wars)
function E:hold()
  local f = self.field
  if not (f.look and f.look.free) and not self.moves.camera then point(f) end
end

function E:center(slot)
  self.moves.camera, self.field.glide, self.field.look = nil, nil, slot ~= 0 and who(self, slot) or nil
end

function E:music(n)
  self.field.tune = n
  Sound.music(n)
end

function E:sound(n) Sound.effect(n) end
function E:soundLeft(n) return Sound.left(n) end
function E:hush(n) Sound.stop(n) end
function E:save() return Saves.write(App.state, App.content) end
-- Lost Evolution: the story is over. Saves the game so that it goes on at home; `maps.ending` of the game says where.
-- In Super Xros Wars one is there already. The title screen follows in both.
function E:cleared()
  local st, home = App.state, App.content.game.maps.ending
  if not home then
    self.over = true
    return self:save()
  end
  local map, pos, behind = st.map, st.pos, st.behind
  st.map, st.pos, st.behind = home.home, { App.content.maps.arrival(home.home, home.trigger) }, nil
  Saves.write(st, App.content)
  st.map, st.pos, st.behind = map, pos, behind
end
-- colour: { r, g, b }, black without one. Coming back it keeps the one it went to. ticks: how long it takes, else
-- 10.
function E:fade(out, colour, ticks)
  if self.quiet then return end -- the player walks on into the next place, see Field:cross
  if out then self.shade = colour end
  self.darkTo, self.darkBy = out and 1 or 0, ticks and 1 / math.max(1, ticks)
  if ticks == 0 then self.dark = self.darkTo end
end

-- Lost Evolution: movements of a sprite beside standing and walking, at 100 and more of its pictures. It plays `times`
-- times and stays on the last picture, for ever without a number; nil ends it.
function E:pose(slot, anim, times)
  local o = who(self, slot)
  if o then o.pose = anim and { anim = 100 + anim, times = times, at = 0 } end
end

function E:posed(slot)
  local o = who(self, slot)
  local p, sp = o and o.pose, o and (o.sprite or self.field:heroSprite())
  local list = p and p.times and type(sp) == "table" and sp.anims[p.anim]
  if not list then return true end
  local all = 0
  for _, f in ipairs(list) do
    all = all + math.max(1, f.ticks)
  end
  return p.at >= all * p.times
end

function E:looks(slot)
  if slot == 0 then return self.field.dir end
  return self.field.slots[slot] and self.field.slots[slot].dir
end
function E:shadow(slot, on) -- with the shadow below, or without it
  local o = who(self, slot)
  if o then o.bare = not on or nil end
end
function E:toward(slot, dx, dy) self:face(slot, self.field.direction(dx, dy, true)) end
-- Another look for the player or somebody, nil: the usual one of the player
function E:look(slot, sprite, dir)
  if slot == 0 then
    self.field.p.look, self.field.p.pose = sprite, nil
    self:face(0, dir)
  elseif sprite then
    self:sprite(slot, sprite)
    self:face(slot, dir)
  end
end

function E:clear() -- everybody but the player leaves
  local slots = {}
  for slot in pairs(self.field.slots) do
    slots[#slots + 1] = slot
  end
  for _, slot in ipairs(slots) do
    self:remove(slot)
  end
end

-- Pictures of scenes: lights, explosions. key: any table that names it for the other calls. map: x, y on the map, else
-- on a DS screen.
function E:effect(key, id, x, y, map, ghost)
  local sprite = App.content.menuSprite and App.content.menuSprite(id)
  if not sprite then return end
  self:effectGone(key)
  self.effects[#self.effects + 1] =
    { key = key, id = id, sprite = sprite, x = x, y = y, map = map, ghost = ghost, anim = 0, ticks = 0 }
end

-- The pictures of this row of colours show others: `count` of them from `first` on, `by` further round (Lost Evolution)
function E:hue(row, first, count, by)
  for _, p in ipairs(self.effects) do
    if p.key.row == row then
      p.hue = ((p.hue or 0) + by) % count
      p.sprite = App.content.menuSprite(p.id, p.hue > 0 and ("%d,%d,%d,%d"):format(p.id, first, count, p.hue) or nil)
        or p.sprite
    end
  end
end

local function find(self, key)
  for i, p in ipairs(self.effects) do
    if p.key == key then return p, i end
  end
end

function E:effectGone(key)
  local _, i = find(self, key)
  if i then table.remove(self.effects, i) end
end

function E:effectAnim(key, anim, times)
  local p = find(self, key)
  if p then
    p.anim, p.times, p.ticks = anim, times, 0
  end
end

-- From where it is to x1, y1, drawn towards x0, y0 on the way as by a magnet (a Bézier curve, Dawn 0x0202BDEC, World DS
-- 0x020B0F24): a hop gets half as high.
function E:effectMove(key, ticks, x0, y0, x1, y1, fromHere, toHere)
  local p = find(self, key)
  if not p then return end
  if fromHere then
    x0, y0 = x0 + p.x, y0 + p.y
  end
  if toHere then
    x1, y1 = x1 + p.x, y1 + p.y
  end
  if ticks <= 0 then
    p.x, p.y, p.move = x1, y1, nil
    return
  end
  p.move = { from = { p.x, p.y }, by = { x0, y0 }, to = { x1, y1 }, ticks = ticks, at = 0 }
end

function E:effectHide(key, on)
  local p = find(self, key)
  if p then p.hidden = on end
end

function E:effectWith(key, slot) -- stays beside a person from now on; nil: no longer
  local p, o = find(self, key), slot and who(self, slot)
  if p then
    p.with, p.dx, p.dy = o and slot, o and p.x - o.x, o and p.y - o.y
  end
end

function E:effectGhost(key, on)
  local p = find(self, key)
  if p then p.ghost = on end
end

-- Has it played as often as it was told? One that plays for ever does not keep anybody waiting.
function E:effectOver(key)
  local p = find(self, key)
  local list = p and p.times and p.sprite.anims[p.anim]
  return not list or p.ticks >= math.max(1, p.times) * list.length
end

function E:glow(slot, by)
  local o = who(self, slot)
  if o then o.glow = by and { by = by, at = 0 } end
end

-- The tick of its animation that a picture shows; after the last time it stays on the last one.
function E.effectTick(p)
  local list = p.sprite.anims[p.anim]
  if not list or not p.times then return p.ticks end
  return math.min(p.ticks, math.max(1, p.times) * list.length - 1)
end

function E:ghost(slot, on)
  local o = who(self, slot)
  if o then o.ghost = on or nil end
end

function E:blend(from, by)
  self.alpha, self.alphaBy = from, by
end

function E:blending()
  return self.alphaBy
      and self.alphaBy ~= 0
      and math.ceil((self.alphaBy < 0 and self.alpha or 1 - self.alpha) / math.abs(self.alphaBy))
    or 0
end

function E:farm(kind)
  if App.state.farms and App.content.farm then Farm.add(App.state, App.content, kind) end
end

-- show: by a script that has asked whether to read the report
function E:farmDay(show)
  self.field:day()
  if show == nil or not App.farmReport then return end
  App.farmReport.unread = nil
  if show then Scenes.push(require("src.scenes.report").new(App.farmReport)) end
end
-- A quest of the unions begins, or without a number the one that is on is finished
function E:quest(n)
  if n then
    Union.of(App.content).begin(App.state, App.content, n)
  else
    Union.of(App.content).finish(App.state, App.content)
  end
end

function E:heal()
  St.rest(App.state.party)
  St.rest(App.state.reserve)
end

function E:armed() self.field.arrived = nil end

function E:rookies() St.rookies(App.state, App.content, App.content.game.maps.keeps) end
function E:join(species, level)
  self.joined = St.join(App.state, App.content, species, level)
  App.state.newest = self.joined
end
function E:alone()
  App.state.party, App.state.reserve = {}, {}
end

function E:befriend(n)
  local m = self.joined
  if m then m.loyalty = Num.clamp(m.loyalty + n, 0, 100) end
end

function E:item(id, _, n)
  for _ = 1, n or 1 do
    Items.add(App.state, App.content, id)
  end
end
function E:money(n) Items.pay(App.state, n) end
function E:points(n) Items.points(App.state, n) end
function E:promote()
  App.state.rank = math.min(5, (App.state.rank or 0) + 1)
  return App.state.rank
end

function E:scan(species, n) Evolve.addScan(App.state, App.content, species, n) end
function E:goods(kind, level)
  if not App.content.farm then return nil end
  Farm.gain(App.state, App.content, kind, level)
  return App.content.farm.goods[kind].name
end

function E:at(slot)
  local o = who(self, slot)
  if o then return o.x, o.y end
end

function E:count(what, of) return St.count(App.state, App.content, what, of) end
function E:followers() self.field:followers() end
function E:hero() return not self.scene end -- is slot 0 the player?
function E:lose(id) Items.lose(App.state, App.content, id) end
-- What only this game asks for: the functions of game.special
function E:own(what, ...) return require(App.content.game.special)[what](App.state, App.content, ...) end
function E:carries(id) return App.state.items[id] or 0 end
-- Dawn and Dusk play some scenes on the upper screen, with a picture and people of their own. Here they play in a
-- window at the top (src/ui/upperscene.lua) until they fade out. Told to such a scene: top(name, ...), the same names
-- as above.
-- n: number of a place, or a list of pictures of the size of a screen, from back to front (Lost Evolution)
-- slots: the numbers scripts know them by, for E:slide
function E:stage(n, slots)
  if type(n) == "table" then
    local layers = {}
    for i, k in ipairs(n) do
      layers[i] = App.content.maps.sheet(k)
      layers[i].name, layers[i].slot = "a", slots and slots[i]
    end
    n = { layers = layers, w = 256, h = 192, cycles = {} }
    if self.upper then
      self.upper.field.map, self.upper.still = require("src.ui.layers").prepare(n), 0
      return
    end
  end
  self.upper = setmetatable({
    moves = {},
    routes = {},
    emotes = {},
    effects = {},
    alpha = 1,
    dark = 1,
    darkTo = 1,
    busy = true,
    late = 0,
    talk = 100,
    scene = true,
  }, E)
  if type(n) == "table" then
    self.upper.dark, self.upper.darkTo, self.upper.still = self.dark, self.dark, 0
    self.upper.field = self.field:scene(n, self.upper)
  else
    self.upper.field = self.field:scene(App.content.maps.picture(n), self.upper)
  end
end

E.dim = E.fade -- on the upper screen, where fade ends the scene
-- A picture of the size of a screen over the map, nil takes it away
function E:sheet(layer, n)
  local list = self.field.sheets or {}
  self.field.sheets = list
  list[layer] = nil
  if n then
    local map = { layers = { App.content.maps.sheet(n) }, cycles = {} }
    list[layer] = require("src.ui.layers").prepare(map).layers[1]
    list[layer].map = map
  end
end

-- Moving colours of these pictures, by a number to end them with; c as in Maps.shift
function E:cycle(slot, c)
  local f = self.field
  f.cycles = f.cycles or {}
  f.cycles[slot] = c
end

-- Such a picture, or one of the upper screen, stands so many px further right and down; speed: px a tick on the way
-- there. Where one of the lower screen does, the words of the credits, both screens are shown side by side.
function E:slide(layer, x, y, speed)
  local f = self.field
  f.slides = f.slides or {}
  local s = f.slides[layer]
  if not (s and speed) then
    s = { x = x, y = y }
    f.slides[layer] = s
  end
  s.to = speed and { x, y, speed } or nil
  if not self.scene and not App.content.game.maps.single then f.pair = true end
end

function E:tickSlides()
  for _, s in pairs(self.field.slides or {}) do
    local to = s.to
    if to then
      s.x = s.x + math.max(-to[3], math.min(to[3], to[1] - s.x))
      s.y = s.y + math.max(-to[3], math.min(to[3], to[2] - s.y))
      if s.x == to[1] and s.y == to[2] then s.to = nil end
    end
  end
end

-- How much of a layer and of what lies behind it is seen, 0..1 each
function E:mix(layer, own, behind)
  local f = self.field
  f.mixes = f.mixes or {}
  f.mixes[layer] = { own, behind }
end

-- A part of such a picture on the map, from sx, sy to x, y, all in px; without a number it goes
function E:patch(layer, n, sx, sy, w, h, x, y)
  local f = self.field
  f.patches = f.patches or {}
  if not n then
    f.patches[layer] = nil
    return
  end
  local p = f.patches[layer]
  if not (p and p.n == n) then
    local map = { layers = { App.content.maps.sheet(n) }, cycles = {} }
    p = { n = n, layer = require("src.ui.layers").prepare(map).layers[1] }
    f.patches[layer] = p
  end
  p.part = love.graphics.newQuad(sx, sy, w, h, p.layer.w, p.layer.h)
  p.x, p.y = x, y
end

-- The same window with a picture of a DS screen (game.maps.panels: their names) instead of a map. Another one takes its
-- place at once.
function E:panel(n)
  local name = (App.content.game.maps.panels or {})[n]
  local p = name and App.content.battleParts and App.content.battleParts.panel(name)
  if not p then return end
  self.upper = setmetatable({
    moves = {},
    routes = {},
    emotes = {},
    effects = {},
    alpha = 1,
    dark = 0,
    darkTo = 0,
    busy = true,
    late = 0,
    talk = 100,
    scene = true,
    beside = true,
  }, E)
  local map = { layers = { { name = "a", w = p.w, h = p.h, rgba = p.rgba } }, w = 256, h = 192 }
  self.upper.field = self.field:scene(map, self.upper)
  self.window.scene = self.upper
  local x, _, wide = self.window:rect()
  self.field.beside = x + wide
end

-- The colours of the place ("back") or of everything on it ("people") go down to black, as the console does it: `step`
-- of 32 every `ticks` ticks. They stay so until another place comes.
function E:blacken(part, step, ticks)
  self.shades = self.shades or {}
  self.shades[part] = { step = step, ticks = ticks, at = 0 }
end

-- How much of the brightest colour is gone, 0..1
function E:shaded(part)
  local s = self.shades and self.shades[part]
  return s and math.min(1, math.floor(s.at / s.ticks) * s.step / 31) or 0
end

function E:top(name, ...)
  local u = self.upper
  if not u then return nil end
  if name == "fade" and (...) then
    self.upper = nil
    return
  end
  return u[name](u, ...)
end

return E
