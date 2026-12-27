-- What a skill looks and sounds like in battle: dat/wz holds one small script per skill and side, dat/bgeff the
-- pictures.
--
-- dat/wz/<n>d (compressed): offsets, then scripts 100 n to 100 n + 99. Script 2 s is skill s on the enemies' side, 2 s
-- + 1 on the party's. A script is a row of 16 bit words, opcode first (interpreter 0x021FEEF0 in overlay 1):
--   0 load(id, row, _)   2 free(id)
--   4 show(id, row, x, y, times, slot): a picture sequence, x and y in tiles with the middle of the target at 16, 12,
--     or at 16, 20 for the party, whose boxes stand at the lower edge of the screen
--   6 show(sprite, colours, x, y, times, slot): a menu sprite instead, x and y in pixels
--   8/9/10 wait(slot): until it is over   11 wait(ticks)
--   12 as dark as level at once   13 fade there, one of 16 levels a tick   14 until it is done
--   15 music   17 effect(n)   18 stop the effect
--   21/22 (x, y): scroll the layer of 4 / 5 to there   23/24 (dx, dy): on by that much, a tick each   25/26 back to 0
--   27 end
-- dat/bgeff/<id>d: { _, own, _, pictures, tiles, width, height (tiles) }, then per frame { ticks, picture, eva, evb }
-- (the DS's blending: eva / 16 of the picture over evb / 16 of the background), -1 ends it: there are often more
-- frames than pictures. <id>c<n> tiles, <id>s<n>
-- screen, <id>p colours; own = 1: every picture has tiles of its own and all share screen 0; else they share tiles 0
-- and have screens of their own (0x021FAD70, 0x021FB05C in Dawn). Files beyond that are left over and never read.
local Bytes = require("src.rom.bytes")
local nitro = require("src.rom.nitro")
local M = {}

-- Words of each opcode with its arguments
local WORDS = { [0] = 4, 4, 2, 2, 7, 7, 7, 7, 2, 2, 2, 2, 2, 2, 1, 2, 1, 2, 1, 1, 1, 3, 3, 3, 3, 1, 1, 1, 3, 1, 5 }

-- How long a sequence of n ticks is seen. Its counter begins at 0 each time, so that the first picture stays one tick
-- longer, and the last one stays another tick before it goes (0x021FD0B4; seen in melonDS).
local function lasts(n, times) return (n + 1) * times + 1 end

-- How the pictures of a line are mixed with what lies behind them at tick t: eva, evb. The console has one such setting for
-- all of a layer (the second one is on the other screen), and whoever told it last counts: each picture that differs from the one before in its sequence, where 0 is
-- taken for shown when it begins, and the end of a sequence, from when on they cover everything (0x021FBE10, 0x021FB6F8,
-- 0x021FBB4C in Dawn). Lost Evolution tells it with every frame, and its sprites tell in
-- each tick that nothing is mixed (0x0208E000).
function M.mixed(line, t, sequence, layer)
  local eva, evb, latest = 16, 0, -1
  for _, s in ipairs(line.shows) do
    local over = s.over or s.ticks
    if s.layer and s.layer ~= (layer or 1) then -- has its own
    elseif t >= s.at and s.sprite and not s.over then
      local at = math.min(math.floor(t), s.at + over)
      if at >= latest then
        eva, evb, latest = 16, 0, at
      end
    elseif t >= s.at and not s.sprite then
      local at, by = nil, nil -- when it told something, and which frame
      if t >= s.at + over then
        at = s.at + over
      else
        local begins, shown, frames = s.at, 0, (sequence(s.id) or { frames = {} }).frames
        for _ = 1, s.times do
          for i, f in ipairs(frames) do
            if begins > t then break end
            if not s.over or f.n ~= shown then
              at, by = begins, f
            end
            shown, begins = f.n, begins + f.ticks + (s.over and i == 1 and 1 or 0)
          end
        end
      end
      if at and at >= latest then
        eva, evb, latest = by and by.eva or 16, by and by.evb or 0, at
      end
    end
  end
  return eva, evb
end

-- Plays one script on paper. words: numbers from 1; ticks(id, sprite): length of a sequence or of a menu sprite.
-- Returns { length =, and lists with the tick `at` which something begins:
--   shows = { { at, id, x, y (pixels), times, ticks, over = ticks it is seen, column, columns, sprite = true for a menu
--     sprite, layer = 1 or 2 } }
--   moves = { [layer] = { { at, x, y } } }: how far its pictures stand off from then on
--   effects = { { at, n } }, dims = { { at, level (-16 black .. 0), from, ticks } } }
function M.timeline(words, ticks)
  local out = { shows = {}, effects = {}, dims = {}, moves = { {}, {} }, length = 0 }
  local scroll = { { 0, 0 }, { 0, 0 } }
  local p, t, ends, dark, faded = 1, 0, {}, 0, 0
  while words[p] do
    local o, a = words[p], function(i) return words[p + i] or 0 end
    if o == 27 or not WORDS[o] then break end
    if o == 4 or o == 5 then
      local slot, times = a(6), math.max(1, a(5))
      local n = ticks(a(1))
      local over = lasts(n, times)
      out.shows[#out.shows + 1] =
        { at = t, id = a(1), x = 8 * a(3), y = 8 * a(4), times = times, ticks = n, over = over, layer = o - 3 }
      ends[slot] = t + over
    elseif o == 6 or o == 7 then
      local times, n = math.max(1, a(5)), ticks(a(1), true)
      local over = times * (n + 1)
      out.shows[#out.shows + 1] =
        { at = t, id = a(1), x = a(3), y = a(4), times = times, ticks = n, over = over, sprite = true }
      ends[100 + a(6)] = t + over
    elseif o == 8 or o == 9 then
      t = math.max(t, ends[a(1)] or t) + 1
    elseif o == 10 then
      t = math.max(t, ends[100 + a(1)] or t) + 1
    elseif o == 11 then
      t = t + a(1) + 1
    elseif o == 12 then
      dark = a(1)
      out.dims[#out.dims + 1] = { at = t, level = dark, from = dark, ticks = 0 }
      t = t + 1
    elseif o == 13 then
      if t >= faded then -- else one is still on, and this one is passed over (0x021FFA8C)
        local by = a(1) - dark -- below 0 it goes down, else up; the wrong way it is there at once
        local n = by ~= 0 and (a(1) < 0) == (by < 0) and math.abs(by) or 0
        out.dims[#out.dims + 1] = { at = t, level = a(1), from = dark, ticks = n }
        dark, faded = a(1), t + n + 1
      end
      t = t + 1
    elseif o == 14 then
      t = math.max(t, faded) + 1
    elseif o >= 21 and o <= 26 then
      local layer, step = 2 - o % 2, o < 25 and 1 or 0
      local s = scroll[layer]
      if o < 23 then
        s[1], s[2] = a(1), a(2)
      elseif o < 25 then
        s[1], s[2] = s[1] - a(1), s[2] - a(2)
      else
        s[1], s[2] = 0, 0
      end
      -- the layer is 512 wide and high and starts again there; scrolled to the right its pictures go to the left
      table.insert(out.moves[layer], { at = t, x = (256 - s[1]) % 512 - 256, y = (256 - s[2]) % 512 - 256 })
      t = t + step
    elseif o == 17 then
      out.effects[#out.effects + 1] = { at = t, n = a(1) }
    end
    p = p + WORDS[o]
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
  for _, e in pairs(ends) do
    t = math.max(t, e)
  end
  out.length = t
  return out
end

-- { w, h (tiles), frames = { { ticks, n, eva, evb } }, ticks }
function M.sequence(s)
  local r = Bytes.new(s)
  local d = { own = r:s16(2) == 1, w = r:s16(10), h = r:s16(12), frames = {}, ticks = 0 }
  for p = 14, r.n - 8, 8 do
    if r:s16(p) < 0 then break end
    d.frames[#d.frames + 1] = { ticks = r:s16(p), n = r:s16(p + 2), eva = r:s16(p + 4), evb = r:s16(p + 6) }
    d.ticks = d.ticks + d.frames[#d.frames].ticks
  end
  return d
end

-- read(name): unpacked file under dat/ or nil; sprite(n): a menu sprite or nil.
-- Returns { timeline(skill, party), sequence(id), picture(id, n), sprite(n) }.
function M.new(read, sprite)
  local packs, seqs, lines = {}, {}, {}
  local fx = { sprite = sprite or function() end }
  function fx.words(i)
    local n = math.floor(i / 100)
    if packs[n] == nil then
      local s = read("wz/" .. n .. "d")
      packs[n] = s and Bytes.new(s) or false
    end
    local r, k = packs[n], i % 100
    if not r or 4 * k >= r:u32(0) then return nil end
    local from, to = r:u32(4 * k), 4 * k + 4 < r:u32(0) and r:u32(4 * k + 4) or r.n
    local w = {}
    for p = from, to - 2, 2 do
      w[#w + 1] = r:s16(p)
    end
    return w
  end
  function fx.sequence(id)
    if seqs[id] == nil then
      local s = read("bgeff/" .. id .. "d")
      seqs[id] = s and M.sequence(s) or false
    end
    return seqs[id] or nil
  end
  function fx.timeline(skill, party)
    local i = 2 * skill + (party and 1 or 0)
    if lines[i] == nil then
      local w = fx.words(i)
      lines[i] = w
          and M.timeline(w, function(id, sprite)
            local s
            if sprite then
              s = fx.sprite(id)
              return s and s.anims[0] and s.anims[0].length or 0
            end
            s = fx.sequence(id)
            return s and s.ticks or 0
          end)
        or false
      if w then
        lines[i].x, lines[i].y = 128, party and 160 or 96
      end
    end
    return lines[i] or nil
  end
  -- One frame as { w, h, rgba }
  function fx.picture(id, n)
    local s = fx.sequence(id)
    local function part(k, own) return read("bgeff/" .. id .. k .. (own and n or 0)) end
    local c, p, m = part("c", s and s.own), read("bgeff/" .. id .. "p"), part("s", s and not s.own)
    if not (s and c and p and m) then return nil end
    return nitro.screen(c, p, m, s.w, s.h)
  end
  return fx
end

return M
