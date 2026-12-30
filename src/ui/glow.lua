-- What shines in the areas in 3D (src/ui/landview.lua): `kind = "glow"` among the fluids of an area. With `bulbs = n` it is a cable
-- with so many bulbs, and balls of light walk through it, else crystals that get brighter and darker. The setting "pfx":
--   "off"     in their plain colours, as in the pictures of the game: also for all that can't do more
--   "low"     the light in them, and a soft halo around
--   "medium"  wider halos, and sparks that rise
--   "high"    the light also spreads over the picture: bloom
--   Glow.draw(all, scene)    before the glass; scene: as for Glass.draw in src/ui/glass.lua, and t
--   Glow.bloom(scene)        when all is drawn, on the picture
--   Glow.leave()
local Settings = require("src.settings")
local Log = require("src.log")
local Fluids = require("src.ui.fluids")
local Glow = {}

local UP = 1 -- the light walks to the top of a cable, -1: to its foot
local PACE = 0.4 -- seconds from one bulb to the next, as in the game
local APART = 3 -- bulbs from one light to the next
local BREATH = 2.6 -- seconds for the crystals
local LEVELS = { low = 1, medium = 2, high = 3 }

local PLAIN = [[
  uniform float by;
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    return vec4(max(c.rgb * (0.80 + 0.20 * facing.z + 0.10 * facing.x) - by, vec3(0.0)), 1.0);
  }
]]

-- How bright a bulb or a spot of a cable is, 0 to 1, and a crystal
local LIGHT = ([[
  uniform vec2 beat; // where the lights are, in bulbs, and how far the crystals are
  float walks(float spot, float wide) {
    float d = spot - beat.x;
    d -= APART * floor(d / APART + 0.5);
    float w = d * WAY > 0.0 ? wide : wide * 1.7; // it leaves a tail
    return exp(-d * d / (w * w));
  }
  float breathes(vec3 p) { return 0.5 + 0.5 * sin(6.2831853 * beat.y - dot(p, vec3(0.045, 0.09, 0.05))); }
]]):gsub("APART", ("%.1f"):format(APART)):gsub("WAY", ("%.1f"):format(UP))

local SURFACE = LIGHT
  .. [[
  uniform float by;
  uniform vec3 bright;
  uniform float bulbs;
  uniform float spread; // 1: what shines is told to the bloom, with less alpha
  CLOSE
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    CLOSER
    float shade = 0.80 + 0.20 * facing.z + 0.10 * facing.x, lit;
    vec3 k;
    if (bulbs > 0.5) {
      float spot = along * bulbs - 0.5, whole = floor(spot + 0.5), in_ = abs(spot - whole);
      float ball = walks(whole, 0.5); // a bulb lights up as a whole
      float cable = walks(spot, 0.3);
      lit = in_ < 0.25 ? ball : cable;
      k = mix(c.rgb * 0.5 * shade, bright, smoothstep(0.05, 0.6, lit));
      k = mix(k, vec3(1.0), 0.6 * smoothstep(0.6, 1.0, lit));
    } else {
      lit = 0.35 + 0.65 * breathes(at);
      k = mix(c.rgb * shade, bright, 0.55 * lit);
      lit *= 0.45;
    }
    return vec4(max(k - by, vec3(0.0)), 1.0 - spread * 0.98 * lit);
  }
]]

-- Pictures that always look at us. Where: the middle; the corner, how large, which bulb (-1: a crystal); its colour, chance
local HALO = [[
  uniform float by;
  uniform vec4 looks; // how large, how strong, 1: sparks
  uniform float time;
  CLOSE
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    CLOSER
    float r = length(corner);
    if (r >= 1.0) discard;
    float k = looks.z > 0.5 ? smoothstep(1.0, 0.2, r) : 0.32 * (1.0 - r) * (1.0 - r) + 0.5 * exp(-9.0 * r * r) * (1.0 - r);
    return vec4(tint.rgb * k * strong * max(0.0, 1.0 - by * 1.5), 0.0);
  }
]]
local HALO_AT = [[
  uniform vec4 looks;
  uniform float time;
  LIGHT
]]
local HALO_CORNER = [[
  corner = VertexTexCoord.xy;
  tint = VertexColor;
  strong = VertexTexCoord.w >= 0.0 ? walks(VertexTexCoord.w, 0.6) : 0.2 + 0.3 * breathes(v.xyz);
  float size = VertexTexCoord.z * looks.x;
  if (looks.z > 0.5) {
    float seed = VertexColor.a, life = fract(time * (0.22 + 0.16 * seed) + seed * 7.0);
    float turn = seed * 40.0 + life * 5.0;
    // it leaves where it was, and rises
    vec4 more = all * vec4(page.z * (VertexTexCoord.z * vec2(cos(turn), 0.4 * sin(turn)) * (0.35 + 0.5 * life) - vec2(0.0, life * 26.0)), 0.0, 0.0);
    s.xy += more.xy;
    size = 0.9 * (1.0 - life * 0.6);
    strong = 0.9 * smoothstep(0.0, 0.15, life) * (1.0 - life);
  }
  strong *= looks.y * clamp(1.15 * w, 0.25, 1.0); // weaker right before the eye, where it fills the picture
  s.xy += (all * vec4(corner * size * page.z, 0.0, 0.0)).xy;
  s.z -= deep.x * VertexTexCoord.z * looks.x * 0.7; // so that what it is around does not cut it
]]

local FACING = "facing = (VertexColor.rgb * 2.0 - 1.0) * vec3(1.0, -1.0, 1.0);"
local plain, shaders, broken

local function plainly(s)
  if plain == nil then
    local ok, made = pcall(
      love.graphics.newShader,
      s.head
        .. "varying vec3 facing;\n#ifdef VERTEX\n"
        .. s.stand:gsub("REST", (s.colour .. FACING))
        .. "\n#endif\n#ifdef PIXEL\n"
        .. PLAIN
        .. "\n#endif"
    )
    plain = ok and made or false
    if not ok then Log.warn("mod", "no glow: %s", tostring(made)) end
  end
  return plain
end

local function compile(s)
  local made = {}
  made.surface = Fluids.build(
    s.head,
    s.stand,
    s.colour,
    "at = v.xyz; along = VertexTexCoord.y;" .. FACING,
    SURFACE,
    "varying vec3 facing;\nvarying FAR float along;\n"
  )
  local stand = HALO_AT:gsub("LIGHT", function() return LIGHT end) .. s.stand
  made.halo = Fluids.build(
    s.head,
    stand,
    "",
    "at = v.xyz;" .. HALO_CORNER,
    HALO,
    "varying vec2 corner;\nvarying vec4 tint;\nvarying float strong;\n"
  )
  -- Of the picture only what shines, see `spread`
  made.pick = love.graphics.newShader([[
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      vec4 k = Texel(t, uv);
      return vec4(k.rgb * k.rgb * (1.0 - k.a), 1.0);
    }]])
  made.soft = love.graphics.newShader([[
    uniform vec2 step_;
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      vec3 k = 4.0 * Texel(t, uv).rgb;
      k += 2.0 * (Texel(t, uv + vec2(step_.x, 0.0)).rgb + Texel(t, uv - vec2(step_.x, 0.0)).rgb + Texel(t, uv + vec2(0.0, step_.y)).rgb + Texel(t, uv - vec2(0.0, step_.y)).rgb);
      k += Texel(t, uv + step_).rgb + Texel(t, uv - step_).rgb + Texel(t, uv + vec2(step_.x, -step_.y)).rgb + Texel(t, uv + vec2(-step_.x, step_.y)).rgb;
      return vec4(k / 16.0 * c.rgb, 1.0);
    }]])
  return made
end

local function level()
  if broken or not Fluids.strong() then return 0 end
  return LEVELS[Settings.pfx] or 0
end

-- Where the lights are ---------------------------------------------------------------------------------------------------

local BYTES = 20
-- The middle of each bulb and of each crystal: { x, y, height, radius, bulb or -1 }
local function lights(bytes, p, out)
  local ffi = require("ffi") -- not everywhere, but wherever there are more than plain colours
  local n, data = p.vertices, ffi.cast("const uint8_t *", bytes)
  local function vertex(i)
    local at, uv = ffi.cast("const float *", data + i * BYTES), ffi.cast("const uint16_t *", data + i * BYTES + 12)
    return at[0], at[1], at[2], uv[1] / 65535
  end
  -- which corners belong together: those of a triangle, and those at the same spot
  local up, spots = {}, {}
  local function top(i)
    while up[i] ~= i do
      up[i] = up[up[i]]
      i = up[i]
    end
    return i
  end
  for i = 0, n - 1 do
    local x, y, z = vertex(i)
    local key = math.floor(x * 10) + math.floor(y * 10) * 1e5 + math.floor(z * 10 + 5000) * 1e10
    spots[key] = spots[key] or i
    up[i] = spots[key]
  end
  local corners = ffi.cast("const uint16_t *", data + n * BYTES)
  for i = 0, p.corners - 3, 3 do
    local a = top(corners[i])
    up[top(corners[i + 1])] = a
    up[top(corners[i + 2])] = a
  end
  local boxes, order = {}, {}
  for i = 0, n - 1 do
    local x, y, z, v = vertex(i)
    local k, inside = -1, true
    if p.bulbs then
      local spot = v * p.bulbs - 0.5
      k = math.floor(spot + 0.5)
      inside = math.abs(spot - k) < 0.26 and k >= 0 and k < p.bulbs
    end
    if inside then
      local key = top(i) * 256 + k + 1
      local b = boxes[key]
      if not b then
        b = { x, y, z, x, y, z, k }
        boxes[key], order[#order + 1] = b, b
      end
      b[1], b[2], b[3] = math.min(b[1], x), math.min(b[2], y), math.min(b[3], z)
      b[4], b[5], b[6] = math.max(b[4], x), math.max(b[5], y), math.max(b[6], z)
    end
  end
  for _, b in ipairs(order) do
    local r = math.max(b[4] - b[1], 2 * (b[5] - b[2]), 1.1547 * (b[6] - b[3])) / 2
    local new = { (b[1] + b[4]) / 2, (b[2] + b[5]) / 2, (b[3] + b[6]) / 2, r, b[7], p.bright }
    -- one crystal can be made of several, in different colours
    if new[5] < 0 then
      for _, o in ipairs(out) do
        local dx, dy, dz = new[1] - o[1], 2 * (new[2] - o[2]), 1.1547 * (new[3] - o[3])
        if o[5] < 0 and dx * dx + dy * dy + dz * dz < 81 then
          o[3], o[4], new = (o[3] + new[3]) / 2, math.max(o[4], r) + 1, nil
          break
        end
      end
    end
    out[#out + 1] = new
  end
end

local FORMAT = {
  { location = 0, format = "floatvec3" },
  { location = 1, format = "floatvec4" },
  { location = 2, format = "unorm8vec4" },
}
local SPARKS = 3 -- for each light
local halos, sparks, of
local function quads(list, each)
  if #list == 0 then return nil end
  local vertices, map, seed = {}, {}, 0
  for _, l in ipairs(list) do
    local b = l[6] or { 1, 1, 1 }
    for _ = 1, each do
      seed = (seed + 0.618034) % 1
      local n = #vertices
      for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
        vertices[#vertices + 1] = { l[1], l[2], l[3], c[1], c[2], l[4], l[5], b[1] ^ 3, b[2] ^ 3, b[3] ^ 3, seed }
      end
      for _, k in ipairs({ 1, 2, 3, 1, 3, 4 }) do
        map[#map + 1] = n + k
      end
    end
  end
  local mesh = love.graphics.newMesh(FORMAT, vertices, "triangles", "static")
  mesh:setVertexMap(map)
  return mesh
end

local function find(area)
  if of == area then return end
  if halos then halos:release() end
  if sparks then sparks:release() end
  of, halos, sparks = area, nil, nil
  local list = {}
  for _, p in ipairs(area.fluids or {}) do
    local bytes = p.kind == "glow" and area.read(p.file)
    if bytes and #bytes == p.vertices * BYTES + p.corners * 2 then lights(bytes, p, list) end
  end
  halos, sparks = quads(list, 1), quads(list, SPARKS)
end

-- Drawing ----------------------------------------------------------------------------------------------------------------

local shone -- something of it is in this picture, for the bloom
function Glow.draw(all, scene)
  shone = false
  local lg, area, t, any = love.graphics, all.area, scene.t, false
  for _, p in ipairs(area.fluids or {}) do
    any = any or p.kind == "glow" and scene.seen(p)
  end
  if not any then return end
  local how = level()
  if how > 0 and not shaders then
    local ok, made = pcall(compile, scene)
    if ok then
      shaders = made
    else
      Log.warn("mod", "no glow: %s", tostring(made))
      broken, how = true, 0
    end
  end
  local use = how > 0 and shaders.surface or plainly(scene)
  if not use then return end
  -- it stays a moment in each bulb
  local bulb = t / PACE
  local whole, part = math.floor(bulb), bulb % 1
  local beat = { UP * ((whole + part + 0.4 * (part * part * (3 - 2 * part) - part)) % APART), t / BREATH % 1 }
  scene.send(use)
  lg.setShader(use)
  use:send("by", scene.dark)
  if how > 0 then
    use:send("beat", beat)
    use:send("spread", how == 3 and scene.bloom and 1 or 0)
  end
  lg.setDepthMode("less", true)
  lg.setBlendMode("replace", "premultiplied")
  for i, p in ipairs(area.fluids) do
    if p.kind == "glow" and scene.seen(p) then
      if how > 0 then
        use:send("bright", p.bright)
        use:send("bulbs", p.bulbs or 0)
      end
      lg.setColor(p.colour[1], p.colour[2], p.colour[3], 1)
      lg.draw(all.fluids[i])
    end
  end
  lg.setBlendMode("alpha")
  shone = how == 3
  if how == 0 then return end
  find(area)
  if not halos then return end
  use = shaders.halo
  scene.send(use)
  lg.setShader(use)
  lg.setDepthMode("lequal", false)
  lg.setBlendMode("add", "premultiplied")
  lg.setColor(1, 1, 1)
  use:send("by", scene.dark)
  use:send("beat", beat)
  use:send("time", t % 1000)
  use:send("looks", ({ { 3.4, 0.9, 0, 0 }, { 4.6, 1, 0, 0 }, { 4.6, 0.65, 0, 0 } })[how])
  lg.draw(halos)
  if how > 1 then
    use:send("looks", { 1, 1, 1, 0 })
    lg.draw(sparks)
  end
  lg.setBlendMode("alpha")
end

local small, small_w, small_h = {}, 0, 0
local function forget()
  for i = #small, 1, -1 do
    small[i]:release()
    small[i] = nil
  end
end

local function steps(w, h)
  if small[1] and small_w == w and small_h == h then return end
  forget()
  small_w, small_h = w, h
  local formats = love.graphics.getTextureFormats({ canvas = true, readable = true })
  local format = formats.rg11b10f and "rg11b10f" or formats.rgba16f and "rgba16f" or "rgba8"
  w, h = math.ceil(w / 4), math.ceil(h / 4)
  while h >= 8 and #small < 6 do
    local c = love.graphics.newCanvas(w, h, { format = format, dpiscale = 1 })
    c:setFilter("linear", "linear")
    c:setWrap("clamp", "clamp")
    small[#small + 1] = c
    w, h = math.ceil(w / 2), math.ceil(h / 2)
  end
end

function Glow.bloom(scene)
  if not shone then return end
  shone = false
  local lg, canvas = love.graphics, scene.canvas
  local W, H = canvas:getDimensions()
  steps(W, H)
  lg.push("all")
  lg.origin()
  lg.setDepthMode()
  lg.setMeshCullMode("none")
  lg.setColor(1, 1, 1)
  lg.setBlendMode("replace", "premultiplied")
  local function over(from, to, shader, k)
    local w, h = from:getDimensions()
    lg.setShader(shader)
    if shader == shaders.soft then shader:send("step_", { 1 / w, 1 / h }) end
    lg.setColor(k or 1, k or 1, k or 1)
    lg.draw(from, 0, 0, 0, to[1] / w, to[2] / h)
  end
  canvas:setFilter("linear", "linear")
  for i, c in ipairs(small) do
    lg.setCanvas(c)
    over(i == 1 and canvas or small[i - 1], { c:getDimensions() }, i == 1 and shaders.pick or shaders.soft)
  end
  canvas:setFilter("nearest", "nearest")
  lg.setBlendMode("add", "premultiplied")
  for i = #small - 1, 1, -1 do
    lg.setCanvas(small[i])
    over(small[i + 1], { small[i]:getDimensions() }, shaders.soft, 0.85)
  end
  scene.bind()
  over(small[1], { W, H }, shaders.soft, 0.6)
  -- the alpha has said what shines, now it is 1 again
  lg.setShader()
  lg.setColorMask(false, false, false, true)
  lg.setBlendMode("replace", "premultiplied")
  lg.setColor(1, 1, 1, 1)
  lg.rectangle("fill", 0, 0, W, H)
  lg.pop()
  scene.bind()
end

function Glow.leave()
  forget()
  if halos then halos:release() end
  if sparks then sparks:release() end
  of, halos, sparks = nil, nil, nil
end

return Glow
