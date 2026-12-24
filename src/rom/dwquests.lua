-- The quests of the Tamer Unions in Digimon World Dawn and Dusk: content.union = { [0 .. count - 1] = quest, first = {
-- flags set by a new game } }. 68 bytes each in overlay 0 (Dawn 0x0220798C, Dusk 0x02207BAC), read by 0x021FA95C:
--   +00 u16 place + 0xEC, +02 u8 rectangle       where the gate of its area leads while the quest is on
--   +03 s8  area of the gate (its flags: open 0xCB2 + area, finished 0xCF1 + area), -1 none
--   +04 u8  stars, +05 u8 kind: 0 and 5 the unions of the two cities, the others belong to groups of species
--   +06 u8  percent of the encounters with a single enemy, +07 u8 the most there can be (0x021FA900)
--   +08 u16 number of steps, +0C steps { u16 number, u16 text, u16 flag once it is done }
--   +10 { u16 flag, u16 on } up to 0xFFFF: what the places look like while it is on
--   +18 key items up to 0xFFFF that are taken away when it begins
--   +1C u32 money, +20 u16 item, +24 u32 points  the reward
--   +28 u16 flags: started, met (talked to the client), got, ready to be reported, done; 0x5B6 stands for none
--   +32 u16 client: a species, or a person from 0x30A on
--   +38 s8  quests of the same city that must be done, +3A, +3C two flags that must be set, +3E u16 1 or 2 = played
--           with another player before (flags 47 to 49, set at 0x020E1470), +40 u16 personalities of the client
-- +34 to +37 are not used here: they ask for owned Digimon and a rank, which no quest does.
-- Titles, words and requirements are files of texts, one text per quest.
local Bytes = require("src.rom.bytes")
local Words = require("src.rom.words")
local M = {}
local NONE = 0xFFFF

local function some(v) return v ~= NONE and v or nil end

-- r reads the overlay, at: offset of the record, ptr(address) -> offset or nil
function M.record(r, at, id, ptr, cfg)
  local q = {
    id = id,
    map = r:u16(at) - 0xEC,
    trigger = r:u8(at + 2),
    area = r:s8(at + 3),
    stars = r:u8(at + 4),
    kind = r:u8(at + 5),
    one = r:u8(at + 6),
    most = r:u8(at + 7),
    steps = {},
    looks = {},
    takes = {},
    money = r:u32(at + 0x1C),
    item = some(r:u16(at + 0x20)),
    points = r:u32(at + 0x24),
    flags = {},
    done = r:s8(at + 0x38),
    after = {},
    link = r:u16(at + 0x3E),
    personalities = r:u16(at + 0x40),
  }
  if q.area < 0 then q.area = nil end
  local o = ptr(r:u32(at + 0x0C))
  for i = 1, o and r:u16(at + 8) or 0 do
    q.steps[i] = { text = r:u16(o + 6 * i - 4), flag = r:u16(o + 6 * i - 2) }
  end
  o = ptr(r:u32(at + 0x10))
  while o and r:u16(o) ~= NONE do
    q.looks[#q.looks + 1] = { r:u16(o), r:u16(o + 2) ~= 0 }
    o = o + 4
  end
  o = ptr(r:u32(at + 0x18))
  while o and r:u16(o) ~= NONE do
    q.takes[#q.takes + 1] = r:u16(o)
    o = o + 2
  end
  for i, name in ipairs({ "started", "met", "got", "ready", "done" }) do
    local f = r:u16(at + 0x26 + 2 * i)
    if f ~= cfg.noFlag then q.flags[name] = f end
  end
  local who = r:u16(at + 0x32)
  if who >= cfg.people then
    q.person = who
  else
    q.species = who
  end
  for _, k in ipairs({ 0x3A, 0x3C }) do
    q.after[#q.after + 1] = some(r:u16(at + k))
  end
  return q
end

-- cfg: address, count, noFlag, people, texts { title, about, needs }; first: address in arm9 of the flags of a new game
function M.load(code, base, arm9, firstAt, cfg, text)
  local r = Bytes.new(code)
  local function ptr(a) return a >= base and a < base + #code and a - base or nil end
  local out = { first = {} }
  for id = 0, cfg.count - 1 do
    local q = M.record(r, cfg.address - base + 68 * id, id, ptr, cfg)
    for _, key in ipairs({ "title", "about", "needs" }) do
      Words.shaped(Words.flat, q, key, text(cfg.texts[key], id))
    end
    out[id] = q
  end
  while arm9:u16(firstAt) ~= NONE do
    out.first[#out.first + 1] = arm9:u16(firstAt)
    firstAt = firstAt + 2
  end
  return out
end

return M
