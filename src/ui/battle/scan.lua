-- The scan at the start of a battle, made of the parts of the original: the frame (a picture of a whole screen), the
-- wave, the bars and the plates NG and OK (one menu sprite with several animations), the orange digits, and the sight,
-- which the original plays like the pictures of a skill. game.classic.scan says which ones: { frame, colours, sprite,
-- sight }. Places and rules from the code: DS overlay 2 0x02242FAC, Dawn 0x0222FBAC. src/ui/battle/opening.lua says
-- what happens when, and draws a scan of our own where a part is missing.
local View = require("src.core.view")
local App = require("src.app")
local G = require("src.gfx")
local Cast = require("src.ui.cast")
local Frames = require("data.games.frames")
local Num = require("src.num")
local lg = love and love.graphics
local Scan = {}
local SHOW, UNKNOWN = Frames.scan, Frames.digits.unknown

local W, H = 256, 192 -- a screen of the DS
-- The frame grows without larger letters: column BODY is the same all the way down, column RIGHT in the rows above TOP
-- (left and right of "Scanning"), and the rows from REPEAT on repeat every two.
-- `rows` of the game says other rows than these.
local BODY, RIGHT, TITLE, TOP, REPEAT, ROWS = 74, 200, { 77, 181 }, 24, 102, 26
-- over what lies behind the frame, measured in the running original
local WASH = { 96 / 255, 98 / 255, 104 / 255, 0.63 }
local OK = 100 -- from so many percent on it can be converted: 0x022304B8 in Dawn

-- What a frame of w x h px (at least a screen of the DS) is put together from: { x, y, w, h in the picture, x, y, w, h
-- where it goes }
function Scan.pieces(w, h, own)
  local REPEAT, ROWS = own and own[1] or REPEAT, own and own[2] or ROWS
  w, h = math.max(W, math.floor(w)), math.max(H, math.floor(h / 2) * 2)
  local out, dx, dy = {}, w - W, h - H
  local function add(sx, sy, sw, sh, x, y, tw)
    if (tw or sw) > 0 then out[#out + 1] = { sx, sy, sw, sh, x, y, tw or sw, sh } end
  end
  local half = math.floor(dx / 2)
  add(0, 0, BODY, TOP, 0, 0)
  add(BODY, 0, 1, TOP, BODY, 0, half + TITLE[1] - BODY)
  add(TITLE[1], 0, RIGHT - TITLE[1], TOP, TITLE[1] + half, 0)
  add(RIGHT, 0, 1, TOP, RIGHT + half, 0, dx - half + 1)
  add(RIGHT + 1, 0, W - RIGHT - 1, TOP, RIGHT + 1 + dx, 0)
  local function rows(sy, sh, y)
    add(0, sy, BODY, sh, 0, y)
    add(BODY, sy, 1, sh, BODY, y, dx + 1)
    add(BODY + 1, sy, W - BODY - 1, sh, BODY + 1 + dx, y)
  end
  rows(TOP, REPEAT + ROWS - TOP, TOP)
  local y, left = REPEAT + ROWS, dy
  while left > 0 do
    local n = math.min(ROWS, left)
    rows(REPEAT, n, y)
    y, left = y + n, left - n
  end
  rows(REPEAT + ROWS, H - REPEAT - ROWS, y)
  return out, w, h
end

-- The digits of a number that is found, from the right; nothing given: three question marks. Below 100 it cannot be
-- converted.
function Scan.digits(n)
  if not n then return { UNKNOWN, UNKNOWN, UNKNOWN } end
  local out = {}
  n = Num.clamp(math.floor(n), 0, 999)
  repeat
    out[#out + 1] = n % 10
    n = math.floor(n / 10)
  until n == 0
  return out
end

function Scan.fine(n) return n ~= nil and n and n >= OK or false end

-- The parts of the running game, nil when it has none or some are missing
local known, parts
local function find()
  local c = App.content
  local what = c and c.game and c.game.classic and c.game.classic.scan
  if known == c then return parts end
  -- What is found is noted at the end: src/ui/battle/early.lua may pause in here, and a battle begin meanwhile
  local function none()
    known, parts = c, nil
  end
  if not (what and c.battleParts and c.menuSprite and c.skillFx) then return none() end
  local frame, sprite, digits =
    c.battleParts.panel(what.frame, what.colours), c.menuSprite(what.sprite), c.menuSprite(c.game.classic.digits.damage)
  local line = not what.sequence and c.skillFx.timeline(math.floor(what.sight / 2), what.sight % 2 == 1)
  local show = what.sequence and { id = what.sequence } or line and line.shows[1]
  if not (frame and sprite and sprite.anims[SHOW.pulse] and digits and show and c.skillFx.sequence(show.id)) then
    return none()
  end
  local image = G.picture(frame)
  image:setFilter("nearest", "nearest")
  local all = {
    image = image,
    what = what,
    w = frame.w,
    h = frame.h,
    sprite = sprite,
    digits = digits,
    show = show,
    seq = c.skillFx.sequence(show.id),
    fx = c.skillFx,
    quads = {},
  }
  known, parts = c, all
  return parts
end

function Scan.ready() return find() ~= nil end

-- Everything is read while the screen turns white, a little with every picture, so that nothing stops: call it again
-- until it answers true. n: how often it was called before.
function Scan.load(n)
  if n == 0 then return false end -- the first picture has enough to do
  local p = find()
  local f = p and p.seq.frames[n - 1]
  if f then Cast.picture(p.fx, p.show.id, f.n) end
  return not p or n > #p.seq.frames
end

-- Whole pixels of the window for one of the DS: as many as go into w x h
function Scan.size(w, h)
  local k = View.density()
  return math.max(1, math.floor(math.min(w / W, h / H) * k + 0.001)) / k
end

local function sprite(p, anim, t, x, y, scale)
  local s = p.sprite.anims[anim]
  if scale then
    lg.push()
    lg.translate(x, y)
    lg.scale(scale)
    x, y = 0, 0
  end
  G.fieldSprite(p.sprite, anim, t % math.max(1, s.length), x, y)
  if scale then lg.pop() end
end

-- state: { name(x, y, w): writes the name of the one that is scanned or nil, number: the rolling one or nil, done: its
-- number stands, value: its scan data or nil, t: seconds }. w, h: px of the DS.
function Scan.frame(w, h, state)
  local p = find()
  local list
  if p.of ~= w .. "x" .. h then
    p.of = w .. "x" .. h
    p.list, p.fullW, p.fullH = Scan.pieces(w, h, p.what.rows)
    p.quads = {}
  end
  list = p.list
  lg.setColor(p.what.wash or WASH)
  lg.rectangle("fill", 0, 0, w, h)
  lg.setColor(1, 1, 1, p.what.alpha or 1)
  for i, q in ipairs(list) do
    p.quads[i] = p.quads[i] or lg.newQuad(q[1], q[2], q[3], q[4], p.w, p.h)
    lg.draw(p.image, p.quads[i], q[5], q[6], 0, q[7] / q[3], 1)
  end
  local right, low, t = p.fullW - W, p.fullH - H, state.t * 60
  sprite(p, SHOW.sweep, t, 192 + right, 48)
  sprite(p, SHOW.pulse, t, 184 + right, 64)
  if state.name then state.name(16, 30, 112 + right) end
  if state.rows then -- a page with all of them, see src/ui/battle/scanpage.lua
    for i, row in ipairs(state.rows) do
      state.write(row[1], 13, 15 + 16 * i, 84 + right, "left")
      if row[2] then state.write(row[2], 88 + right, 15 + 16 * i, 36, "right") end
    end
    if state.rolls then return sprite(p, SHOW.rolling, t, 120 + right, 176 + low) end
    return sprite(p, state.fine and SHOW.fineGrows or SHOW.lowGrows, 0, (state.fine and 208 or 152) + right, 168 + low)
  end
  if state.number then
    local digits = Scan.digits(state.number)
    for i, d in ipairs(digits) do
      G.fieldSprite(p.digits, d, 0, 48 - 9 * (i - 1), 171 + low)
    end
    sprite(p, SHOW.rolling, t, 120 + right, 176 + low) -- both plates in turn, as long as the number rolls
  elseif state.done then
    for i, d in ipairs(Scan.digits(state.value)) do
      G.fieldSprite(p.digits, d, 0, 48 - 9 * (i - 1), 171 + low)
    end
    local fine = Scan.fine(state.value)
    local beat = t % 40
    if beat < 25 then
      sprite(
        p,
        fine and SHOW.fineGrows or SHOW.lowGrows,
        0,
        (fine and 208 or 152) + right,
        168 + low,
        1 - 0.7 * math.sin(beat / 25 * math.pi)
      )
    else
      sprite(p, fine and SHOW.fine or SHOW.low, 0, 120 + right, 176 + low)
    end
  end
end

-- The sight, `far` 0 to 1 of its way, over x, y (the middle of the circle); scale: 1 = px of the DS. Its last pictures
-- write "SCAN OK".
function Scan.sight(x, y, far, scale)
  local p = find()
  local f = Cast.frame(p.seq, math.min(p.seq.ticks - 1, math.floor(far * p.seq.ticks)), 1)
  local im = f and Cast.picture(p.fx, p.show.id, f.n)
  if not im then return end
  lg.setColor(1, 1, 1, math.min(1, f.eva / 16 + 0.1))
  lg.draw(im, x - 48 * scale, y - 40 * scale, 0, scale, scale)
end

-- "DIGIMON Encountered!" or "WARNING!" as the game writes it, around 0, 0; w: how much room there is. nil when it has
-- none.
function Scan.words(warning, w)
  local c = App.content
  local names = c and c.battleParts and c.game and c.game.classic and c.game.classic.panels
  local p = names and c.battleParts.panel(warning and names.boss or names.met)
  if not p then return nil end
  local image = G.picture(p)
  image:setFilter("nearest", "nearest")
  local k = View.density()
  local scale = math.max(1, math.floor(w / W * k + 0.001)) / k
  return function() lg.draw(image, 0, 0, 0, scale, scale, 128, 128) end
end

-- The share of its way after which the line through the circle is finished: then the one that is scanned has been
-- found.
function Scan.line()
  local p = find()
  local n = 0
  for i = 1, #p.seq.frames - 6 do
    n = n + p.seq.frames[i].ticks
  end
  return n / p.seq.ticks
end

function Scan.reset()
  known, parts = nil, nil
end

return Scan
