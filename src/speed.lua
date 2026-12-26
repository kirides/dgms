-- Fast forward: the whole game runs 1 to 20 times as fast; music and held-down keys keep their pace. Not kept between
-- starts. The actions "faster" and "slower" go one step up and down (five from 10 on), "fast" switches between normal and the last speed
-- chosen.
local Num = require("src.num")
local S = { now = 1, chosen = 3, most = 20, actions = { fast = true, faster = true, slower = true } }

function S.act(action)
  if action == "fast" then
    S.now = S.now > 1 and 1 or S.chosen
    return
  end
  local up = action == "faster"
  local step = (S.now > 10 or up and S.now == 10) and 5 or 1
  S.now = Num.clamp(S.now + (up and step or -step), 1, S.most)
  if S.now > 1 then S.chosen = S.now end
end

-- Calls step() as often as the speed asks for, but not longer than `budget` seconds: a slow device gets less speed
-- instead of a stuttering picture. clock() gives the time in seconds.
function S.run(step, clock, budget)
  local start = clock()
  for i = 1, S.now do
    step()
    if i < S.now and clock() - start > budget then return i end
  end
  return S.now
end

return S
