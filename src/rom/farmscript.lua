-- The scenes of a farm on the upper screen in Digimon World DS: how a Digimon walks to one of the goods and what it
-- does there. They are scripts of overlay 3 like those of the places, in the commands for the upper screen: each is one
-- less than its twin for the lower one, which src/rom/mapscript.lua knows. Started by overlay 5 (0x02286888) with six
-- local variables:
--   0, 1  the place of the goods   2, 3  its two pictures (slots)   4  10000 + the Digimon   5  1 when it goes well
-- scenes(maps, farm)(deed, type, place, state, host, spot, slots) -> the two scripts, to be run one after the other
-- like those of a place. Told to the host beyond mapscript.lua: place(slot, { mon = true, ... }), image(slot, n or nil)
-- hold picture n of the sprite,
--   glow(slot, { r, g, b } or nil) the colours go up by this and down again, effect..., see src/events.lua.
-- A request of its own: say, .slot = who speaks, for as long as the host likes.
local bit = require("bit")
local band, rshift = bit.band, bit.rshift
local mapscript = require("src.rom.mapscript")
local M = {}
local NONE = 0xFFFF
local ask, signed = mapscript.ask, mapscript.signed
M.FIGHTER = 10000

local OPS = {}
local function on(o, f) OPS[o] = f end
for _, o in ipairs({
  0x44,
  0x46,
  0x48,
  0x4A,
  0x4C,
  0x4E,
  0x50,
  0x52,
  0x54,
  0x58,
  0x5A,
  0x68,
  0x6A,
  0x6C,
  0x78,
  0x7A,
  0x80,
  0x82,
  0x84,
  0x8A,
  0xCE,
  0xD0,
  0xD2,
  0xD4,
}) do
  OPS[o] = mapscript.OPS[o + 1]
end
on(0xF1, mapscript.OPS[0xF2])
on(0x8E, mapscript.OPS[0xCF])
local function pace(a, i) return a[i] ~= NONE and math.max(1, signed(a[i])) or nil end

on(0x24, function(s, _, v)
  local n = v(1)
  s:tell(
    "place",
    v(7),
    { sprite = n < M.FIGHTER and n or nil, mon = n >= M.FIGHTER, x = v(2), y = v(3), slot = v(7), dir = 7 }
  )
end)
on(0xC6, function(s, a, v) -- to where someone else stands, and dx, dy from there
  local x, y = s:tell("at", v(3))
  if x then s:tell("move", v(1), x + v(4), y + v(5), pace(a, 6), v(2) == 1) end
end)
on(0xA6, function(s, _, v) s:tell("route", v(1), false, {}) end)
on(0x70, function(s, _, v) s:tell("image", v(1), 0) end)
on(0x72, function(s, _, v) s:tell("image", v(1), v(2)) end)
on(0x6E, function(s, _, v) s:tell("image", v(1), nil) end)
on(0xDE, function(s, a, v)
  local c = a[2]
  s:tell("glow", v(1), { band(c, 31), band(rshift(c, 5), 31), band(rshift(c, 10), 31) })
end)
on(0xDC, function(s, _, v) s:tell("glow", v(1), nil) end)
-- Words: the file depends on the personality of the one who speaks, 0xAA waits until the last box is gone, which every
-- box here does anyway
on(0xF3, function(s, _, v)
  s.file, s.speaker = s.env.speech, v(2)
end)
on(
  0xEF,
  function(s, _, v)
    ask({ type = "say", text = s.env.text(s.file, v(1), s.inserts, true), name = s.env.speaker, slot = s.speaker })
  end
)
on(0xAA, function() end)
-- Pictures on the screen: the letters of GOOD! and BAD... come in one by one, each with a script of its own that gets
-- its numbers from here
on(0xB7, function(s, _, v)
  s.picture = s.picture or {}
  s:tell("effect", s.picture, v(1), v(2), v(3))
end)
on(0xBB, function(s)
  if s.picture then
    s:tell("effectGone", s.picture)
    s.picture = nil
  end
end)
on(0xBC, function(s, _, v)
  local n = v(5)
  if s.picture then
    s:tell("effectMove", s.picture, band(n, 0xFF), v(1), v(2), v(3), v(4), band(n, 0x100) ~= 0, band(n, 0x200) ~= 0)
  end
  ask({ type = "wait", ticks = band(n, 0xFF) })
end)
on(0xBD, function(s, _, v)
  if s.picture then s:tell("effectAnim", s.picture, v(1)) end
end)
-- A wait of -1 has no end; the script that started it takes it away with its picture when it ends itself.
on(0x05, function(_, _, v)
  local n = v(1)
  ask({ type = "wait", ticks = n < 0 and math.huge or n })
end)
local function clear(s)
  if s.picture then
    s:tell("effectGone", s.picture)
    s.picture = nil
  end
  for _, kid in ipairs(s.kids) do
    clear(kid)
  end
  s.kids, s.slots = {}, {}
end
on(0x18, function(s)
  clear(s)
  mapscript.halt(s)
end)
on(0xF5, function(s, _, v)
  local kid = s.slots[v(1)]
  if kid then kid.locals[v(2)] = v(3) end
end)
on(0xF7, function(s, _, v)
  local kid = s.slots[v(1)]
  if kid then kid.locals[v(2)] = kid.locals[v(2)] + v(3) end
end)

M.set = { ops = setmetatable(OPS, { __index = mapscript.OPS }) }

-- Which scripts: farm.scenes = { use = { [kind of goods] = { script, 1 or 2 = which side it is walked to } }, walk = {
-- [type of farm] = { { script, script } by place } },
--   speech = file of the first personality }. Both numbers are missing for what nobody can do.
function M.numbers(scenes, deed, type_, place)
  local use = scenes.use[deed.good]
  if not use then return nil end
  local way = scenes.walk[type_] and scenes.walk[type_][place or 1]
  return way and way[use[2]], use[1]
end

function M.scenes(maps, farm)
  return function(deed, type_, place, state, host, spot, slots)
    local walk, use = M.numbers(farm.scenes, deed, type_, place)
    local function script(n)
      if not n then return nil end
      local s = maps.play(
        n,
        state,
        host,
        { set = M.set, speech = farm.scenes.speech + (deed.m.personality or 0), speaker = deed.m.name }
      )
      for i, v in ipairs({ spot[1], spot[2], slots[1], slots[2], M.FIGHTER, deed.done and 1 or 0 }) do
        s.locals[i - 1] = v
      end
      s.parallel = true
      return s
    end
    return script(walk), script(use)
  end
end

return M
