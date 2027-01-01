-- What the readers of all three games have in common (src/rom/dwds.lua, src/rom/dwpak.lua). Both go through the ROM
-- with one table, here called `rom`: { game = data/games/<id>/game.lua, header, r = bytes of the ROM, files = where
-- each file is, a9(address) = where an address of the main program is in it }.
local Cache = require("src.cache")
local Fold = require("src.fold")
local Disk = require("src.diskcache")
local nds = require("src.rom.nds")
local lz = require("src.rom.lz")
local Bytes = require("src.rom.bytes")
local Words = require("src.rom.words")
local M = {}

function M.open(bytes, game)
  local r = nds.reader(bytes)
  local h = nds.header(r)
  local rom = { game = game, header = h, r = r, files = nds.files(r), keep = Disk.keeper(game.id) }
  local first = h.arm9_offset
  if game.searched then -- a patch may have packed the program
    local s, _, packed = nds.program(r)
    if packed then
      r, first = nds.extended(r, s), nds.BEHIND
      rom.r = r
    end
  end
  function rom.a9(address) return address - h.arm9_ram + first end
  function rom.records(t) return nds.records(r, rom.files, t.dir, t.size) end
  function rom.overlay(id) return nds.overlay(r, id) end
  function rom.read(path) return nds.read(r, rom.files, path) end
  -- An unpacked file, nil when there is none
  function rom.unpacked(path)
    local s = rom.files[path] and rom.read(path)
    return s and lz.decomp(s)
  end
  return rom
end

-- What a level brings and takes: gains[type of stats][stat] = { range, min }, a level adds (min + 0 to range) / 10;
-- exp[growth][level] = EXP to leave that level (World DS 0x0207FB70, Dawn 0x020558E8 and 0x02055810)
function M.growth(rom)
  local r, gains, exp = rom.r, rom.a9(rom.game.arm9.gainTable), rom.a9(rom.game.arm9.expTable)
  local out = { gains = {}, exp = {} }
  for t = 0, 6 do
    out.gains[t] = {}
    for k, name in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
      local at = gains + 12 * t + 2 * (k - 1)
      out.gains[t][name] = { range = r:u8(at), min = r:u8(at + 1) }
    end
  end
  for g = 0, 2 do
    out.exp[g] = {}
    for level = 0, 98 do
      out.exp[g][level] = r:u32(exp + 0x18C * g + 4 * level)
    end
  end
  return out
end

-- Large bosses stand on several places, and each place is a species of its own. The first one has the HP and acts, the
-- others only have a defence: species[part].partOf = the species with the HP.
function M.bossParts(rom, species)
  local r, t = rom.r, rom.game.arm9.bossParts
  for i = 0, t[2] - 1 do
    local at = rom.a9(t[1]) + 20 * i
    for k = 1, 4 do
      local part = species[r:u32(at + 4 * k)] -- 0xFFFFFFFF: none
      if part then part.partOf = r:u32(at) end
    end
  end
end

-- The colours of "classic", whatever theme is chosen, by "card.colour" or their name: menu parts are made only once
local function skinColours(game)
  local skin
  return setmetatable({}, {
    __index = function(_, key)
      local card, k = key:match("^(%w+)%.(%w+)$")
      skin = skin or require("src.ui.theme").colours(require("data.ui.skin"), game.skin)
      if card then return skin.cards[card][k] end
      return skin[key]
    end,
  })
end

-- What the DigiDex knows besides the species: content.habitats[n] = { name, picture = number of a menu sprite }, and
-- the place of each species in the order of the names, species.byName.
local function dex(rom, content)
  local cfg, at, r = rom.game.dex, rom.game.arm9, rom.r
  for i = 0, at.byName[2] - 1 do
    local sp = content.species[r:u32(rom.a9(at.byName[1]) + 4 * i)]
    if sp then sp.byName = i end
  end
  local own, base
  if cfg.overlay then
    own, base = rom.overlay(cfg.overlay)
    own = Bytes.new(own)
  end
  content.habitats = {}
  for k = 0, cfg.places - 1 do
    local place = { picture = cfg.none }
    if own then
      place.picture = own:u16(cfg.pictures - base + 2 * k)
    elseif k < cfg.areas then
      place.picture = r:u16(rom.a9(at.areas) + 24 * k + 6)
    end
    Words.put(place, "name", rom.entry(at.placeNames, k), "place/" .. k .. "/name")
    content.habitats[k] = place
  end
end

-- Pictures and sounds that are only read when they are needed. content.menuSprite must be there already.
function M.pictures(rom, content)
  local game = rom.game
  if game.dex then dex(rom, content) end
  local function dat(name) return rom.unpacked("dat/" .. name) end

  -- the bubbles over people's heads, see `emotes` in data/games/frames.lua
  if content.menuSprite and game.maps and game.maps.emotes then
    content.emotes = content.menuSprite(game.maps.emotes)
  end
  require("src.rom.icons").add(content, game.icons)

  -- pictures and sounds of skills
  if game.skillFx then content.skillFx = require("src.rom.skillfx").new(dat, content.menuSprite) end
  -- content.film(n): the films shown while a Digimon changes its form
  if game.films and not content.film then
    content.film = require("src.rom.film").rom(game.films, rom.files, rom.read)
  end
  -- parts of the original battle screens and menus; content.menuPart(name): names of game.menu
  if game.classic and not content.battleParts then
    content.battleParts = require("src.rom.battleparts").new(dat, game.charset)
  end
  if game.menu then
    content.menuPart = require("src.rom.menuparts").new(
      game.menu,
      content.battleParts.panel,
      content.menuSprite,
      skinColours(game),
      rom.keep
    )
  end
  -- the pictures behind battles
  if game.battlefields then
    local function picture(name) return rom.unpacked(game.battlefields .. "/" .. name) end
    content.battlefield = require("src.rom.battlemap").new(picture, game.battlefieldChanges, rom.keep)
  end
  -- music and effects
  local sounds = game.sounds
  if sounds and rom.files[sounds.file] then
    local function read() return nds.open(rom.r, rom.files, sounds.file) end
    content.sound = require("src.rom.sdat").lazy(read, sounds.tunes)
  end
end

-- decode(id) or an error -> content.sprite(id): decoded when it is needed, and nil for what cannot be read. most: how
-- many stay (src/cache.lua)
function M.kept(decode, most)
  local cache = Cache.new(most or 40)
  return function(id)
    local had = cache:get(id)
    if had == nil then
      local ok, sprite = pcall(decode, id)
      had = cache:put(id, ok and Fold.add(sprite) or false)
    end
    return had or nil
  end
end

return M
