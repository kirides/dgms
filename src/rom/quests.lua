-- The favours of Digimon World DS: content.quests[0 .. count - 1] =
-- { id, title, conditions, text = texts of the game,
--   needs = { rank, points, who = SELECTOR or nil, farmTypes = bit mask, goods = kind of farm goods or nil,
--     allies = { of = SELECTOR or nil for any, count } or { of, none = true }, level = highest level so far, most =
--       most Digimon
--     so far, seen = species with scan data, done = finished quests, hours = play time, personalities = bit mask, flags
--       = { [n] = wanted } },
--   ready = story flag that is set when the Digimon can be told, reward = { points, item, money, friendship } }
-- SELECTOR = { species = id } or { personality = n } or { race = n } or { stage = n }
local Bytes = require("src.rom.bytes")
local Script = require("src.rom.mapscript")
local Words = require("src.rom.words")
local M = {}
local rest = require("src.slice").rest
local ANY = 9999

function M.selector(v)
  if v == ANY then return nil end
  if v < 2000 then return { species = v } end
  if v < 2100 then return { personality = v - 2000 } end
  if v < 2200 then return { race = v - 2100 } end
  return { stage = v - 2200 }
end

function M.record(rec, id, friendship)
  local r = Bytes.new(rec)
  local goods, item, allies = r:s16(12), r:u16(0x1A), r:s16(14)
  local need = {
    rank = r:s8(0),
    points = r:u32(4),
    who = M.selector(r:s16(8)),
    farmTypes = r:s16(10) % 256,
    goods = goods ~= ANY and goods or nil,
    level = r:s8(0x11),
    most = r:s8(0x12),
    seen = r:s8(0x13),
    done = r:s8(0x14),
    hours = r:s16(0x16),
    personalities = r:u16(0x1E) % 256,
    flags = {},
  }
  local count = r:s8(0x10)
  if count == -1 then
    need.allies = { of = M.selector(allies), none = true }
  elseif count > 0 then
    need.allies = { of = M.selector(allies), count = count }
  end
  return {
    id = id,
    needs = need,
    reward = {
      points = r:u16(0x18),
      item = item ~= 0xFFFF and item or nil,
      money = r:u16(0x1C),
      friendship = friendship,
    },
  }
end

-- The rest is in the script of the talk: opcode 0x108 asks for the conditions above, story flags are tested behind it;
-- a test of the "accepted" flag is followed by one of the flag that ends the quest.
function M.scan(code, ops, start, quests, cfg)
  local p, wanted, left = start, nil, 2 * cfg.count - 2
  while left > 0 or wanted do
    rest()
    local o = code:u16(p)
    local n = Script.size(code, p, ops)
    if not n then break end
    local function arg(i) return code:u16(p + 2 * i) end
    if o == 0x108 then
      wanted = quests[arg(3)] and quests[arg(3)].needs.flags
      left = left - 1
    elseif wanted and (o == 0x06 or o == 0xB5) then
      for i = o == 0x06 and 2 or 3, n do
        wanted[arg(i) % 0x8000] = arg(i) >= 0x8000
      end
    elseif o == 0x06 then
      local q = arg(2) >= 0x8000 and quests[arg(2) - 0x8000 - cfg.flags.accepted]
      if q then
        q.ready = code:u16(p + 2 + 2 * n + 4) % 0x8000
        left = left - 1
      end
    else
      wanted = nil
    end
    p = p + 2 + 2 * n
  end
end

-- text(file, id) -> message, its id
function M.load(r, a9, cfg, text)
  local quests = {}
  for i = 0, cfg.count - 1 do
    local q = M.record(r:str(a9(cfg.address) + 32 * i, 32), i, cfg.friendship)
    for k, key in ipairs({ "title", "conditions", "text" }) do
      Words.put(q, key, text(cfg.text, 3 * i + k - 1))
    end
    quests[i] = q
  end
  return quests
end

return M
