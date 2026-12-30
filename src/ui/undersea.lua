-- Areas in 3D under water (src/ui/landview.lua), `under` in area.lua: haze that swallows what is far away, the net of light that
-- wanders over the ground and over everyone, bubbles, and light from above. How much of it says the setting "pfx" (src/ui/glow.lua):
--   "off"     nothing, also for all that can't do more
--   "low"     haze, the colour of the water, the net of light
--   "medium"  also bubbles and what floats in the water, and the picture sways a little
--   "high"    also light that falls in from above
--   Undersea.on(area)                  is that so here, and now?
--   Undersea.land(scene, area, holed)  the shader for the land, holed: with the hole around the player; nil: the usual one
--   Undersea.wets()                    for the shaders of everyone: wet(colour, px of the canvas)
--   Undersea.wet(shader, scene, area, far, size)   for one of them: how far he is behind the player, px of the canvas for one
--                                      of his. scene nil: he is not under water
--   Undersea.over(scene, area)         when all is drawn
--   Undersea.show(draw)                draw() with the picture that sways
local Fluids = require("src.ui.fluids")
local Log = require("src.log")
local Undersea = {}

local HAZE = { 0.15, 0.53, 0.87 } -- what is far away
local REACH = 620 -- px of space: how soon it is
local BOX = "vec3(560.0, 300.0, 190.0)" -- px around the player in which things float
local BUBBLES, MOTES = 70, 170

-- k in the haze, and the light through waves. h: how much haze
local WATER = [[
  uniform Image grain;
  uniform vec3 haze;
  uniform float time;
  // the net of light at q, in px of space
  float rays(vec2 q) {
    vec2 bend = vec2(Texel(grain, q / 2300.0 + time * 0.0021).r, Texel(grain, q / 2300.0 + 0.37 - time * 0.0017).r) - 0.5;
    float a = Texel(grain, (q + bend * 60.0 + vec2(time * 5.0, time * 2.0)) / 560.0).g;
    float b = Texel(grain, (q - bend * 70.0 - vec2(time * 3.0, time * 4.5)) / 760.0 + 0.41).g;
    return smoothstep(0.17, 0.0, a) * 0.65 + smoothstep(0.15, 0.0, b) * 0.5;
  }
  vec3 water(vec3 k, float light, float h) {
    k = k * vec3(0.66, 0.88, 0.97) + vec3(0.0, 0.035, 0.06);
    k += (k * 0.7 + vec3(0.03, 0.10, 0.10)) * light;
    return mix(k, haze, h);
  }
]]

local LAND = [[
  uniform float by;
  uniform vec4 from;
  uniform float reach; // how far away the player is
  CLOSE
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    CLOSER
    HOLE
    vec3 p = at * vec3(1.0, 2.0, 1.1547005);
    vec3 k = Texel(t, uv).rgb * c.rgb * (2.0 - c.a);
    float far = from.w > 0.5 ? max(0.0, length(p - from.xyz) - reach + 60.0) : 0.0;
    float h = 1.0 - exp(-pow(far / REACH, 1.25));
    // clouds of light and shade, and the net: it falls in at a slant, so it runs down along walls
    vec2 q = p.xy + p.z * vec2(0.35, 0.25);
    float soft = Texel(grain, q / 9000.0 + vec2(time * 0.0012, -time * 0.0009)).r;
    float light = rays(q) * (0.35 + 0.65 * max(0.0, facing.z)) * (0.35 + 1.0 * soft) + 0.34 * (soft - 0.55);
    k = water(k, light, h * 0.93);
    return vec4(max(k - by, vec3(0.0)), 1.0);
  }
]]
local HOLE = [[
    if (before.x > 4.0 && before.y > 10.0) {
      float away = length((dot_ - hole.xy) * vec2(1.0, 0.8)) / hole.z;
      if (away < 0.75 + 0.25 * fract(dot(floor(dot_), vec2(0.7548777, 0.5698403)))) discard;
    }
]]

-- Pictures that look at us, each wrapped around in the box. The corner x, y, how large, kind: 0 bubble, 1 something that floats
local FLOATS = (
  "vec3 lost = fract(v.xyz + vec3(0.0, 0.0, time * (VertexTexCoord.w < 0.5 ? 0.10 + 0.07 * v.x : -0.012 - 0.01 * v.y)) - vec3(eye.xy, 0.0) / BOX + 0.5);"
  .. " vec3 to = (lost - 0.5) * BOX; to.z += 0.42 * BOX.z;"
  .. " to.x += 4.0 * sin(time * (0.7 + v.y) + v.x * 40.0); to.y += 2.0 * sin(time * (0.6 + v.x) + v.z * 40.0);"
  .. " vec3 rim_ = smoothstep(0.5, 0.36, abs(lost - 0.5));"
  .. " v = vec4(eye.xyz + to, 1.0); vec3 p = v.xyz"
):gsub("BOX", BOX)
local CORNER = [[
  corner = VertexTexCoord.xy;
  what = vec3(rim_.x * rim_.y * rim_.z * smoothstep(0.12, 0.5, w), VertexTexCoord.w, 1.0 - exp(-max(0.0, into) / REACH));
  s.xy += (all * vec4(corner * VertexTexCoord.z * page.z, 0.0, 0.0)).xy;
]]
local FLOAT = [[
  uniform float by;
  uniform vec3 haze;
  CLOSE
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    CLOSER
    float r = length(corner), px = fwidth(r);
    if (r >= 1.0) discard;
    float a;
    vec3 k = vec3(0.86, 1.0, 1.0);
    if (what.y < 0.5) { // light around the edge, and a spot of it
      a = smoothstep(1.0, 1.0 - px * 1.5, r) * (0.12 + 0.75 * smoothstep(0.55, 0.9, r) * (0.6 - 0.4 * corner.y));
      a = max(a, smoothstep(0.30, 0.30 - px * 1.5, length(corner + vec2(0.35, 0.40))));
    } else {
      a = 0.42 * smoothstep(1.0, 0.0, r);
    }
    return vec4(max(mix(k, haze, what.z) - by, vec3(0.0)), a * what.x);
  }
]]

-- Beams of light over the picture. They belong to the way one looks, so they stay where they are when one turns
local BEAMS = [[
  uniform Image grain;
  uniform vec4 turn; // the way one looks, px for one turn, how strong, time
  uniform vec2 middle;
  uniform vec2 room;
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
    float y = p.y / room.y;
    float a = turn.x + (p.x - middle.x + 0.38 * p.y) / turn.y;
    float k = Texel(grain, vec2(a * 0.55 + turn.w * 0.0016, turn.w * 0.0040)).r * 0.6 + Texel(grain, vec2(a * 1.7 - turn.w * 0.0023, 0.5 + turn.w * 0.0052)).r * 0.4;
    k = smoothstep(0.52, 0.85, k) * smoothstep(0.95, 0.0, y) * (0.75 + 0.25 * smoothstep(0.0, 0.2, y));
    return vec4(c.rgb * k * turn.z, 0.0);
  }
]]

local SWAY = [[
  uniform vec2 sway; // how much, when
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
    vec2 q = 0.5 + (uv - 0.5) * (1.0 - 2.5 * sway.x);
    q += sway.x * vec2(sin(uv.y * 8.0 + sway.y * 0.8), 0.7 * sin(uv.x * 9.0 + sway.y * 0.65));
    return vec4(Texel(t, q).rgb, 1.0) * c;
  }
]]
local MOST = 0.0016 -- of the picture: about one px of 720

function Undersea.wets()
  if not Fluids.strong() then return "vec3 wet(vec3 k, vec2 p) { return k; }\n" end
  return WATER
    .. [[
  uniform vec4 deep_; // 1: under water, haze, px of the canvas for one of his, where in the net
  vec3 wet(vec3 k, vec2 p) {
    if (deep_.x < 0.5) return k;
    return water(k * vec3(1.18, 1.05, 1.02), rays(p / deep_.z * 2.6 + deep_.w), deep_.y); // he keeps more of his colours
  }
]]
end

local shaders, broken, floats
local function compile(s)
  local grain = Fluids.grain(s.head)
  local made = {}
  local reach = function(code) return (code:gsub("REACH", ("%.1f"):format(REACH))) end
  local corner =
    "at = v.xyz; facing = VertexColor.a > 0.5 ? (VertexColor.rgb * 2.0 - 1.0) * vec3(1.0, -1.0, 1.0) : vec3(0.0, 0.0, 0.7);"
  made.land =
    Fluids.build(s.head, s.stand, s.colour, corner, WATER .. reach(LAND:gsub("HOLE", "")), "varying vec3 facing;\n")
  made.holed = Fluids.build(
    s.head,
    "uniform vec2 feet;\n" .. s.stand,
    s.colour,
    corner .. "before = vec2(r.y, v.z) - feet;",
    WATER .. "uniform vec3 hole;\n" .. reach(LAND:gsub("HOLE", HOLE)),
    "varying vec3 facing;\nvarying vec2 before;\n"
  )
  made.float = Fluids.build(
    s.head,
    "uniform float time;\n" .. s.stand:gsub("vec3 p = v%.xyz", function() return FLOATS end),
    "",
    "at = v.xyz;" .. reach(CORNER),
    FLOAT,
    "varying vec2 corner;\nvarying vec3 what;\n"
  )
  made.beams = love.graphics.newShader(s.head .. BEAMS)
  made.sway = love.graphics.newShader(SWAY)
  made.land:send("grain", grain)
  made.holed:send("grain", grain)
  made.beams:send("grain", grain)
  return made
end

local swaying -- when, of the last picture

function Undersea.on(area) return area.under ~= nil and not broken and Fluids.pfx() > 0 end

local function ready(scene)
  if shaders then return true end
  local ok, made = pcall(compile, scene)
  if ok then
    shaders = made
  else
    broken = true
    Log.warn("mod", "no water around us: %s", tostring(made))
  end
  return ok
end

local function haze(area) return type(area.under) == "table" and area.under.haze or HAZE end

function Undersea.land(scene, area, holed)
  swaying = nil
  if not Undersea.on(area) or not ready(scene) then return nil end
  if Fluids.pfx() > 1 then swaying = scene.t end
  local use = holed and shaders.holed or shaders.land
  use:send("haze", haze(area))
  use:send("time", scene.t % 1000)
  use:send("from", Fluids.from(scene.eye))
  use:send("reach", scene.eye.far or 0)
  return use
end

local NONE = { 0, 0, 1, 0 }
local deep = { 1, 0, 1, 0 }
function Undersea.wet(shader, scene, area, far, size)
  if not Fluids.strong() or not shader:hasUniform("deep_") then return end
  if not scene then return shader:send("deep_", NONE) end
  deep[2] = scene.eye.far and 0.93 * (1 - math.exp(-(math.max(0, far + 60) / REACH) ^ 1.25)) or 0
  deep[3] = math.max(0.1, size)
  shader:send("deep_", deep)
  shader:send("grain", Fluids.grain(scene.head))
  shader:send("haze", haze(area))
  shader:send("time", scene.t % 1000)
end

local FORMAT = {
  { location = 0, format = "floatvec3" },
  { location = 1, format = "floatvec4" },
  { location = 2, format = "unorm8vec4" },
}
local function afloat()
  local vertices, map, seed = {}, {}, 0.5
  local function any()
    seed = (seed * 997.13 + 0.377) % 1
    return seed
  end
  local x, y, z = 0, 0, 0
  for i = 1, BUBBLES + MOTES do
    local mote = i > BUBBLES
    if mote or i % 5 == 1 then -- bubbles rise in small groups
      x, y, z = any(), any(), any()
    else
      x, y, z = (x + 0.02 * (any() - 0.5)) % 1, (y + 0.02 * (any() - 0.5)) % 1, (z + 0.10 + 0.06 * any()) % 1
    end
    local size = mote and 0.35 + 0.5 * any() or 0.7 + 1.5 * any() ^ 2
    local n = #vertices
    for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
      vertices[#vertices + 1] = { x, y, z, c[1], c[2], size, mote and 1 or 0, 1, 1, 1, 1 }
    end
    for _, k in ipairs({ 1, 2, 3, 1, 3, 4 }) do
      map[#map + 1] = n + k
    end
  end
  local mesh = love.graphics.newMesh(FORMAT, vertices, "triangles", "static")
  mesh:setVertexMap(map)
  return mesh
end

function Undersea.over(scene, area)
  local how = Fluids.pfx()
  if how < 2 or not Undersea.on(area) or not shaders then return end
  local lg, eye, use = love.graphics, scene.eye, shaders.float
  lg.origin()
  if eye.far then
    floats = floats or afloat()
    scene.send(use)
    lg.setShader(use)
    use:send("time", scene.t % 1000)
    use:send("haze", haze(area))
    use:send("by", scene.dark)
    lg.setDepthMode("lequal", false)
    lg.setBlendMode("alpha")
    lg.setColor(1, 1, 1)
    lg.draw(floats)
  end
  if how > 2 and eye.far then
    use = shaders.beams
    local w, h = scene.canvas:getDimensions()
    lg.setShader(use)
    lg.setDepthMode()
    lg.setBlendMode("add", "premultiplied")
    use:send("turn", {
      math.atan2(eye.sin, eye.cos),
      eye.far * scene.fine,
      0.30 * math.max(0, 1 - eye.down * 1.1) * (1 - scene.dark),
      scene.t % 1000,
    })
    use:send("middle", { scene.mx, scene.my })
    use:send("room", { w, h })
    lg.setColor(0.55, 0.9, 1)
    lg.rectangle("fill", 0, 0, w, h)
    lg.setBlendMode("alpha")
    lg.setColor(1, 1, 1)
  end
end

function Undersea.show(draw)
  if not (swaying and shaders) then return draw() end
  shaders.sway:send("sway", { MOST, swaying % (2000 * math.pi) })
  love.graphics.setShader(shaders.sway)
  draw(true)
  love.graphics.setShader()
end

function Undersea.leave() swaying = nil end

return Undersea
