-- Fast forward: the whole game runs 1 to 10 times as fast; music and held-down keys keep their pace. Not kept between
-- starts. The actions "faster" and "slower" go one step up and down, "fast" switches between normal and the last speed
-- chosen.
local Num = require("src.num")
local S = { now = 1, chosen = 3, most = 10, actions = { fast = true, faster = true, slower = true } }

function S.act(action)
  if action == "fast" then
    S.now = S.now > 1 and 1 or S.chosen
    return
  end
  S.now = Num.clamp(S.now + (action == "faster" and 1 or -1), 1, S.most)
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
