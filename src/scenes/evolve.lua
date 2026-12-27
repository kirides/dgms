-- One Digimon changes its form: the choices with their conditions, the change itself, and which trait to give up when
-- it has too many. The rules are in src/evolve.lua and, for what only a DigiLab can do, src/lab.lua.
-- A row is { label, o = what it becomes: { id, ok, needs, aptitude, ... }, verb, act = function() return ok, trait
-- without a place, changes end, back = true when it gets weaker, partner = the one that is used up }.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local App = require("src.app")
local Evolve = require("src.evolve")
local Lab = require("src.lab")
local Eggs = require("src.eggs")
local List = require("src.ui.list")
local Sound = require("src.sound")
local Film = require("src.rom.film")
local Quests = require("src.quests")
local Rules = require("data.rules")
local conditionText = require("src.ui.conditions")
local UNKNOWN = require("src.ui.digimonpage").UNKNOWN

local S = {}
S.__index = S
local GOLD, PALE = { 1, 0.9, 0.5 }, { 0.85, 0.92, 1 }
local CHANGE = 2.4 -- seconds the change takes
-- With a film (ticks, 0x020474E4 in World DS): the film alone, the old form as a white shape that gets its colours,
-- words that run through, old form and film turn white until the burst, the new form is white until that is over, then
-- gets its colours.
-- Ticks from the start: the shape comes, has its colours, the words come, all turns white, the burst; and after the
-- burst: the film is clear again, the new form gets and has its colours, the end. A game may have its own (films.times).
local TIMES = { shape = 60, shown = 122, words = 122, stand = 60, pale = 228, burst = 321 }
local CLEAR, SLIDE = 31, 23 -- the white goes; words come in and leave, in between they stay for `stand`
local FEET = 115 -- where a Digimon stands in the film, in its pixels
local STATS = {
  { "hp", "stat.hp" },
  { "sp", "stat.sp" },
  { "atk", "stat.atk" },
  { "def", "stat.def" },
  { "spirit", "stat.spirit" },
  { "spd", "stat.spd" },
}

-- lab: also DNA and armor digivolution. pick: { id, back } was chosen and confirmed elsewhere: the change starts at
-- once, and the scene ends after it
function S.new(m, lab, pick)
  local self = setmetatable({ m = m, lab = lab, list = List.new(nil, true), t = 0 }, S)
  self:refresh()
  if pick then
    for i, row in ipairs(self.list.rows) do
      if row.o and row.o.id == pick.id and (row.back or false) == (pick.back or false) then
        self.list.sel, self.sure, self.direct = i, true, true
        self:confirm()
        break
      end
    end
  end
  return self
end

function S:enter() Input.padVisible = false end

function S:refresh()
  local st, content, m, rows = App.state, App.content, self.m, {}
  local function part(title, list, verb, act, back)
    if #list > 0 then rows[#rows + 1] = { title = title } end
    for _, o in ipairs(list) do
      rows[#rows + 1] = {
        label = o.unknown and UNKNOWN or content.species[o.id].name,
        right = o.needs[1] and o.ok and T("digimon.ready") or nil,
        dim = not o.ok,
        o = o,
        verb = verb,
        back = back,
        act = function() return act(st, content, m, o.id) end,
      }
    end
  end
  if m.egg then
    local o = Eggs.ready(st, content, m)
    local home
    for _, f in ipairs(st.farm) do
      home = home or f == m
    end
    o.id, o.egg, o.ok = m.id, true, o.ok and home or false
    rows[1] = {
      label = T("evolve.hatch"),
      right = o.ok and T("digimon.ready") or nil,
      dim = not o.ok,
      o = o,
      verb = T("evolve.hatch"),
      act = function() return Eggs.hatch(st, content, m, love.math.random) end,
    }
    return self.list:set(rows)
  end
  part(T("route.digivolve"), Evolve.options(st, content, m), T("route.digivolve"), Evolve.digivolve)
  part(T("evolve.back"), Evolve.earlier(st, content, m), T("evolve.back"), Evolve.degenerate, true)
  if self.lab then
    part(T("evolve.armor"), Lab.armors(st, content, m), T("route.digivolve"), Lab.arm)
    part(T("evolve.disarm"), Lab.disarms(st, content, m), T("evolve.back"), Lab.disarm, true)
    local partners = Lab.partners(st, content, m)
    if #partners > 0 then rows[#rows + 1] = { title = T("evolve.dna") } end
    for _, p in ipairs(partners) do
      rows[#rows + 1] = {
        label = T("battle.namelevel", p.m.name, p.m.level),
        right = p.id and T("evolve.new") or nil,
        verb = T("evolve.join"),
        partner = p.m,
        o = {
          id = p.id or m.id,
          ok = true,
          needs = {},
          known = p.id and Evolve.known(st, p.id) or not p.id,
          stays = not p.id,
        },
        act = function()
          local id, changes = Lab.join(st, content, m, p.m, love.math.random)
          return id ~= nil, nil, changes
        end,
      }
    end
  end
  self.list.sel = 1
  self.list:set(rows)
end

function S:confirm()
  local row = self.list:current()
  if self.trait then -- a trait without a place: give one up, or this one
    if row.slot then Evolve.learn(App.content, self.m, self.trait, row.slot) end
    self.trait = nil
    self:refresh()
    return self:name()
  end
  if not row then return end
  if not row.o.ok then
    self.note = T("route.unmet")
    Sound.answer("no")
    return
  end
  if not self.sure then
    self.sure = true
    return
  end
  self.sure = nil
  local m, before = self.m, {}
  for _, s in ipairs(STATS) do
    before[s[1]] = m.stats[s[1]]
  end
  local had = {}
  for _, id in ipairs(m.traits or {}) do
    had[id] = true
  end
  local name, from, ok, left, changes = m.egg and m.name or App.content.species[m.id].name, m.id, row.act()
  if ok then
    self.change = {
      from = from,
      name = name,
      egg = row.o and row.o.egg,
      t = 0,
      before = before,
      left = left,
      changes = changes,
      partner = row.partner,
      down = row.back,
      gained = {},
    }
    for _, id in ipairs(m.traits or {}) do
      if not had[id] then table.insert(self.change.gained, App.content.traits[id].name) end
    end
    local films = App.content.film and App.content.game.films
    local film = films and App.content.film(films.stage[Quests.stage(App.content, m.id)] or 0)
    if film then
      self.change.film, self.change.before_tune = film, Sound.playing() or false
      local times = films.times or TIMES
      self.change.times = times
      self.change.length = (times.burst + (times.over or (film.count - film.round) * film.ticks + CLEAR)) / 60
      Sound.music((row.back or row.partner) and films.back or films.tune)
    elseif App.content.game.sounds.evolve then
      self.change.before_tune = Sound.playing() or false
      Sound.scene("evolve")
    elseif self.lab and App.content.game.lab then
      Sound.music(App.content.game.lab.change)
    end
  end
end

-- As in the originals a new form can get another name at once.
function S:name()
  require("src.scenes.naming").digimon(self.m, function()
    if self.direct then Scenes.pop() end
  end)
end

-- After the change: choose a trait if there is one too many.
function S:settle()
  local left, new = self.change.left, not self.change.egg and self.m.id ~= self.change.from
  if self.change.before_tune ~= nil then
    Sound.music(self.change.before_tune or nil)
  elseif self.lab and App.content.game.lab then
    Sound.music(App.content.game.lab.tune)
  end
  self.change = nil
  self:refresh()
  if not left then
    if new then return self:name() end
    return self.direct and Scenes.pop() or nil
  end
  local rows = { { title = T("evolve.forget") } }
  for i, id in ipairs(self.m.traits) do
    rows[#rows + 1] = { label = App.content.traits[id].name, slot = i, trait = id }
  end
  rows[#rows + 1] = { label = App.content.traits[left].name, right = T("evolve.trait"), trait = left }
  self.trait, self.list.sel = left, 2
  self.list:set(rows)
end

function S:quiet() return self.change ~= nil end
function S:pressed(a, isRepeat)
  if self.change then
    local c = self.change
    if a ~= "primary" or isRepeat then return end
    if c.t > (c.length or CHANGE) then
      self:settle()
    elseif c.film and c.t * 60 < c.times.pale then
      c.t, c.said = c.times.pale / 60, true
    end -- on to the burst
    return
  end
  if a == "up" or a == "down" then
    self.list:move(a == "up" and -1 or 1)
    self.sure, self.note = nil, nil
  elseif isRepeat then
    return
  elseif a == "primary" then
    self:confirm()
  elseif a == "secondary" or a == "menu" then
    if self.sure then
      self.sure = nil
    elseif not self.trait then
      Scenes.pop()
    end
  end
end

function S:pointer(x, y)
  if self.change then return self:pressed("primary") end
  local c = self.close
  if c and not self.trait and Layout.holds(c, x, y) then return Scenes.pop() end
  local o = self.ok
  if o and Layout.holds(o, x, y) then return self:confirm() end
  if self.list:click(x, y) ~= nil then
    self.sure, self.note = nil, nil
  end
end

function S:update(dt)
  self.t = self.t + dt
  local c = self.change
  if c then
    c.t = c.t + dt
    if c.film and not c.said and c.t * 60 >= c.times.shown then
      c.said = true
      Sound.effect(App.content.game.films.effect)
    end
    if c.film and not c.done and c.t > c.length then
      c.done = true
      Sound.effect(App.content.game.films.effect)
    end
  end
end

-- What stands over the film, in the words of the game where it has some of its own
local function says(what, name)
  local own = App.content.filmText and App.content.filmText(what, name)
  return own or T("evolve." .. (what == "hatching" and "born" or what), name)
end

-- The film of the original with the Digimon in front. Returns true until the change is over.
function S:drawFilm(x, y, w, h)
  local c, content, lg = self.change, App.content, love.graphics
  local film, ticks = c.film, c.t * 60
  local t = c.times
  local k, past = Film.at(film, ticks, t.burst)
  if c.shown ~= k then
    local data = love.image.newImageData(film.w, film.h, "rgba8", film.picture(k))
    if c.image then
      c.image:replacePixels(data)
    else
      c.image = lg.newImage(data)
      c.image:setFilter("nearest", "nearest")
    end
    c.shown = k
  end
  local s = w / film.w
  local fh = film.h * s
  local fy = y + math.floor((h - fh) / 2)
  View.scissor(x, y, w, h)
  lg.setColor(1, 1, 1)
  lg.draw(c.image, x, fy, 0, s, s)
  local new = ticks >= t.burst
  local white = new and 1 - (ticks - t.burst) / (t.clear or CLEAR) or (ticks - t.pale) / (t.burst - t.pale)
  white = Layout.clamp(white, 0, 1)
  lg.setColor(1, 1, 1, white)
  lg.rectangle("fill", x, fy, w, fh)
  local since = t.form and ticks - t.burst - t.form[1] or past
  local pale = new and Layout.clamp(1 - since / (t.form and t.form[2] - t.form[1] or CLEAR), 0, 1)
    or Layout.clamp(1 - (ticks - t.shape) / (t.shown - t.shape), white, 1)
  local egg = c.egg and not new and content.game.films.egg
  if egg and ticks >= t.shape then
    local function draw(alpha) G.fieldSprite(content.menuSprite(egg.sprite), 0, ticks, 0, 0, alpha) end
    lg.push()
    lg.translate(x + w / 2, fy + egg.y * s)
    lg.scale(s)
    draw(1)
    if pale > 0 then G.filled({ 1, 1, 1 }, function() draw(pale) end) end
    lg.pop()
  elseif ticks >= t.shape then
    G.figure(content, new and self.m.id or c.from, x + w / 2, fy + FEET * s, s, pale, y + 42)
  end
  if ticks >= t.words and ticks < t.words + 2 * SLIDE + t.stand then -- from the left to the right end, and out there
    local text, font = says(c.egg and "hatching" or c.down and "degenerated" or "digivolved", c.name), App.fonts.big
    local tw, at = font:getWidth(text), ticks - t.words
    local come, go = math.max(0, 1 - at / SLIDE), math.max(0, (at - SLIDE - t.stand) / SLIDE)
    local stand = w - 24 - tw
    lg.setColor(0.03, 0.05, 0.12, 0.7 * (1 - math.max(come, go)))
    lg.rectangle("fill", x, y + h - 44, w, 44)
    G.text(text, x + stand - (stand + tw) * come * come + (tw + 24) * go * go, y + h - 32, GOLD, font)
  end
  View.scissor()
  return c.t < c.length
end

-- What the words over the film stand on
local function band(x, y, w, h)
  local look = Skin.dress()
  if look then return look.panel(x, y, w, h, 0.85) end
  love.graphics.setColor(0.03, 0.05, 0.12, 0.7)
  love.graphics.rectangle("fill", x, y, w, h, 6, 6)
end

-- The old and the new form as white shapes in turn, faster and faster, then the new one appears.
function S:drawChange(x, y, w, h)
  local c, m, cx, feet = self.change, self.m, x + w / 2, y + h * 0.55
  local content, lg = App.content, love.graphics
  local names = content.species
  if c.film then
    local changing = self:drawFilm(x, y, w, h)
    if changing then return end
    band(x, y, w, 40)
  elseif c.t < CHANGE then
    local k = c.t / CHANGE
    local new = math.floor(10 * k * k * k * 2.2) % 2 == 1
    for i = 1, 3 do
      lg.setColor(0.4, 0.8, 1, 0.5 * (1 - (self.t * 0.8 + i / 3) % 1))
      lg.ellipse("line", cx, feet, 90 * ((self.t * 0.8 + i / 3) % 1), 26 * ((self.t * 0.8 + i / 3) % 1))
    end
    G.shape(content, new and m.id or c.from, cx, feet, 128, { 0.8 + 0.2 * k, 0.95, 1 })
    G.text(T(c.egg and "evolve.hatching" or "evolve.changing", c.name), x + 14, y + 12, GOLD, App.fonts.normal)
    return
  end
  if not c.film then
    G.digimon(content, m.id, cx, feet, 128)
    lg.setColor(1, 1, 1, math.max(0, 1 - (c.t - CHANGE) * 2))
    lg.rectangle("fill", x, y, w, h, 6, 6)
  end
  local new, stage = names[m.id].name, Quests.stage(content, m.id)
  if c.film and not c.changes and stage then -- the stage comes in from the right, the name from the left
    local k, font = math.max(0, 1 - (c.t - c.length) * 60 / SLIDE), App.fonts.big
    local name = says(c.egg and content.filmText and "born" or "newform", new)
    local stand = w - 14 - font:getWidth(name)
    View.scissor(x, y, w, h)
    local rank = content.game.ownStages and content.game.stages[stage] or T("stage." .. stage)
    G.text(says("stage", rank), x + 14 + w * k * k, y + 12, GOLD, font)
    G.text(name, x + stand - w * k * k, y + 12, GOLD, font)
    View.scissor()
  else
    G.text(
      c.changes and T("evolve.tookin", new, c.partner.name) or T("evolve.became", c.name, new),
      x + 14,
      y + 12,
      GOLD,
      App.fonts.big
    )
  end
  if c.film then band(x, y + h - 82, w, 82) end
  local stats = App.known(STATS)
  local cw = math.floor((w - 28) / #stats)
  for i, s in ipairs(stats) do
    local sx, old, now = x + 14 + (i - 1) * cw, c.before[s[1]], m.stats[s[1]]
    G.text(T(s[2]), sx, y + h - 72, GOLD, App.fonts.small)
    G.text(old .. " > " .. now, sx, y + h - 58, now >= old and { 0.6, 1, 0.7 } or { 1, 0.7, 0.6 }, App.fonts.small)
  end
  local text = T("evolve.level", m.level, m.aptitude or 99)
  for _, r in ipairs(c.changes or {}) do
    if type(r.what) == "number" and r.by ~= 0 then
      text = text .. "   " .. T("evolve.resistance", content.game.elements[r.what], r.by)
    end
  end
  if c.changes and #c.changes == 0 then text = text .. "   " .. T("evolve.nochange") end
  if c.gained and #c.gained > 0 then text = text .. "   " .. T("evolve.gained", table.concat(c.gained, ", ")) end
  G.text(text, x + 14, y + h - 38, PALE, App.fonts.small)
  G.text(Skin.keys("primary", "continue"), x + 14, y + h - 20, PALE, App.fonts.small)
end

function S:drawForm(row, x, y, w)
  local st, content, small = App.state, App.content, App.fonts.small
  local o = row.o
  local id = o.id
  local known = not o.unknown and (Evolve.known(st, id) or row.back or o.open or o.stays or o.egg)
  local kinds = o.egg and content.game.eggs.conditions
  if known then
    G.digimon(content, id, x + 60, y + 100, 96)
  else
    G.shape(content, id, x + 60, y + 100, 96, Skin.colours.form)
  end
  local name, font = Layout.fit(
    o.egg and self.m.name or o.unknown and UNKNOWN or row.partner and not known and "?" or content.species[id].name,
    w - 116,
    App.fonts.big,
    App.fonts.talk,
    App.fonts.normal,
    App.fonts.small
  )
  G.text(name, x + 124, y + 4, nil, font)
  local yy = y + 32
  if o.unknown then
    G.text(T("route.hidden"), x + 116, y + 44, PALE, small)
  elseif o.needs[1] then
    for _, n in ipairs(o.needs) do
      local text = conditionText(n, kinds)
      if n.have and not n.ok then
        local c = (kinds or content.game.conditions)[n.type]
        text = T("route.now", text, n.have .. (c and c.text and c.text:find("%%%%") and "%" or ""))
      end
      local color = n.ok and { 0.85, 1, 0.5 } or { 1, 0.85, 0.75 }
      love.graphics.setColor(color)
      love.graphics.circle(n.ok and "fill" or "line", x + 128, yy + 7, 3.5)
      local _, lines = small:getWrap(text, w - 140)
      for _, l in ipairs(lines) do
        G.text(l, x + 138, yy, color, small)
        yy = yy + 14
      end
    end
  end
  if o.aptitude then
    G.text(T("evolve.limit", o.aptitude), x + 124, yy, PALE, small)
    yy = yy + 14
  end
  if o.item then
    G.text(T("evolve.with"), x + 124, yy + 2, PALE, small)
    yy = yy + require("src.ui.icons").line(o.item, x + 128 + small:getWidth(T("evolve.with")), yy, PALE)
  end
  local base = content.species[id].base
  if o.egg then
    yy = math.max(yy + 6, y + 108)
    local of = self.m.egg.of
    local from = of and T("evolve.from", content.species[of[1]].name, content.species[of[2]].name) .. " " or ""
    local text = from .. T("evolve.egg", self.m.egg.size / 10)
    for _, l in ipairs(select(2, small:getWrap(text, w))) do
      G.text(l, x, yy, PALE, small)
      yy = yy + 14
    end
  elseif row.partner then
    yy = math.max(yy + 6, y + 108)
    local text = T("evolve.usedup", row.partner.name)
      .. " "
      .. (o.stays and T("evolve.stays") or T("evolve.joined", base.level))
    for _, l in ipairs(select(2, small:getWrap(text, w))) do
      G.text(l, x, yy, PALE, small)
      yy = yy + 14
    end
  elseif base and base.level then
    yy = math.max(yy + 6, y + 108)
    local gear = not content.game.evolve.keepsGear and self.m.equip and next(self.m.equip)
    local text = T(gear and "evolve.againgear" or "evolve.again", base.level)
      .. (row.back and " " .. T("evolve.weaker") or "")
    local _, lines = small:getWrap(text, w)
    for _, l in ipairs(lines) do
      G.text(l, x, yy, PALE, small)
      yy = yy + 14
    end
  end
end

function S:draw()
  local small, lg, content, m = App.fonts.small, love.graphics, App.content, self.m
  if self.change then
    Skin.background(self.t)
    return self:drawChange(16, 16, View.w - 32, View.h - 32)
  end
  local hint = self.sure and T("evolve.really") .. "\n" .. Skin.keys("primary", "yes", "secondary", "no")
    or T("evolve.which") .. "\n" .. Skin.keys("primary", "choose", "secondary", "back")
  local px, py, pw, ph, back = Skin.page(T("menu.digimon"), hint, self.note, T("page.digivolution"), self.t)
  local x, y, w, h = px - 10, py - 8, pw + 20, ph + 40
  self.close = back

  G.digimon(content, m.id, x + 40, y + 66, 56)
  G.text(m.egg and m.name or content.species[m.id].name, x + 80, y + 12, nil, App.fonts.big)
  G.text(
    App.has("stress") and T("evolve.info", m.level, m.aptitude or 99, m.stress or 0, m.loyalty or Rules.loyalty)
      or T("evolve.infoshort", m.level, m.aptitude or 99, m.loyalty or Rules.loyalty),
    x + 80,
    y + 38,
    PALE,
    small
  )
  local names = {}
  for _, id in ipairs(m.traits or {}) do
    names[#names + 1] = content.traits and content.traits[id].name
  end
  if #names > 0 then G.text(T("evolve.traits", table.concat(names, ", ")), x + 80, y + 53, PALE, small) end

  local of = not m.egg and m.parents
  if of and of[1] and of[2] then
    local function with(id, a, b)
      return content.species[id].name
        .. (a and b and " (" .. content.species[a].name .. ", " .. content.species[b].name .. ")" or "")
    end
    G.text(T("evolve.parents", with(of[1], of[3], of[4]), with(of[2], of[5], of[6])), x + 80, y + 66, PALE, small)
  end

  local lw = math.min(190, math.floor(w * 0.36))
  self.list:draw(x + 10, y + 80, lw, h - 112, true)
  Skin.card("green", x + lw + 18, y + 80, w - lw - 28, h - 112)
  local row, dx = self.list:current(), x + lw + 27
  local dw = x + w - dx - 18
  self.ok = nil
  if not row then
    G.text(T("evolve.none"), x + lw + 27, y + 88, nil, App.fonts.normal)
  elseif row.trait then
    local t = content.traits[row.trait]
    G.text(t.name, dx, y + 86, nil, App.fonts.big)
    lg.setFont(small)
    lg.setColor(PALE)
    lg.printf(t.text or "", dx, y + 112, dw)
    self.ok = { dx, y + h - 60, 130, 24, T("evolve.forgetthis") }
  else
    self:drawForm(row, dx, y + 86, dw)
    if row.o.ok then self.ok = { dx, y + h - 60, 130, 24, self.sure and T("really") or row.verb } end
  end
  if self.ok then
    local o = self.ok
    Skin.button(o[5], o[1], o[2], o[3], self.sure)
  end
end

return S
