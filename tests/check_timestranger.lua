-- The mod "timestranger" with a real ROM (not part of the normal tests): that the lines are those of its table, that
-- nothing gets out of reach by it, and that nothing of it stays when it is off. ROM path: DWDS_ROM, of any of the games;
-- with DAWN_ROM Digimon World DS is also tried with the mod "dawndusk". MODS_LIST=1 lists all lines.
package.path = "./?.lua;" .. package.path
local Games, Mods, Evolve = require("src.games"), require("src.mods"), require("src.evolve")
local Numbers = require("src.modding.numbers")
local function read(name)
  local path = os.getenv(name)
  if not path then return nil end
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end
local rom, dawn = assert(read("DWDS_ROM"), "set DWDS_ROM to the ROM path"), read("DAWN_ROM")
if dawn then
  local other = Games.find(dawn).id
  function Mods.has(id) return id == other end
  function Mods.open() return Games.guest(dawn) end
end
local content = Games.load(rom)
local game, tables = content.game, require("data.mods.timestranger.mod")

local function try(values)
  Mods.values = values
  Games.adjust(content)
  assert(not content.modError, content.modError)
end

local function ids()
  local out = {}
  for id, sp in pairs(content.species) do
    if sp.base and not sp.boss then out[#out + 1] = id end
  end
  table.sort(out)
  return out
end

-- Everything that can be had when one has all that lives in the wild and all that nothing leads to
local function reachable(start)
  local got, more = {}, true
  local function add(id)
    if id and content.species[id] and not got[id] then
      got[id], more = true, true
    end
  end
  local function met(needs)
    for _, n in ipairs(needs or {}) do
      local c = game.conditions[n.type]
      assert(n.type <= 1 or c, "a condition that does not exist")
      if c and (c.what == "known" or c.what == "owned") and not got[n.value] then return false end
    end
    return true
  end
  for id in pairs(start) do
    add(id)
  end
  while more do
    more = false
    for _, id in ipairs(ids()) do
      if got[id] then
        local sp = content.species[id]
        for _, e in ipairs(sp.evolutions) do
          assert(content.species[e.target], "a form that does not exist")
          if met(e.needs) then add(e.target) end
        end
        if not sp.degenerateNeeds or met(sp.degenerateNeeds) then add(sp.degeneratesTo) end
        for _, e in ipairs(content.lab and content.lab.dna[id] or {}) do
          if got[e.with] and met(e.needs) then add(e.id) end
        end
        for _, e in ipairs(content.lab and content.lab.armor[id] or {}) do
          add(e.id)
        end
      end
    end
  end
  return got
end

local function wild()
  local out = {}
  for _, g in pairs(content.groups) do
    for _, s in ipairs(g.slots or {}) do
      for _, id in ipairs(s.members or {}) do
        out[content.species[id] and content.species[id].of or id] = true
      end
    end
    for _, p in ipairs(g.pick or {}) do
      out[content.species[p.species] and content.species[p.species].of or p.species] = true
    end
  end
  return out
end

local function name(id) return id .. " " .. content.species[id].name end
local function lines()
  local out, n = {}, 0
  for _, id in ipairs(ids()) do
    for _, e in ipairs(content.species[id].evolutions) do
      out[id .. ">" .. e.target], n = e, n + 1
    end
  end
  return out, n
end

local function check(label, values)
  try(values)
  local before, count = lines()
  local start = wild()
  local had = reachable(start)
  values.timestranger = true
  try(values)
  local after, now = lines()
  local lost, kept, new = {}, 0, 0
  local has = reachable(start)
  for id in pairs(had) do
    if not has[id] then lost[#lost + 1] = name(id) end
  end
  local who = {}
  for id, w in pairs(tables.species[game.id]) do
    who[id] = w
  end
  if game.id == "dwds" and values.dawndusk then
    for id, w in pairs(tables.species.dawn) do
      local n = Numbers.of("species", "dawndusk:" .. id)
      if content.species[n] then who[n] = w end
    end
  end
  local other = {}
  for key, e in pairs(after) do
    if before[key] then
      kept = kept + 1
    else
      new = new + 1
    end
    local from = tonumber(key:match("^%d+"))
    local a, b, there = who[from], who[e.target], false
    for _, t in ipairs(tables.lines[a] or {}) do
      there = there or t == b
    end
    assert(before[key] or there, "a line from nowhere")
    if a and b and not there then other[#other + 1] = name(from) .. " > " .. name(e.target) end
    local up = Evolve.step(content, e.target) - Evolve.step(content, from)
    if not before[key] and (up ~= 1 or os.getenv("MODS_LIST")) then
      local text = {}
      for i, n in ipairs(e.needs) do
        local c = game.conditions[n.type]
        text[i] = c and ("%s %s %s"):format(c.what, c.race or "", tostring(n.value)) or "-"
      end
      print(
        ("  new %s > %s, up %d, level %d: %s"):format(name(from), name(e.target), up, e.level, table.concat(text, ", "))
      )
    end
  end
  for _, id in ipairs(ids()) do
    local back = content.species[id].degeneratesTo
    if back and has[id] then
      local up = Evolve.step(content, id) - Evolve.step(content, back)
      if up < 1 then print("  goes back to the same stage: " .. name(id) .. " > " .. name(back)) end
    end
  end
  table.sort(lost)
  table.sort(other)
  print(("%s, %s: %d lines before, %d now: %d as before, %d new"):format(game.id, label, count, now, kept, new))
  print("  not as in Time Stranger, " .. #other .. ": " .. table.concat(other, ", "))
  assert(#lost == 0, "out of reach: " .. table.concat(lost, ", "))
  try({})
end

try({})
local plain = lines()
check("alone", {})
if game.id == "dwds" and dawn then
  check("with dawndusk", { dawndusk = true })
  check("with the lines of dawndusk", { dawndusk = true, ["dawndusk.lines"] = true })
end
local again = lines()
for k, e in pairs(plain) do
  assert(again[k] and again[k].level == e.level and #again[k].needs == #e.needs, "off, but still there")
end
for k in pairs(again) do
  assert(plain[k], "off, but still there")
end
print("ok")
