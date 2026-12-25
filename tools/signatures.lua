-- Makes data/games/<id>/signature.lua from the ROM whose addresses stand in data/games/<id>/: how to find the same
-- tables in another ROM of the game (src/rom/locate.lua). Again after an address was added or changed:
--   luajit tools/signatures.lua <ROM> [name of the ROM]
-- The file has checksums only, nothing of the ROM. tests/check_locate.lua shows how well they find.
package.path = "./?.lua;" .. package.path
local L = require("src.rom.locate")
local nds = require("src.rom.nds")
local MAIN = -1
local REFS, PIECES, FAR = 3, 4, 4096 -- so many commands and pieces for each address; how far into a table
local AROUND = { 7, 4, 0, 11, -4, 15, -8, 19, -12, 23, -16 } -- so many words before the command a piece of code begins

local r = require("src.rom.romfile").file(assert(io.open(assert(arg[1], "give the path of a ROM"), "rb")))
local code, game = r:str(0x0C, 4), nil
for _, path in ipairs(require("data.games.init")) do
  for _, c in ipairs(require(path).codes) do
    if c == code then game = require(path) end
  end
end
assert(game, "no known game: " .. code)
local size = #nds.program(r)

-- Every address in the tables of the game. One of an overlay belongs to the `overlay` named nearest to it, else to 0.
local addresses, overlays, seen = {}, {}, {}
local function walk(t, overlay, path)
  if seen[t] then return end
  seen[t] = true
  overlay = type(t.overlay) == "number" and t.overlay or overlay
  for k, v in pairs(t) do
    local p = path .. "." .. tostring(k)
    if type(v) == "table" then
      walk(v, overlay, p)
    elseif type(v) == "number" and v >= L.RAM and v < L.TOP then
      local own = v >= L.RAM + size and overlay or nil
      if own then
        local s, from = nds.overlay(r, own)
        assert(v >= from and v < from + #s, ("%s: %08X is not in overlay %d"):format(p, v, own))
        overlays[own] = true
      end
      addresses[v] = { overlay = own, path = p }
    end
  end
end
walk(game, 0, game.id)
local ids, list = {}, {}
for id in pairs(overlays) do
  ids[#ids + 1] = id
end
table.sort(ids)
for a in pairs(addresses) do
  list[#list + 1] = a
end
table.sort(list)

local regions, count = L.regions(r, ids), {}
for _, region in ipairs(regions) do
  region.words = L.words(region[2])
  for i = 1, #region.words - L.SIZE + 1 do
    local h = L.sums(region.words, i)
    count[h] = count[h] or {}
    table.insert(count[h], { region, i })
  end
end

-- The commands that load an address: { region, number of the word }
local loads = {}
for _, region in ipairs(regions) do
  for i = 1, #region.words do
    local v = L.loaded(region[2], 4 * i - 4)
    if v and addresses[v] then
      loads[v] = loads[v] or {}
      table.insert(loads[v], { region, i })
    end
  end
end

-- Only what is there once, or code that loads this address wherever it is
local function add(out, words, i, off, address)
  if i < 1 or i + L.SIZE - 1 > #words then return false end
  local h1, h2 = L.sums(words, i)
  for _, at in ipairs(count[h1]) do
    if #count[h1] > 1 and not (address and L.loaded(at[1][2], 4 * (at[2] - 1 + off)) == address) then return false end
  end
  for _, v in ipairs({ h1, h2, off }) do
    out[#out + 1] = v
  end
  return true
end

local lines, weak = {}, 0
for n, a in ipairs(list) do
  local own, codes, data, names = addresses[a], {}, {}, nil
  for k = 1, math.min(REFS, #(loads[a] or {})) do
    local words, i = loads[a][k][1].words, loads[a][k][2]
    local had = 0
    for _, back in ipairs(AROUND) do
      if had < 3 and add(codes, words, i - back, back, a) then had = had + 1 end
    end
  end
  for _, region in ipairs(regions) do
    if region[1] == (own.overlay or MAIN) then
      names = L.names(region[2], a - region[3])
      local stop = math.min(FAR, (list[n + 1] or a + FAR) - a, region[3] + #region[2] - a)
      local first = -(a - region[3]) % 4
      local step, had = math.max(4 * L.SIZE, math.floor(stop / PIECES / 4) * 4), 0
      for off = first, stop - 4 * L.SIZE, 4 do
        if off >= had * step and #data < 3 * PIECES then
          if add(data, region.words, (a + off - region[3]) / 4 + 1, off) then had = had + 1 end
        end
      end
    end
  end
  if #codes == 0 then weak = weak + 1 end
  assert(#codes + #data > 0, own.path .. ": nothing to find it by")
  if #codes == 0 then print(("%s %08X: no code, %d pieces of data"):format(own.path, a, #data / 3)) end
  lines[#lines + 1] = ("    [0x%08X] = { %s%scode = { %s }, data = { %s } },"):format(
    a,
    own.overlay and "overlay = " .. own.overlay .. ", " or "",
    names and "names = " .. names .. ", " or "",
    table.concat(codes, ", "),
    table.concat(data, ", ")
  )
end

local known, path = {}, "data/games/" .. game.id .. "/signature.lua"
local ok, old = pcall(dofile, path)
if ok then known = old.known end
known[L.identity(r, ids)] = arg[2] or game.title
local names, body, key = {}, table.concat(lines, "\n"), 7
for id, name in pairs(known) do
  names[#names + 1] = ("    [%q] = %q,"):format(id, name)
end
table.sort(names)
for i = 1, #body do
  key = (key * 31 + body:byte(i)) % 4294967291
end
local f = assert(io.open(path, "wb"))
f:write(([[
-- Made by tools/signatures.lua, read by src/rom/locate.lua: how to find the tables of this game in a ROM that is not
-- the one the addresses are from. Checksums of pieces of the program: { checksum, second checksum, offset, ... }.
-- known: programs in which everything lies where the addresses say.
-- stylua: ignore
return {
  key = "%08x",
  known = {
%s
  },
  overlays = { %s },
  addresses = {
%s
  },
}
]]):format(key, table.concat(names, "\n"), table.concat(ids, ", "), body))
f:close()
print(("%s: %d addresses, %d without code, overlays %s"):format(path, #list, weak, table.concat(ids, " ")))
