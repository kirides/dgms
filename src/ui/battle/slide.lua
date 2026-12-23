-- How the cards of the turn order and the menu come in the original battle screens (Dawn 0x02243960, 0x022436A8, overlay 2; World DS has the
-- same code). In steps of 1/60 s; a card falls 4 px in each. The next one sets out when the one below has fallen half its way, and each is
-- heard when it lands.
local S = { step = 60 }
local FALL, CARD, HEARD = 4, 32, 5
local SIDE, LAND = 8, 20                                   -- the plate of the actor and the menu come from the sides, 8 px in each step; his card lands at 20

-- far: how many px each card falls, the lowest first. Answers when each sets out and lands, and when all have landed.
function S.plan(far)
  local out, at, last = {}, 0, 0
  for i, d in ipairs(far) do
    local n = math.floor(d / FALL)
    out[i] = { from = at, land = at + n, far = d }
    last, at = math.max(last, at + n), at + math.floor(n / 2)
  end
  return out, last
end
-- Cards that fall from above the edge to y (the lowest) and to every place above it, in the time of the five of the original
local FIVE, all = S.plan({ 176, 128, 96, 64, 32 })
S.all = all
function S.drop(places)
  local far = {}
  for i, y in ipairs(places) do far[i] = y + CARD end
  local plan, last = S.plan(far)
  for _, p in ipairs(plan) do p.from, p.land = p.from * all / last, p.land * all / last end
  return plan
end
-- Everyone moves down one place, the lowest over the line of NEXT DIGIMON
function S.shift(n)
  local far = { 48 }
  for i = 2, n do far[i] = CARD end
  return (S.plan(far))
end
-- How far above its place card i still is after t steps
function S.above(plan, i, t)
  local p = plan[i]
  if not p or t >= p.land then return 0 end
  if t <= p.from then return p.far end
  return math.floor(p.far * (p.land - t) / (p.land - p.from) + 0.5)
end

-- When something is heard: the falling cards at the start; a new turn, `own`: one of the player's, whose menu opens
function S.landings() local out = {}; for i, p in ipairs(FIVE) do out[i] = p.land end; return out end
local TURN = {}
for i, p in ipairs(S.shift(HEARD)) do TURN[i] = p.land end
function S.heard(from, to, own)                            -- after step `from`, up to `to`: how many cards land, and whether the menu comes
  local n = 0
  for _, t in ipairs(TURN) do if t > from and t <= to then n = n + 1 end end
  if own and LAND > from and LAND <= to then n = n + 1 end
  return n, own and from <= 0 and to > 0
end

-- How far the plate of the actor (to the left), his card (up) and row k of the menu, 0 is the title (to the right), still are from their places
function S.plate(t) return math.max(0, 96 - math.floor(t * SIDE)) end
function S.card(t) return math.max(0, math.floor((LAND - t) * SIDE)) end
function S.row(k, t) return math.max(0, 80 - math.floor(math.max(0, t - LAND - 2 * k) * SIDE)) end
return S
