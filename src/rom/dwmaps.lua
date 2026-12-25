-- Places of Digimon World Dawn and Dusk. The pictures are those of Digimon World DS (src/rom/maps.lua):
-- dat/map/<id>...; what is new is that a script overlay of 501 entries holds all places in order (entry `first` is
-- place 0) and that a place names its wild group itself:
--   dat/ec/enctbl.bin, 8 bytes per place (0x020CE7EC): u16 dat/ec group, u16 battle background, u16 colours, s16 battle
--     music; 0xFFFF = none.
--   The third is the colour behind the place, from 1 on in a table of overlay 0 (0x02207978)
--   placeOfMap (0x02100F4C): one byte per place, the number of its name
-- Walking sprites are packed: dat/MCHR_CHR, _ANM, _PAL and _HIT.PAK, a number of files, then { offset, length } of each
-- (top bit of the length: compressed). A table in arm9 (0x020FEDD8) gives each sprite its tiles, animation, palette and
-- outline.
local Bytes = require("src.rom.bytes")
local nds = require("src.rom.nds")
local lz = require("src.rom.lz")
local maps = require("src.rom.maps")
local fieldsprites = require("src.rom.fieldsprites")
local dwscript = require("src.rom.dwscript")
local Words = require("src.rom.words")

local M = {}
local STOP = { [0x00] = true, [0x03] = true, [0x18] = true, [0x30] = true, [0x14E] = true }

-- Follow a script from p with these story flags, without running it: visit(op, args) for each command, until it stops
-- or visit returns true. Other tests than those of flags count as true; calls are followed when `calls` is set.
function M.follow(code, size, p, flags, visit, calls)
  local stack = {}
  local function test(v) return (flags[v % 0x8000] and 1 or 0) == math.floor(v / 0x8000) end
  for _ = 1, 4000 do
    local o, n = code:u16(p), size(code, p)
    if not n then error(("map script: unknown command %d at %d"):format(o, p), 0) end
    local a = {}
    for i = 1, n do
      a[i] = code:u16(p + 2 * i)
    end
    if visit(o, a) then return end
    local nx, skip = p + 2 + 2 * n, p + 2 + 2 * (a[1] or 0)
    if o == 0x03 and #stack > 0 then
      p = table.remove(stack)
    elseif STOP[o] then
      return
    elseif o == 0x01 or o == 0x07 then
      p = skip
    elseif o == 0x04 then
      p = a[1] + a[2] * 65536
    elseif o == 0x02 and calls and #stack < 8 then
      stack[#stack + 1] = nx
      p = a[1] + a[2] * 65536
    elseif o == 0x14D and calls and #stack < 8 then
      stack[#stack + 1] = nx
      p = a[3] + a[4] * 65536
    elseif o == 0x06 then
      p = test(a[2]) and nx or skip
    elseif o == 0xA6 or o == 0xA7 then
      local all, any = true, false
      for i = 3, #a do
        if test(a[i]) then
          any = true
        else
          all = false
        end
      end
      if o == 0xA6 then
        p = all and nx or skip
      else
        p = any and nx or skip
      end
    else
      p = nx
    end
  end
end

-- cfg: overlay, first, count, union (quests), lift { at, count, back }, areas { at, count, back, new, name(index) },
-- counts (arguments of the commands), quiet, hero, name(index), walker(species), say(state) -> names(id), member(n),
-- itemName(id), text(id, inserts)
function M.new(r, files, cfg)
  local code = Bytes.new((nds.overlay(r, cfg.overlay)))
  local size = dwscript.sizes(cfg.counts)
  local starts, byOffset = {}, {}
  for i = 0, cfg.count - 1 do
    starts[i] = code:u32(4 * (cfg.first + i))
    byOffset[starts[i]] = i
  end
  local ec = Bytes.new(nds.read(r, files, "dat/ec/enctbl.bin"))
  local out = { count = cfg.count, hasArrows = true }
  local info = {}

  local function setup(index, flags)
    local rects, scripts, picture = {}, {}, nil
    M.follow(code, size, starts[index], flags, function(o, a)
      if o == 0x14C then
        picture = a[1]
      elseif o == 0x1B then
        rects[a[1]] = dwscript.rectangle(a)
        scripts[a[1]] = a[7] + a[8] * 65536
      end
    end)
    return rects, scripts, picture
  end

  -- Name, picture, rectangles, and where each leads: its script's first jump to another place with these flags
  function out.info(index)
    if not starts[index] then return nil end
    if not info[index] then
      local d = { index = index, triggers = {}, exits = {} }
      Words.put(d, "name", cfg.name(index))
      local rects, scripts, picture = setup(index, {})
      d.picture = picture
      for k, t in pairs(rects) do
        if scripts[k] ~= 0 then
          d.triggers[k] = t
          M.follow(code, size, scripts[k], {}, function(o, a)
            if o == 0x30 then
              local to = byOffset[a[1] + a[2] * 65536]
              if to then d.exits[k] = { map = to, trigger = a[3] } end
              return true
            end
          end, true)
        end
      end
      local g = ec:u16(8 * index)
      if g ~= 0xFFFF then
        d.group, d.background, d.music = g, ec:u16(8 * index + 2), ec:s16(8 * index + 6)
      end
      local colour = cfg.colours and ec:u16(8 * index + 4)
      if colour and colour > 0 and colour < 0xFFFF then d.back = cfg.colours(colour) end
      info[index] = d
    end
    return info[index]
  end

  -- One group for the whole place; its script may say that nobody comes, see the flag `quiet` in dwscript.lua
  function out.groups(index)
    local g = out.info(index).group
    return g and { [0] = g } or {}
  end

  -- Some places stand in for another one while a flag is set: their script leads there before it shows anything.
  function out.instead(index, trigger, flags)
    for _ = 1, 4 do
      local to
      M.follow(code, size, starts[index], flags, function(o, a)
        if o == 0x30 then
          to = byOffset[a[1] + a[2] * 65536]
          trigger = to and a[3] or trigger
          return true
        end
        return o == 0x14C
      end)
      if not to then break end
      index = to
    end
    return index, trigger
  end

  function out.arrival(index, trigger, flags)
    local t = setup(index, flags or {})[trigger]
    if not t then return nil end
    return t.x2 * 8, t.y2 * 8
  end

  local lift = Words.put({}, "back", cfg.lift and cfg.lift.back, "lift/back")
  for k = 1, cfg.lift and cfg.lift.count or 0 do
    local o = cfg.lift.at + 6 * (k - 1) -- flag, place + 0xEC, picture
    lift[k] = Words.put({ flag = r:u16(o) }, "name", cfg.name(r:u16(o + 2) - 0xEC))
  end

  local areas = Words.put({}, "back", cfg.areas and cfg.areas.back, "gate/back")
  Words.put(areas, "new", cfg.areas and cfg.areas.new, "gate/new")
  for k = 1, cfg.areas and cfg.areas.count or 0 do
    local o = cfg.areas.at + 24 * (k - 1) -- see data/games/dawn/game.lua
    local map = r:u16(o + 16) - 0xEC
    areas[k] = Words.put({
      flag = r:u16(o + 10),
      seen = r:u16(o + 12),
      map = map,
      trigger = r:u16(o + 18),
      x = r:s16(o) * 8,
      y = r:s16(o + 2) * 8,
      species = r:u8(o + 4),
      picture = r:s16(o + 6),
    }, "name", cfg.areas.name(r:u16(o + 8)))
  end

  out.person = cfg.person
  function out.areaName(i) return areas[i + 1] and areas[i + 1].name end

  function out.code(index) return code, starts[index], size end

  function out.script(index, state, host)
    if not starts[index] then return nil end
    state.flags[cfg.quiet] = nil -- holds for one place (0x02049340)
    local say = cfg.say(state)
    return dwscript.new({
      code = code,
      start = starts[index],
      mapOf = function(p) return byOffset[p] end,
      flags = state.flags,
      vars = state.vars,
      items = state.items,
      rank = state.rank,
      host = host,
      names = say.names,
      face = say.face,
      member = say.member,
      lift = lift,
      areas = areas,
      union = cfg.union,
      walker = cfg.walker,
      itemName = say.itemName,
      text = say.text,
      hero = cfg.hero,
      quiet = cfg.quiet,
      group = out.info(index).group,
      restart = function()
        if cfg.restart then cfg.restart(state.flags) end
      end,
    }, size)
  end

  local function file(name)
    local s = nds.read(r, files, "dat/map/" .. name)
    return s and lz.decomp(s)
  end
  function out.picture(n)
    local map = maps.read(file, n, "ab", cfg.keep) -- the third layers in the files are leftovers
    map.zone = function() return 0 end -- the whole place is one zone
    return map
  end
  function out.sizes(n) return maps.sizes(file, n, "ab") end
  function out.load(index)
    local d = out.info(index)
    if not (d and d.picture) then return nil end
    local map = out.picture(d.picture)
    map.info = d
    return map
  end
  return out
end

-- content.fieldSprite; at = file offset of the table in arm9, shadows = number of the first shadow, hero(id) -> sprite
-- of the player's two numbers
function M.sprites(r, files, at, shadows, keep)
  local base = {}
  for ext, name in pairs({ c = "CHR", a = "ANM", p = "PAL", h = "HIT" }) do
    base[ext] = files["dat/MCHR_" .. name .. ".PAK"][1]
  end
  local function file(name)
    local n, ext = tonumber(name:sub(1, -2), 16), name:sub(-1)
    local o = base[ext]
    if n >= r:u32(o) then return nil end
    local from, len = r:u32(o + 4 + 8 * n), r:u32(o + 8 + 8 * n)
    local s = r:slice(o + from, o + from + len % 0x80000000)
    return len >= 0x80000000 and lz.decomp(s) or s
  end
  return fieldsprites.new(file, function(id)
    local p = at + 8 * id
    return r:u16(p), r:u16(p + 2), r:u16(p + 4), r:u16(p + 6)
  end, shadows, keep)
end

return M
