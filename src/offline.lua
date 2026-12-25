-- What the original games give only over wireless can be had alone. Data: data/games/<id>/offline.lua, after the
-- offline mods of the Digital World Patcher. Each list there is a fix of its own (src/fixes.lua) under the same id. It
-- changes the tables of the loaded game, so nobody else has to know about it; off = as in the ROM.
--   routes = { { from, to, level, type, value, back = true }, ... }: World DS, a digivolution instead of the one `from`
--     has to the same form, else one more; back: `to` degenerates to `from`
--   gates = true: Dawn and Dusk, a form no longer asks to have befriended that very form before
--   wild: World DS { { areas = { ... }, species =, rate =, step = }, ... }: one more formation in the groups of these
--     areas whose greatest step is `step`; its rate is taken from the most frequent one.
--     Dawn and Dusk { { species =, from =, to = }, ... }: group `to` gets the entry that group `from` has for a
--     species, without its conditions, as those are flags of the other game's story
local Fixes = require("src.fixes")
local M = {}

local function copy(t)
  local out = {}
  for k, v in pairs(t) do
    out[k] = v
  end
  return out
end

-- Sets t[key], and keeps what was there for the way back
local function set(undo, t, key, value)
  undo[#undo + 1] = { t, key, t[key] }
  t[key] = value
end

local function routes(undo, content, list)
  for _, r in ipairs(list) do
    local from, to = content.species[r[1]], content.species[r[2]]
    local e, evo, at =
      { target = r[2], level = r[3], needs = { { type = r[4] or 0, value = r[5] or 0 } } }, copy(from.evolutions), nil
    for i, old in ipairs(evo) do
      if old.target == r[2] then at = i end
    end
    evo[at or #evo + 1] = e
    set(undo, from, "evolutions", evo)
    if r.back then set(undo, to, "degeneratesTo", r[1]) end
  end
end

-- needs without the one that asks for `id` itself; the same table when there is none
local function ungated(content, needs, id)
  local out
  for i, n in ipairs(needs) do
    if n.type == content.game.befriendedCondition and n.value == id then
      out = out or copy(needs)
      out[i] = { type = 0, value = 0 }
    end
  end
  return out or needs
end

local function gates(undo, content)
  for _, sp in pairs(content.species) do
    if sp.degenerateNeeds then
      set(undo, sp, "degenerateNeeds", ungated(content, sp.degenerateNeeds, sp.degeneratesTo))
    end
    local evo = {}
    for i, e in ipairs(sp.evolutions or {}) do
      evo[i] = copy(e)
      evo[i].needs = ungated(content, e.needs, e.target)
    end
    set(undo, sp, "evolutions", evo)
  end
end

function M.addFormations(undo, content, list)
  for _, r in ipairs(list) do
    local here = {}
    for _, a in ipairs(r.areas) do
      here[a] = true
    end
    for _, g in pairs(content.groups) do
      local most = 1
      for i, s in ipairs(g.slots) do
        if s.rate > g.slots[most].rate then most = i end
      end
      if here[g.area] and g.step[2] == r.step and #g.slots > 1 and g.slots[most].rate > r.rate then
        local slots = copy(g.slots)
        slots[most] = copy(slots[most])
        slots[most].rate = slots[most].rate - r.rate
        slots[#slots + 1] = { rate = r.rate, members = { r.species }, places = { 3 }, species = r.species }
        set(undo, g, "slots", slots)
      end
    end
  end
end

local function copyEntries(undo, content, list)
  for _, w in ipairs(list) do
    local to = content.groups[w.to]
    for _, p in ipairs(content.groups[w.from].pick) do
      if p.species == w.species then
        local pick = copy(to.pick)
        pick[#pick + 1] = copy(p)
        pick[#pick].when = nil
        set(undo, to, "pick", pick)
        break
      end
    end
  end
end

local function wild(undo, content, list)
  local add = list[1].areas and M.addFormations or copyEntries
  add(undo, content, list)
end

local PARTS = { gates = gates, routes = routes, wild = wild }

-- Makes the content what the settings say. Call it after loading a game and whenever one of them changes.
function M.apply(content)
  for i = #(content.offline or {}), 1, -1 do
    local u = content.offline[i]
    u[1][u[2]] = u[3]
  end
  content.offline = {}
  for id, data in pairs(content.game.offline or {}) do
    if Fixes.on(content.game, id) then PARTS[id](content.offline, content, data) end
  end
end

return M
