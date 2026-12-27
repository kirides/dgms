-- Rules of the game. `original` is the function of the game, or of the mod before this one: call it with everything you
-- were given, and change what comes back, or leave it out to replace the rule.
local mod = ...

-- Whoever is nearly beaten hits up to half as hard again
mod.override("damage", function(original, attacker, ...)
  local damage, critical = original(attacker, ...)
  if damage then -- nil: it missed
    local missing = 1 - attacker.hp / math.max(1, attacker.stats.hp)
    damage = math.floor(damage * (1 + 0.5 * missing))
  end
  return damage, critical
end)

-- A quarter more EXP
mod.override("exp_reward", function(original, ...) return math.floor(original(...) * 1.25) end)

-- Running away always works
mod.override("can_run", function() return true end)
