-- Wild battles of Dawn, Dusk and Lost Evolution. Their groups do not list whole formations; each battle is put together
-- from single species (Dawn: arm9 0x02054304). A group is { step, pick = { { species, percent, when = {...}, loot = {
-- list, rare } }, ... } }. rng(n) returns 1..n, as in the other rules.
local M = {}
local KINDS, PLACES = 3, 5 -- different species in one battle; places on the enemies' side
M.maxData, M.maxWidth = 0x46000, 1440 -- the picture data that fits into the original's memory, and the widths added up

-- when = { a, b, c, d }, each { flag, wanted } or false. Either pair has to hold; a pair without conditions counts
-- only if the other one has none as well.
function M.allowed(when, flags)
  if not when then return true end
  local function holds(c) return not c or (flags[c[1]] or false) == c[2] end
  local first, second = when[1] or when[2], when[3] or when[4]
  if not first and not second then return true end
  return first and holds(when[1]) and holds(when[2]) or second and holds(when[3]) and holds(when[4]) or false
end

-- How many enemies. area = { one = percent for a single one, most = n }; without an area as many as the group has
-- species.
function M.count(group, area, rng)
  if area and rng(100) - 1 < area.one then return 1 end
  return rng(math.max(1, area and area.most or #group.pick))
end

-- Lost Evolution (0x020A0410, 0x020B3450): the place says how many come, a single one or exactly the most, and each is
-- drawn on its own; percent is its weight among those that can come now.
-- Here every one of the conditions has to hold (0x020B36E4).
local function drawn(group, flags, rng)
  local function comes(when)
    for k = 1, 4 do
      local c = when and when[k]
      if c and (flags and flags[c[1]] or false) ~= c[2] then return false end
    end
    return true
  end
  local list, sum = {}, 0
  for _, p in ipairs(group.pick) do
    if comes(p.when) then
      list[#list + 1], sum = p, sum + p.percent
    end
  end
  if sum < 1 then
    list, sum = { group.pick[1] }, 0
  end
  local out, free = { rate = 1, members = {}, places = {}, loot = {} }, { 1, 2, 3, 4, 5 }
  for k = 1, rng(100) - 1 < group.area.one and 1 or math.min(#free, math.max(1, group.area.most)) do
    local roll, p = sum > 0 and rng(sum) or 0, nil
    for _, one in ipairs(list) do
      p, roll = one, roll - one.percent
      if roll <= 0 then break end
    end
    out.members[k], out.places[k], out.loot[k] = p.species, table.remove(free, rng(#free)), p.loot
  end
  return out
end

-- A formation as src/scenes/battle.lua takes it: { rate, members, places, loot }
function M.formation(group, area, flags, rng)
  if group.area then return drawn(group, flags, rng) end
  local n, list = M.count(group, area, rng), group.pick
  local kinds, taken, room = {}, {}, M.maxData
  local i = rng(#list)
  for _ = 1, 128 do
    local p = list[i]
    if
      rng(100) - 1 < p.percent
      and room > (p.data or 0)
      and M.allowed(p.when, flags or {})
      and not taken[p.species]
    then
      kinds[#kinds + 1], taken[p.species], room = p, true, room - (p.data or 0)
      if #kinds == KINDS then break end
    end
    i = i % #list + 1
  end
  if #kinds == 0 then kinds[1] = list[1] end
  local out, free, width = { rate = 1, members = {}, places = {}, loot = {} }, {}, 0
  for p = 1, PLACES do
    free[p] = p
  end
  while #out.members < n and #free > 0 do
    local p = kinds[rng(#kinds)]
    width = width + (p.width or 0)
    if width > M.maxWidth then break end
    local k = #out.members + 1
    out.members[k], out.places[k], out.loot[k] = p.species, table.remove(free, rng(#free)), p.loot
  end
  return out
end

-- What one beaten enemy leaves (Dawn: overlay 2, 0x0224B6D4): an item id or nil, and bits. list = { { weight, item or
-- bits }, ... }; the weights are out of 200 (Lost Evolution: 1000, `of`), and the rare thing comes nine times out of 210.
function M.loot(list, rare, rng)
  if rare and rng(210) > 201 then return rare end
  local roll = rng(list and list.of or 200) - 1
  for _, l in ipairs(list or {}) do
    roll = roll - l.weight
    if roll < 0 then return l.item, l.bits end
  end
end

return M
