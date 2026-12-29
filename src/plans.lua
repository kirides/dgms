-- Skills of mods that go over several turns: skill.rounds = { charge = turns to get ready before, times = how many turns
-- it strikes, one after the other (1), rest = turns to recover after it, grows = percent more power each time }. All of
-- it is chosen and paid once. m.plan = { skill, target, charge, times, rest, done } until it is over; one that cannot
-- act loses it. No game has such skills of its own.
local P = {}
local DAMAGE = 1

function P.begin(m, skill, target, picked)
  local r = skill.rounds
  m.plan = {
    skill = skill,
    target = target,
    picked = picked, -- a target for each hit
    charge = r.charge or 0,
    times = r.times or 1,
    rest = r.rest or 0,
    done = 0,
  }
end

-- The skill as it is the next time it strikes
local function now(plan)
  local skill, effects = plan.skill, nil
  local grows = skill.rounds.grows or 0
  if grows ~= 0 and plan.done > 0 then
    effects = {}
    for i, e in ipairs(skill.effects) do
      effects[i] = e
      if e.type == DAMAGE then
        local value = math.max(1, math.floor(e.value * (100 + grows * plan.done) / 100))
        effects[i] = setmetatable({ value = value }, { __index = e })
      end
    end
  end
  return setmetatable({ rounds = false, sp = plan.paid and 0 or nil, effects = effects }, { __index = skill })
end

-- What m does this turn: "charge", "strike" and the skill, or "rest"
function P.step(m)
  local plan = m.plan
  if plan.charge > 0 then
    plan.charge = plan.charge - 1
    return "charge", plan.skill
  end
  local what, skill = "rest", nil
  if plan.times > 0 then
    what, skill = "strike", now(plan)
    plan.times, plan.done, plan.paid = plan.times - 1, plan.done + 1, true
  else
    plan.rest = plan.rest - 1
  end
  if plan.times <= 0 and plan.rest <= 0 then m.plan = nil end
  return what, skill
end

-- Something kept m from acting: what it was about to do is off, but it still has to recover
function P.stop(m)
  local plan = m.plan
  if not plan then return end
  if plan.done > 0 and plan.rest > 0 then
    plan.times = 0
  else
    m.plan = nil
  end
end

return P
