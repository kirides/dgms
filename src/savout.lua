-- Writes a save for the original games, which a flash card or an emulator (melonDS, DeSmuME) loads: the other way round
-- than src/sav.lua, with the same layouts. No LÖVE here.
--   write(state, content, rng) -> the bytes of the chip, { sentences about what the original has no place for }
-- state: as St.load gives it; it is not changed. rng(n): 1 to n, for the number of the player.
local T = require("src.lang").text
local Lang = require("src.lang")
local Rules = require("data.rules")
local NONE, NOBODY = 0xFFFF, 0xFFFFFFFF
local CHIP = 0x10000
local TILE, POINT = 8, 65536 -- pixels of a tile; positions of the view and the trail are 16.16

local function copy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do
    out[k] = copy(v)
  end
  return out
end
local function sorted(t)
  local out = {}
  for k in pairs(t) do
    out[#out + 1] = k
  end
  table.sort(out)
  return out
end
local function few(t) return table.concat(t, ", ", 1, math.min(#t, 6)) .. (#t > 6 and ", ..." or "") end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- A block of n zero bytes: put(at, value, bytes), str(at, bytes), text() -> all of it
local function block(n)
  local b, B = {}, {}
  for i = 1, n do
    b[i] = 0
  end
  function B.put(at, v, size)
    v = math.floor(v) % 256 ^ size
    for i = 1, size do
      b[at + i] = v % 256
      v = math.floor(v / 256)
    end
  end
  function B.str(at, s)
    for i = 1, #s do
      b[at + i] = s:byte(i)
    end
  end
  function B.text()
    local out = {}
    for i = 1, n, 4096 do
      out[#out + 1] = string.char(unpack(b, i, math.min(n, i + 4095)))
    end
    return table.concat(out)
  end
  return B
end

-- The letters of a text as the game counts them, at most `most`; and whether something of it was lost
local function encode(charset, text, most)
  local code, out, lost = {}, {}, false
  for c, letter in pairs(charset) do
    if not code[letter] or c < code[letter] then code[letter] = c end
  end
  for letter in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if #out == most then return out, true end
    if not code[letter] then lost = true end
    out[#out + 1] = code[letter] or code["?"]
  end
  return out, lost
end

-- The place as it looks right after the player came in: its script is played up to where the player can walk. A scene
-- that waits for the
-- player ends it earlier. Returns { picture, people = { [slot] = object }, rects = { [k] = rectangle }, zones = {
-- [zone] = group } }.
local function scene(state, content)
  local s = { people = {}, rects = {}, zones = {} }
  local own, host = copy(state), {}
  own.vars[4] = -1 -- a saved game continues, as in src/scenes/field.lua
  local function change(slot, k, v)
    if s.people[slot] then s.people[slot][k] = v end
  end
  function host.picture(_, n) s.picture = n end
  function host.trigger(_, k, r) s.rects[k] = r end
  host.spot = host.trigger
  function host.zone(_, z, group) s.zones[z] = group end
  function host.place(_, slot, o) s.people[slot] = o end
  function host.remove(_, slot) s.people[slot] = nil end
  function host.sprite(_, slot, n) change(slot, "sprite", n) end
  function host.face(_, slot, dir) change(slot, "dir", dir) end
  function host.show(_, slot, on) change(slot, "hidden", not on) end
  function host.turning(_, slot, on) change(slot, "fixed", not on) end
  function host.depth(_, slot, n) change(slot, "depth", n) end
  function host.move(_, slot, x, y)
    change(slot, "x", x)
    change(slot, "y", y)
  end
  function host.at(_, slot)
    local o = slot == 0 and { x = state.pos[1], y = state.pos[2] } or s.people[slot]
    if o then return o.x, o.y end
  end
  function host.hero() return true end
  local run = content.maps.script and content.maps.script(state.map, own, host)
  for _ = 1, run and 100 or 0 do
    local q = run:resume()
    if q.type ~= "wait" and q.type ~= "arrive" then break end
  end
  s.picture = s.picture or content.maps.info(state.map).picture
  return s
end

-- The people of the place, the way the team came, what the console shows of the picture, the wild groups and the
-- rectangles that do something.
local function writeScene(B, at, state, content)
  local A, s = at.scene, scene(state, content)
  local size, px, py = content.maps.sizes(s.picture), state.pos[1], state.pos[2]
  B.str(at.pos, ("\255"):rep(96 * 48))
  local function person(slot, sprite, x, y, dir, bits, moves, palette, depth)
    if slot < 0 or slot > 47 then return end
    local p = at.pos + 96 * slot
    B.str(p, ("\0"):rep(96))
    for i, v in ipairs({ x, y, sprite, A.still }) do
      B.put(p + 2 * i - 2, v, 2)
    end
    B.put(p + 8, slot, 4)
    B.put(p + 0xC, bits, 4)
    for i, v in ipairs({ dir, size.over, depth or 0x40, palette }) do
      B.put(p + 0xE + 2 * i, v, 2)
    end
    B.str(p + 0x18, A.body)
    B.put(p + 0x1C, moves, 4)
  end
  person(0, require("src.state").hero(state, content) or 0, px, py, 7, 0x2113, 1, 0)

  -- The trail behind the player, the newest step first; each of the team is so many steps behind.
  local trail, x, y, step = {}, px, py, 0
  local near = { px, py - 1 } -- never in front of the player on one spot
  local places = state.behind or { near, near, near }
  for i = 1, 3 do
    local to, m = places[i] or { x, y }, state.party[i]
    if m and (places[i] or not state.behind) then
      person(i, content.species[m.id].walker or 0, to[1], to[2], 7, ({ 0x521, 0x531, 0x2541 })[i], 2, i)
    end
    local n = A.behind[i] - step
    for k = 1, n do
      trail[step + k] = { x + (to[1] - x) * k / n, y + (to[2] - y) * k / n }
    end
    x, y, step = to[1], to[2], A.behind[i]
  end
  for i = 0, 79 do
    local to = trail[i + 1] or { x, y }
    B.put(A.trail + 4 * i, to[1] * POINT, 4)
    B.put(A.trail + 0x140 + 4 * i, to[2] * POINT, 4)
    B.put(A.trail + 0x280 + 2 * i, 7, 2)
  end
  for i, v in ipairs({ A.behind[1], A.behind[2], A.behind[3], 10, 7 }) do
    B.put(A.trail + 0x31E + 2 * i, v, 2)
  end

  for slot, o in pairs(s.people) do
    if slot > 3 then
      person(
        slot,
        o.sprite,
        o.x,
        o.y,
        o.dir,
        1 + o.bits - o.bits % 2 + (o.hidden and 0x1000 or 0) + (o.fixed and 0x4000 or 0),
        0,
        o.palette,
        o.depth and 64 - 4 * o.depth
      )
    end
  end

  local V, w, h = A.view, size[1] and size[1][1] or 256, size[1] and size[1][2] or 192
  local cx, cy = clamp(px - 128, 0, math.max(0, w - 256)), clamp(py - 96, 0, math.max(0, h - 192))
  B.put(V, s.picture, 4)
  B.put(V + 4, cx * POINT, 4)
  B.put(V + 8, cy * POINT, 4)
  B.put(V + 0xC, w / TILE, 2)
  B.put(V + 0xE, h / TILE, 2)
  B.put(V + 0x10, cx * POINT, 4)
  B.put(V + 0x14, cy * POINT, 4)
  for i = 1, 3 do
    local l = size[i]
    B.put(V + 0x14 + 4 * i, (l and cx or -256) * POINT, 4)
    B.put(V + 0x20 + 4 * i, (l and cy or -192) * POINT, 4)
    B.put(V + 0x2E + 2 * i, l and l[1] / TILE or 0, 2)
    B.put(V + 0x34 + 2 * i, l and l[2] / TILE or 0, 2)
  end
  for z = 0, A.zones - 1 do
    B.put(V + 0x50 + 2 * z, s.zones[z] or NONE, 2)
  end
  for k = 0, 31 do
    local r = s.rects[k]
    for i, v in ipairs(r and { r.x1, r.y1, r.x2, r.y2, r.bits } or { NONE, NONE, NONE, NONE, NONE }) do
      B.put(A.rects + 10 * k + 2 * i - 2, v, 2)
    end
  end
end

return function(state, content, rng)
  local St, Quests = require("src.state"), require("src.quests")
  local game, at = content.game, content.game.save
  assert(at, T("sav.out.game"))
  if not (state.map and state.pos and content.maps and content.maps.info(state.map)) then
    error(T("sav.out.place"), 0)
  end
  state = copy(state)
  rng = rng or love and love.math and love.math.random or math.random
  local B, left = block(at.size), {}
  local put = B.put

  -- Texts, and which had to be changed for it
  local changed = {}
  local function name(p, text, most, ending)
    local codes, lost = encode(game.charset, text, most)
    if lost then changed[#changed + 1] = text end
    codes[#codes + 1] = ending
    for i, c in ipairs(codes) do
      put(p + 2 * i - 2, c, 2)
    end
    put(p + 2 * #codes, NONE, 2)
    return codes
  end
  -- Every Digimon, thing, good and farm gets a number of its own, counted on from that of the player.
  local tamer = rng(0x0FFFFFFF)
  local last = tamer
  local function number()
    last = last + 1
    return last
  end

  if at.mark then B.str(0x10, at.mark) end
  for o, v in pairs(at.new or {}) do
    put(o, v, 4)
  end
  put(at.counter, 1, 4)
  put(at.tamer, tamer, 4)
  local called = name(at.name, state.name or T("tamer"), Rules.names.player)
  put(at.money, state.money or 0, 4)
  put(at.points, state.points or 0, 4)
  put(at.rank, state.rank or 0, 1)
  if at.food then put(at.food, state.food or 0, 4) end
  put(at.time, math.min(state.time or 0, 359999) * 64, 4)
  put(at.dayTime, state.dayTime or 0, 4)
  put(at.farmDays, (state.farmDays or 0) + 1, 2)
  if at.matches then put(at.matches, state.matches or 0, 2) end
  if at.quest then put(at.quest, state.vars.quest or -1, 2) end
  Quests.met(state, content) -- sets the flags of those met
  local best = Quests.best(state)
  put(at.best, best.level, 2)
  put(at.best + 2, best.owned, 2)

  for kind, e in pairs(at.eggs and state.eggs or {}) do
    local p, bits = at.eggs + 8 * kind, 0
    for k, h in ipairs(content.eggs.kinds[kind].into) do
      if e.forms[h.id] then bits = bits + 2 ^ (k - 1) end
    end
    put(p, bits, 1)
    put(p + 1, e.count, 1)
    put(p + 2, e.of and e.of[1] or 0, 2)
    put(p + 4, e.of and e.of[2] or 0, 2)
    put(p + 6, e.size, 2)
  end

  -- Story flags, and those for the species one had
  local flags = {}
  for f, on in pairs(state.flags) do
    if on then flags[f] = true end
  end
  for id, on in pairs(state.owned or {}) do
    if on then flags[at.owned + id] = true end
  end
  if game.writer then flags[game.writer.flag] = game.writer.set or nil end -- which of two games it is for
  for i = 0, math.ceil(at.flags.count / 8) - 1 do
    local v = 0
    for b = 0, 7 do
      if flags[8 * i + b] and 8 * i + b < at.flags.count then v = v + 2 ^ b end
    end
    put(at.flags.at + i, v, 1)
  end
  for id = 0, math.min(content.count, at.scan.count) - 1 do -- met, defeated, scanned
    local scan = clamp(state.scan[id] or 0, 0, 1023)
    put(at.scan.at + 4 * id, (at.met and flags[at.met + id] or scan > 0) and scan * 2 ^ 20 + 1 or 0, 4)
  end
  left[#left + 1] = T("sav.out.counts")

  -- Digimon. Their numbers first: the farms and what they wear name them.
  local D, all, ids, homeless = at.mons, {}, {}, {}
  for _, l in ipairs({ state.party, state.reserve, state.farm }) do
    for _, m in ipairs(l) do
      all[#all + 1] = m
    end
  end
  for i = 0, D.count - 1 do
    put(D.at + D.size * i + 4, NOBODY, 4)
  end
  for i = 1, math.min(#all, D.count) do
    local m = all[i]
    local p, sp = D.at + D.size * (i - 1), content.species[m.id]
    local base, id = sp.base, number()
    ids[m] = id
    put(p, id, 4)
    put(p + 4, m.id, 4)
    name(p + 8, m.nick or Lang.original(sp, "name"):sub(1, Rules.names.digimon), Rules.names.digimon)
    put(p + 0x18, NONE, 2)
    put(p + 0x1A, base.race, 1)
    put(p + 0x1B, base.growth, 1)
    put(p + 0x1C, base.statType, 1)
    put(p + D.personality, m.personality or 0, 1)
    put(p + 0x1E, m.egg and 0 or Quests.stage(content, m.id), 1)
    for k = 0, 3 do
      put(p + D.traits + 2 * k, m.traits and m.traits[k + 1] or NONE, 2)
    end
    put(p + 0x2C, m.id, 4)
    for k = 1, 3 do
      put(p + 0x2C + 4 * k, NOBODY, 4)
    end
    local stats = St.baseStats(content, m)
    for k, o in pairs(D.stats) do
      put(p + o, stats[k], k == "hp" and 4 or 2)
    end
    put(p + D.hp, clamp(m.hp or stats.hp, 0, stats.hp), 4)
    put(p + D.sp, clamp(m.sp or stats.sp, 0, stats.sp), 2)
    put(p + 0x50, base.eva or 0, 2)
    put(p + D.aptitude, m.aptitude or base.aptitude, 2)
    -- Four skills, then those of the things it wears, and the numbers of these things
    for k = 0, 0x1A, 2 do
      put(p + 0x54 + k, NONE, 2)
    end
    for k = 1, 4 do
      local own = m.moves and m.moves[k] or not m.moves and base.skills[k] and base.skills[k].id
      if own then put(p + 0x52 + 2 * k, own, 2) end
    end
    local taught = 0
    for _, what in ipairs({ "weapon", "armor", "ring" }) do
      local it = m.equip and content.items[m.equip[what]]
      if it and it.skill then
        put(p + 0x5C + 2 * taught, it.skill, 2)
        put(p + 0x6A + 2 * taught, it.id, 2)
        taught = taught + 1
      end
    end
    put(p + D.loyalty, m.loyalty or Rules.loyalty, 2)
    if D.stress then put(p + D.stress, m.stress or 0, 2) end
    put(p + D.level, m.level, 2)
    for k, v in pairs(m.raceExp or {}) do
      put(p + D.raceExp + 4 * k, v, 4)
    end
    put(p + D.left, math.max(0, Rules.expPerLevel(m.level, sp, content.growth) - (m.exp or 0)), 4)
    for k, v in pairs(D.gained and m.gained or {}) do
      put(p + D.gained + 2 * k, v, 2)
    end
    -- The forms it had, one for each step, and those of the later steps it does not know yet
    local later, was = 0, { [m.id] = true }
    for k = (m.sees or 4) + 1, 4 do
      later = later + 2 ^ k
    end
    put(p + D.unseen, later, 4)
    put(p + D.highest, m.highest or Quests.stage(content, m.id), 1)
    for k = 0, 4 do
      local f = m.forms and m.forms[k]
      put(p + D.forms + 4 * k, f or NOBODY, 4)
      if f then was[f] = true end
    end
    local bits = {}
    for f in pairs(was) do
      local o = math.floor(f / 8)
      bits[o] = (bits[o] or 0) + 2 ^ (f % 8)
    end
    for o, v in pairs(bits) do
      put(p + at.seen + o, v, 1)
    end
    for e = 1, game.elements and #game.elements or 7 do
      put(
        p + D.resist + 2 * (e - 1),
        (base.resist and base.resist[e] or 500) + (m.resistOwn and m.resistOwn[e] or 0),
        2
      )
    end
    local trained = m.trained == true and 1 or m.trained or 0
    put(
      p + D.farm,
      (m.news and m.news.intro and 2 or 0)
        + (m.talked and 0x400 or 0)
        + (not D.trainings and trained > 0 and 0x800 or 0)
        + 0x4000 * clamp(m.alone or 0, 0, 3),
      4
    )
    if D.trainings then put(p + D.trainings, trained, 2) end
    for k = 0, at.fresh.count - 1 do
      B.str(p + at.fresh.at + at.fresh.size * k, at.fresh.bytes)
    end
    if D.parents then
      for k = 1, 6 do
        local of = m.parents and m.parents[k]
        if of then put(p + D.parents + 8 * (k - 1), of, 2) end
      end
    end
    if at.tamerName then
      for k = 1, #called + 1 do
        put(p + at.tamerName + k - 1, called[k] or 255, 1)
      end
    end
    if m.egg then
      put(p + D.kind, D.egg, 2)
      put(p + D.eggKind, m.id, 1)
      put(p + D.eggSize, m.egg.size, 2)
    end
    if m.favor and at.favor then put(at.favor, id, 4) end
    if m.wants and m.wants[1] then left[#left + 1] = T("sav.out.wants", m.name or sp.name) end
  end
  for _, m in ipairs(state.party) do
    put(at.team + 4 * (m.place - 1), ids[m] or 0, 4)
  end
  for i, m in ipairs(state.reserve) do
    if i <= Rules.partySize.reserve then put(at.team + 4 * (4 + i), ids[m] or 0, 4) end
  end

  -- Bag: a line for each piece to wear, one for each kind to use, a number for each important thing
  local wearers, room = {}, {}
  for _, m in ipairs(all) do
    for _, id in pairs(m.equip or {}) do
      wearers[id] = wearers[id] or {}
      table.insert(wearers[id], ids[m])
    end
  end
  local function missing(id) room[#room + 1] = content.items[id] and content.items[id].name or "?" end
  local filled = {}
  for i, g in ipairs(at.gear) do
    filled[i] = 0
    for k = 0, g[2] - 1 do
      put(g[1] + 12 * k + 4, NONE, 2)
    end
  end
  for k = 0, at.use[2] - 1 do
    put(at.use[1] + 8 * k + 4, NONE, 2)
  end
  for k = 0, at.keys[2] - 1 do
    put(at.keys[1] + 2 * k, NONE, 2)
  end
  local use, keys = 0, 0
  for _, id in ipairs(sorted(state.items)) do
    local n, it = state.items[id], content.items[id]
    if not it or n <= 0 then -- nothing
    elseif it.category == "use" then
      if use < at.use[2] then
        local p = at.use[1] + 8 * use
        put(p, number(), 4)
        put(p + 4, id, 2)
        put(p + 6, math.min(n, Rules.carry.each), 2)
        use = use + 1
      else
        missing(id)
      end
    elseif it.category == "key" then
      if keys < at.keys[2] then
        put(at.keys[1] + 2 * keys, id, 2)
        keys = keys + 1
      else
        missing(id)
      end
    else
      for i, g in ipairs(at.gear) do
        if not g[3] or g[3] == it.category then
          for k = 1, math.max(n, #(wearers[id] or {})) do
            if filled[i] >= g[2] then
              missing(id)
              break
            end
            local p = g[1] + 12 * filled[i]
            put(p, number(), 4)
            put(p + 4, id, 2)
            put(p + 8, wearers[id] and wearers[id][k] or 0, 4)
            filled[i] = filled[i] + 1
          end
        end
      end
    end
  end

  -- Farms, who lives there and what stands there
  local F, farms, lives = at.farms, {}, {}
  if at.shown then
    for i = 0, F.count - 1 do
      put(at.shown + i, state.farms[i + 1] and i or -1, 1)
    end
  end
  for i = 1, math.min(#state.farms, F.count) do
    local f, p = state.farms[i], F.at + F.size * (i - 1)
    local t = content.farm and content.farm.types[f.type]
    farms[i], lives[i] = number(), 0
    put(p, farms[i], 4)
    put(p + 4, tamer, 4)
    local own = f.name or t and t.name and Lang.original(t, "name") or ""
    if F.island then -- the game adds the letter "Is." to each name
      local before, after = T("farm.island", "\1"):match("^(.-)\1(.*)$")
      if #own > #before + #after and own:sub(1, #before) == before and own:sub(#own - #after + 1) == after then
        own = own:sub(#before + 1, #own - #after)
      end
    end
    name(p + F.name, own, F.island and 8 or 9, F.island)
    for k, o in pairs(F.bytes) do
      put(p + o, f[k] or 0, 1)
    end
    if F.terrains then
      for key, o in pairs({ terrains = F.terrains, tunes = F.tunes }) do
        local v = 0
        for b in pairs(f[key] or {}) do
          v = v + 2 ^ b
        end
        put(p + o, v, 4)
      end
    end
  end
  local function settle(m, i)
    if not farms[i] or lives[i] >= 8 then return false end
    put(F.at + F.size * (i - 1) + F.monIds + 4 * lives[i], ids[m], 4)
    lives[i] = lives[i] + 1
    return true
  end
  for _, m in ipairs(state.farm) do
    if ids[m] and not settle(m, m.farm) then homeless[#homeless + 1] = m end
  end
  for _, m in ipairs(homeless) do
    for i = 1, #farms do
      if settle(m, i) then break end
    end
  end
  for i, g in ipairs(state.goods or {}) do
    if i > at.goods.count then
      room[#room + 1] = content.farm.goods[g.kind].name or "?"
    else
      local p, id, spot = at.goods.at + at.goods.size * (i - 1), number(), farms[g.farm] and g.place
      put(p, id, 4)
      put(p + 4, g.kind * at.goods.levels + g.level - 1, 2)
      if at.goods.levels > 1 then
        put(p + 8, spot and farms[g.farm] or 0, 4)
        put(p + 0xC, spot and spot - 1 or -1, 1)
        put(p + 0xD, g.level, 1)
        put(p + 0xE, math.min(g.age or 0, 255), 1)
        put(p + 0xF, g.left or 0, 1)
      end
      if spot then put(F.at + F.size * (g.farm - 1) + F.goodsIds + 4 * (spot - 1), id, 4) end
    end
  end

  put(at.map, state.map + (at.firstMap or 0), 2)
  writeScene(B, at, state, content)
  put(at.ids, last, 4)

  if #room > 0 then left[#left + 1] = T("sav.out.room", few(room)) end
  if #changed > 0 then left[#left + 1] = T("sav.out.names", few(changed)) end
  local s = B.text()
  s = require("src.sav").md5(s) .. s:sub(17)
  local out = ""
  for _, from in ipairs(at.copies) do
    out = out .. ("\255"):rep(from - #out) .. s
  end -- twice, as the games do it
  return out .. ("\255"):rep(CHIP - #out), left
end
