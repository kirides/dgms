-- What a skill of Digimon Story: Lost Evolution looks and sounds like in battle: BTLEFF.BIN holds one small script per
-- skill and side, BTLEFFPK.PAK the pictures. Answers the same as src/rom/skillfx.lua, for src/ui/cast.lua.
--
-- BTLEFF.BIN: u32 offsets, then rows of four s16, what to do first. Script 2 s is skill s on the enemies' side, 2 s + 1
-- on the party's.
--   0 fade there (-16 black .. 0)   1 until that is done
--   4 show(sprite, x, y): a sprite, number SPRITES + n; its middle in pixels
--   5 show(id, x, y): a picture sequence; its upper left corner in tiles
--   8 show(id): a sequence as large as the screen, behind the others
--   6 sound(n): not an effect yet, n counts in the table M.new gets   7 until all pictures are over
--   9 place(own, screen): whether 5 and 8 count from the corner of the screen, not from the target; always 0, 1
--   10 wave(1: sideways, how far, speed in tenths): the lines of what fills the screen sway from here on   11 no more
--   -1 end
-- (0x0208ED34 is the part of the program that follows them.)
-- The middle of the target is at 128, 96, for the party, whose cards stand at the lower edge, at 128, 160.
--
-- A file of BTLEFFPK.PAK: "FRMD", u32 frames, x, y (added to its place), width, height (tiles), then 12 bytes per
-- frame: s16 ticks (n are shown for 2 n + 2), screen, tiles, colours (-1: those of the one before), eva, evb. Behind that
-- the parts, each with a name of eight letters and u32 size (filled up to four): "[SCRN..]" screens, "[NCGD..]" tiles,
-- "[NCLD..]" colours.
local Bytes = require("src.rom.bytes")
local nitro = require("src.rom.nitro")
local M = {}
local SPRITES = 1339 -- 1001 is the first of its sprites
local NORMAL = 31 -- the background is as bright as (31 + level) / 31 (0x02244820)
local KINDS = { ["[SCRN"] = "screens", ["[NCGD"] = "tiles", ["[NCLD"] = "colours" }

-- Plays one script on paper, see M.timeline in src/rom/skillfx.lua; besides that wave = { at, by, speed, over = the
-- tick it ends }, and `whole` on what fills the screen. sounds: the table for 6.
function M.timeline(rows, ticks, sounds)
  local out = { shows = {}, effects = {}, dims = {}, moves = { {}, {} }, length = 0, depth = NORMAL }
  local t, ends, dark, to = 0, 0, 0, 0
  local function show(id, x, y, sprite, whole)
    local n, dx, dy = ticks(id, sprite)
    x, y = x + 8 * (dx or 0), y + 8 * (dy or 0)
    out.shows[#out.shows + 1] =
      { at = t, id = id, x = x, y = y, times = 1, ticks = n, sprite = sprite, whole = whole, layer = 1 }
    ends = math.max(ends, t + n + 1)
  end
  for _, r in ipairs(rows) do
    local o = r[1]
    if o == 0 then
      to = r[2]
    elseif o == 1 then -- one level a tick, from the next one on
      local n = math.abs(to - dark)
      if n > 0 then out.dims[#out.dims + 1] = { at = t + 1, level = to, from = dark, ticks = n } end
      dark, t = to, t + math.max(1, n) + 1
    elseif o == 4 then
      show(SPRITES + r[2], r[3] + 2, r[4], true)
    elseif o == 5 then
      show(r[2], 8 * r[3], 8 * r[4])
    elseif o == 8 then
      show(r[2], 0, 0, nil, true)
    elseif o == 9 then
      t = t + 2
    elseif o == 6 then
      local n = sounds[r[2]] or -1
      if n >= 0 then out.effects[#out.effects + 1] = { at = t, n = n } end
    elseif o == 7 then
      t = math.max(t + 1, ends) + 1
    elseif o == 10 then
      out.wave = out.wave or { at = t, by = r[3], speed = r[4] / 10 }
    elseif o == 11 and out.wave then
      out.wave.over = out.wave.over or t
    end
  end
  -- the same picture several times at once, one per target: column i of n
  for i, s in ipairs(out.shows) do
    local left, n = 1, 0
    for j, o in ipairs(out.shows) do
      if o.at == s.at and o.id == s.id and o.sprite == s.sprite and o.y == s.y then
        n = n + 1
        if o.x < s.x or o.x == s.x and j < i then left = left + 1 end
      end
    end
    s.column, s.columns = left, n
  end
  out.length = math.max(t, ends)
  return out
end

-- Sixteenths as the program tells them the console: made percent and back, cut off each time, so that 14 is 13 (0x0208E000)
local function share(v) return math.floor(math.floor(v * 100 / 16) * 16 / 100) end

-- { w, h (tiles), frames = { { ticks, n, eva, evb, screen, tiles, colours } }, ticks, and the parts by kind }; n: the
-- number of the first frame with the same picture
function M.sequence(s)
  local r = Bytes.new(s)
  if r:str(0, 4) ~= "FRMD" then return nil end
  local d = { x = r:s16(8), y = r:s16(12), w = r:u32(16), h = r:u32(20), frames = {}, ticks = 0 }
  d.screens, d.tiles, d.colours = {}, {}, {}
  local count = r:u32(4)
  local before, known = { 0, 0, 0 }, {}
  for i = 1, count do
    local p = 24 + 12 * (i - 1)
    -- shown for twice as many ticks and two more (0x0208E000)
    local f = { ticks = math.max(1, 2 * r:s16(p) + 2), eva = share(r:s16(p + 8)), evb = share(r:s16(p + 10)) }
    for k = 1, 3 do
      f[k] = r:s16(p + 2 * k)
      if f[k] < 0 then f[k] = before[k] end
    end
    local key = f[1] .. ":" .. f[2] .. ":" .. f[3]
    known[key] = known[key] or i
    f.n, d.frames[i], before, d.ticks = known[key], f, f, d.ticks + f.ticks
  end
  local p = 24 + 12 * count
  while p + 12 <= r.n do
    local kind, size = KINDS[r:str(p, 5)], r:u32(p + 8)
    if not kind then break end
    table.insert(d[kind], r:slice(p + 12, p + 12 + size))
    p = p + 12 + math.ceil(size / 4) * 4
  end
  return d
end

-- scripts: BTLEFF.BIN, read(i): file i of BTLEFFPK.PAK, sprite(n): a menu sprite, sounds: { [0] = effect, ... }
function M.new(scripts, read, sprite, sounds)
  local r, seqs, lines = Bytes.new(scripts), {}, {}
  local fx = { sprite = sprite }
  local count = r:u32(0) / 4
  function fx.words(i)
    if i < 0 or i >= count then return nil end
    local p, out = r:u32(4 * i), {}
    while p + 8 <= r.n and r:s16(p) >= 0 do
      out[#out + 1] = { r:s16(p), r:s16(p + 2), r:s16(p + 4), r:s16(p + 6) }
      p = p + 8
    end
    return out
  end
  function fx.sequence(id)
    if seqs[id] == nil then
      local s = read(id)
      seqs[id] = s and M.sequence(s) or false
    end
    return seqs[id] or nil
  end
  function fx.timeline(skill, party)
    local i = 2 * skill + (party and 1 or 0)
    if lines[i] == nil then
      local rows = fx.words(i)
      lines[i] = rows
          and M.timeline(rows, function(id, own)
            local s
            if own then
              s = fx.sprite(id)
              return s and s.anims[0] and s.anims[0].length or 0
            end
            s = fx.sequence(id)
            if not s then return 0 end
            return s.ticks - 1, s.x, s.y -- it goes in the tick its last frame is over
          end, sounds)
        or false
      if rows then
        lines[i].x, lines[i].y = 128, party and 160 or 96
      end
    end
    return lines[i] or nil
  end
  -- One frame as { w, h, rgba }
  function fx.picture(id, n)
    local s = fx.sequence(id)
    local f = s and s.frames[n]
    if not f then return nil end
    local screen, tiles, colours = s.screens[f[1] + 1], s.tiles[f[2] + 1], s.colours[f[3] + 1]
    if not (screen and tiles and colours) then return nil end
    return nitro.bare(tiles, colours, screen, s.w, s.h)
  end
  return fx
end

return M
