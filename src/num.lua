-- Numbers: what rules, readers and screens all need. No LÖVE here.
local N = {}

-- v, but at least `least` and at most `most`; the least wins where the two contradict
function N.clamp(v, least, most) return math.max(least, math.min(most, v)) end

-- How full something is, 0 to 1; nothing at all counts as empty
function N.share(n, most) return N.clamp(n / math.max(1, most), 0, 1) end

-- v, a step closer to the goal and never past it
function N.toward(v, goal, step) return v < goal and math.min(goal, v + step) or math.max(goal, v - step) end

-- v as a number of 32 bits holds it: the rules of Lost Evolution reckon with those (0x020246D8 and those around it).
-- + - * / of two such numbers in Lua's own, rounded once, is exactly what the original gets.
function N.single(v)
  if v == 0 then return 0 end
  local m, e = math.frexp(v)
  m = m * 16777216
  local r = math.floor(m + 0.5)
  if r - m == 0.5 and r % 2 == 1 then r = r - 1 end
  return math.ldexp(r, e - 24)
end

return N
