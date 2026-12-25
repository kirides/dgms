-- Numbers: what rules, readers and screens all need. No LÖVE here.
local N = {}

-- v, but at least `least` and at most `most`; the least wins where the two contradict
function N.clamp(v, least, most) return math.max(least, math.min(most, v)) end

-- How full something is, 0 to 1; nothing at all counts as empty
function N.share(n, most) return N.clamp(n / math.max(1, most), 0, 1) end

-- v, a step closer to the goal and never past it
function N.toward(v, goal, step) return v < goal and math.min(goal, v + step) or math.max(goal, v - step) end

return N
