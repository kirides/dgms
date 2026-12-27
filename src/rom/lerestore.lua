-- The Bug Plates of Digimon Story: Lost Evolution as one repairs them, for src/restore.lua. In BPDATA.BIN 0x74 bytes
-- each, 32 bits: 0 what is on it (1 dust, 2 holes, 4 + 8 + 16 crystals), 8 the thing, 12 its Digimon, 16 how hard it
-- is, 20 the picture of the dust, 24 how thick that is, 28 seconds, 32 how much the plate stands before it gets a hole,
-- 36 what a blow on it costs; from 52 on four layers of 16 bytes: picture, then 16 bits each: how many percent of a
-- blow are lost to the next ring of cells and to the layer below, how much it stands, its depth; 32 bits which layer it
-- is (4, 8, 16: crystals, 32: the plate). BPLAYER.BIN is an archive with two lists for each: the cells with dust and
-- those that are holes, u32 how many, from 32 on pairs of 32 bits. P2D_DATA.PAK has the pictures, 256 x 128 with 256
-- colours: at the left what is seen, from column 192 on the shapes of a cell, five beside each other.
local Bytes = require("src.rom.bytes")
local lepak = require("src.rom.lepak")
local nitro = require("src.rom.nitro")
local UNKNOWN = 1 -- the name of what one has not seen yet
local WARP = 3 -- that of a way to another tree without a thing that opens it
local floor = math.floor
local M = {}
local SIZE, W, H, TALL = 0x74, 256, 128, 256

function M.load(rom, cfg)
  local file = rom.files[cfg.data]
  local b = Bytes.new(rom.r:slice(file[1], file[2]))
  local marks, plates = lepak.open(rom.r, rom.files[cfg.marks][1]), {}
  for i = 0, floor(b.n / SIZE) - 1 do
    local at = SIZE * i
    local flags = b:u32(at)
    local p = {
      index = i,
      item = b:u32(at + 8),
      class = b:u32(at + 16),
      dust = flags % 2 == 1 and { picture = b:u32(at + 20), strength = b:u32(at + 24) } or nil,
      seconds = b:u32(at + 28),
      depth = b:u32(at + 32),
      damage = b:u32(at + 36),
      holes = floor(flags / 2) % 2 == 1,
      crystals = {},
    }
    for k = 0, 3 do
      local o = at + 52 + 16 * k
      local kind = b:u32(o + 12)
      local layer = { picture = b:u32(o), spread = b:s16(o + 4), through = b:s16(o + 6), strength = b:s16(o + 8) }
      if kind == 32 then
        p.plate = layer
      elseif flags >= 4 and layer.picture < 0x80000000 then
        p.crystals[#p.crystals + 1] = layer
      end
    end
    plates[p.item] = p
  end

  local out =
    { plates = plates, times = 1, instant = false, bag = false, tools = cfg.tools, common = cfg.common, look = cfg }

  -- { x, y } of the cells with dust or with holes, from 0 on
  local function cells(n)
    local l, list = Bytes.new(marks.read(n)), {}
    for i = 1, l:u32(0) do
      list[i] = { l:u32(24 + 8 * i), l:u32(28 + 8 * i) }
    end
    return list
  end
  function out.dusty(plate) return plate.dust and cells(2 * plate.index) or {} end
  function out.broken(plate) return plate.holes and cells(2 * plate.index + 1) or {} end

  -- { w, h, index = one byte for each px, palette = { [0] = { r, g, b } } }
  function out.picture(n, h)
    h = h or H
    local s = Bytes.new(rom.pak(cfg.pictures).read(n))
    local head = 0x10 + s:u32(0x14)
    local from = head + s:u32(head + 4) + 8 -- the files begin behind their list and their names
    local function part(i)
      local a = s:u32(0x1C + 8 * i)
      return from + a, s:u32(0x20 + 8 * i) - a
    end
    local at, colours = part(2), select(2, part(2)) / 2
    local palette = {}
    for i = 0, colours - 1 do
      local c = s:u16(at + 2 * i)
      palette[i] = { c % 32 * 255 / 31, floor(c / 32) % 32 * 255 / 31, floor(c / 1024) % 32 * 255 / 31 }
    end
    return { w = W, h = h, index = s:str((part(1)), W * h), palette = palette }
  end

  -- One of the large pictures of Terriermon and Lopmon, for G.picture; colour 0 is clear
  function out.large(n)
    local pic, words = out.picture(n, TALL), {}
    for i, c in pairs(pic.palette) do
      words[string.char(i)] = string.char(floor(c[1] + 0.5), floor(c[2] + 0.5), floor(c[3] + 0.5), i == 0 and 0 or 255)
    end
    return { w = pic.w, h = pic.h, rgba = (pic.index:gsub("[%z\1-\255]", words)) }
  end

  -- Text i of game.restore.texts[what]; name, other: what stands in the gaps
  function out.text(what, i, name, other)
    local n = 0
    return (
      rom.message(cfg.texts[what], i, function()
        n = n + 1
        return n == 2 and other or name or ""
      end)
    )
  end

  out.unknown, out.warp = rom.name(UNKNOWN), rom.name(WARP)

  -- A sprite as a flat shape: `inside` and `outside` are the four bytes of a px where it has something and where not
  function out.flat(sprite, inside, outside)
    local copy = setmetatable({}, { __index = sprite })
    copy.rgba = sprite.rgba:gsub("...(.)", function(a) return a == "\0" and outside or inside end)
    return copy
  end

  -- Sprite n in the colours of another row of its palette, rows from 0 on (the viruses: blue, yellow, red)
  function out.coloured(sprite, n, row)
    if row == 0 or not sprite or not sprite.rgba then return sprite end
    local palette, to = nitro.palette(rom.pak("SPR_NCLR").read(n)), {}
    local function word(c)
      return string.char(floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5), 255)
    end
    for i = 2, 16 do
      if palette[16 * row + i] then to[word(palette[i])] = word(palette[16 * row + i]) end
    end
    local copy = setmetatable({}, { __index = sprite })
    copy.rgba = sprite.rgba:gsub("....", to)
    return copy
  end
  return out
end

return M
