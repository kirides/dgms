-- Digimon of resource packs as 3D models in battle. A model is drawn into a picture of its own, as it is at this moment
-- and as large as the screen needs it, and that takes the place of the picture of the sheet (G.pose in src/gfx.lua). So
-- all that is done with pictures works with it: outlines, turning white, fading. Where the setting "3D models" is off
-- or the graphics chip can't do it, the sheet is shown.
--   model = { read = function(file) -> bytes, high, medium, low, lowest = files, animations = { stand, attack, hurt, special, walk, cheer = names },
--     scale = px of the sheet for a unit of the model, turn, tilt = radians, w, h = of a picture of the sheet, fx, fy =
--     the feet in it }
-- What stands in a landscape itself (src/ui/figures.lua) takes from here:
--   M.loaded(model, detail) -> { { mesh, colour }, ..., model = of src/glb.lua, tall, wide }
--   M.has(model, detail)  is it there already?
--   M.begin(model, detail, seconds)  loads it a little further, one at a time; false: it is no good
--   M.light()  the function lit of a shader, as the setting "outline" wants it
--   M.skinned(count, head, vertex, pixel)  a shader for so many bones: vertex and pixel are its functions; there are INPUT and
--     void bend(vec4 v, out vec3 p, out vec3 n, out vec3 rim): where it is, its normal, and where the line around it goes
local Glb = require("src.glb")
local Log = require("src.log")
local Cache = require("src.cache")
local FixedMesh = require("src.core.fixedmesh")
local M = {}

-- What a level of detail means; the Vita shows the lowest one as "low". zoom: px of the picture for one of the sheet, at most; ticks: for so many sixtieths of a
-- second it stays the same
local LEVELS = {
  lowest = { files = { "lowest", "low", "medium", "high" }, zoom = 2, ticks = 5, msaa = 0 },
  low = { files = { "low", "lowest", "medium", "high" }, zoom = 2, ticks = 3, msaa = 0 },
  medium = { files = { "medium", "high", "low", "lowest" }, zoom = 3, ticks = 2, msaa = 2 },
  high = { files = { "high", "medium", "low", "lowest" }, zoom = 6, ticks = 1, msaa = 4 },
}
-- The dark line around a model: a quarter px of the sheet is the model itself once more, blown up and a little behind it, so
-- that arms before the body get it, too. What looks this way goes far behind it, or a wing seen from its edge would be all
-- black. As much again is drawn around all of it and closes the gaps at sharp edges
local RIM, BEHIND = 0.25, 1.5 -- px of the sheet
local FLAT = 0.4 -- the outline "low" is only drawn around the picture, so wide
local LARGEST = 1024 -- px of a side of a picture
-- Pictures: room for six Digimon in three poses each and some more, so that none has to go while a battle begins. In the
-- emulator of the Vita, what was painted soon after a canvas went was wrong now and then: the wheel lost its ground.
local KEPT = 24
local ROOM = 512 -- px of a side of the canvas all are drawn on, at least: it need not be replaced by a larger one
local SEEN = 16 -- a picture asked for among the last so many may be on the screen
local pictures, layer = {}, nil -- { key, canvas, w, h, msaa, used }
local clock = 0
-- The meshes and textures of so many models stay on the graphics chip, and of all that were seen a moment ago
local MODELS = 18
local numbers, given = setmetatable({}, { __mode = "k" }), 0 -- of the models: never the same twice, unlike tostring(model)
local function numberOf(model)
  if not numbers[model] then
    given = given + 1
    numbers[model] = given
  end
  return numbers[model]
end

-- What a vertex has. LÖVE 12 wants to know it by numbers, LÖVE 11 by names
local FORMAT, INPUT = {}, ""
local new = love and love.getVersion and love.getVersion() >= 12
for i, a in ipairs({
  { "VertexPosition", 3, 0 },
  { "VertexNormal3", 3, 3 },
  { "VertexTexCoord", 2, 1 },
  { "VertexBones", 4, 4 },
  { "VertexWeights", 4, 5 },
  { "VertexRim", 3, 6 }, -- where the line goes from here: M.rims
}) do
  FORMAT[i] = new and { location = a[3], format = "floatvec" .. a[2] } or { a[1], "float", a[2] }
  if a[3] > 2 then
    INPUT = ("%s%s vec%d %s;\n"):format(
      INPUT,
      new and ("layout(location = %d) in"):format(a[3]) or "attribute",
      a[2],
      a[1]
    )
  end
end

-- And a white: LÖVE's shaders always read a colour, and the driver of old phones copies all vertices in each draw call when a
-- mesh has none (src/ui/landview.lua)
if new then FORMAT[#FORMAT + 1] = { location = 2, format = "unorm8vec4" } end

-- A vertex and its normal where the bones have moved them
local BEND = [[
      uniform vec4 bones[%d];
      void bend(vec4 v, out vec3 p, out vec3 way, out vec3 line) {
      vec4 a = vec4(0.0), b = vec4(0.0), c = vec4(0.0);
      int n = int(VertexBones.x + 0.5) * 3;
      a += bones[n] * VertexWeights.x; b += bones[n + 1] * VertexWeights.x; c += bones[n + 2] * VertexWeights.x;
      n = int(VertexBones.y + 0.5) * 3;
      a += bones[n] * VertexWeights.y; b += bones[n + 1] * VertexWeights.y; c += bones[n + 2] * VertexWeights.y;
      n = int(VertexBones.z + 0.5) * 3;
      a += bones[n] * VertexWeights.z; b += bones[n + 1] * VertexWeights.z; c += bones[n + 2] * VertexWeights.z;
      n = int(VertexBones.w + 0.5) * 3;
      a += bones[n] * VertexWeights.w; b += bones[n + 1] * VertexWeights.w; c += bones[n + 2] * VertexWeights.w;
      vec4 q = vec4(v.xyz, 1.0);
      p = vec3(dot(a, q), dot(b, q), dot(c, q));
      way = vec3(dot(a.xyz, VertexNormal3), dot(b.xyz, VertexNormal3), dot(c.xyz, VertexNormal3));
      line = vec3(dot(a.xyz, VertexRim), dot(b.xyz, VertexRim), dot(c.xyz, VertexRim));
    }
]]
-- The graphics chip moves the vertices. count: bones, in steps of eight, since old phones have little room for them. The
-- Vita has room for 64 and takes long to compile a shader, so there it is one for almost all models.
function M.steps(count)
  local step = love._os == "Vita" and 64 or 8
  return math.min(Glb.BONES, math.ceil(count / step) * step)
end

function M.skinned(count, head, vertex, pixel)
  count = M.steps(count)
  local start = new and "#pragma language glsl3\n" or ""
  return love.graphics.newShader(
    ("%s%s\n#ifdef VERTEX\n%s%s%s\n#endif\n#ifdef PIXEL\n%s\n#endif"):format(
      start, head, INPUT, BEND:format(count * 3), vertex, pixel
    )
  )
end

-- The colour in the light, for shaders: lit(colour, light, dark, facing); light: 0 to 1, dark: of the shadow, facing: 1
-- where it looks at us, 0 at its edge. The outline "high" also shades as anime do: a shadow keeps the hue of what it falls on, a narrow warm
-- band lies between it and the light, and the edge in the light is bright.
local PLAIN = "vec3 lit(vec3 c, float light, vec3 dark, float facing) { return c * mix(dark, vec3(1.0), light); }\n"
local ANIME = [[
  vec3 lit(vec3 c, float light, vec3 dark, float facing) {
    vec3 hue = c / max(max(c.r, c.g), max(c.b, 0.05));
    vec3 shade = dark * mix(vec3(0.95), hue, 0.4); // apart: vcg cannot read a mix() in another one with vitaGL
    vec3 k = c * mix(shade, vec3(1.0), light);
    k += c * vec3(0.16, 0.03, -0.03) * (light * (1.0 - light) * 4.0);
    return k + (c * 0.35 + 0.05) * smoothstep(0.6, 0.72, 1.0 - facing) * light;
  }
]]
function M.light() return require("src.settings").outline == "high" and ANIME or PLAIN end

local shaders, edge = {}, nil
local function shader(count)
  count = M.steps(count)
  local light = M.light()
  local key = count .. (light == ANIME and "+" or "")
  shaders[key] = shaders[key]
    or M.skinned(count, "varying vec3 normal;", [[
    uniform vec4 place; // px of the feet, px for a unit, and depth for one
    uniform vec4 turn;  // sine and cosine of the direction and of the tilt
    uniform vec2 rim;   // for the line: how much larger, in units, and how much farther, in depth
    vec3 view(vec3 p) {
      p = vec3(p.x * turn.y + p.z * turn.x, p.y, p.z * turn.y - p.x * turn.x);
      return vec3(p.x, p.y * turn.w - p.z * turn.z, p.y * turn.z + p.z * turn.w);
    }
    vec4 position(mat4 all, vec4 v) {
      vec3 p, n, o;
      bend(v, p, n, o);
      p = view(p);
      normal = view(n);
      p.xy += normalize(view(o) + vec3(0.0, 0.0, 0.0001)).xy * rim.x;
      vec4 s = all * vec4(place.x + p.x * place.z, place.y - p.y * place.z, 0.0, 1.0);
      // the two sides of a cape lie in the same place: the one that looks this way is a little nearer
      s.z = clamp(0.5 - p.z * place.w - normalize(normal).z * 0.002 + rim.y * (normal.z > 0.0 ? 10.0 : 1.0), 0.0, 0.999) * s.w;
      return s;
    }]], ([[
    uniform float ink; // 1: the line
    LIT
    vec4 effect(vec4 colour, Image t, vec2 uv, vec2 at) {
      float light = smoothstep(-0.02, 0.06, dot(normalize(normal), vec3(-0.4216, 0.7027, 0.5731)));
      vec3 c = lit(Texel(t, uv).rgb * colour.rgb, light, vec3(0.66, 0.68, 0.82), normalize(normal).z);
      return vec4(mix(c, vec3(0.09, 0.06, 0.07), ink), 1.0);
    }]]):gsub("LIT", light))
  return shaders[key]
end

-- The dark line around it
local function outline()
  edge = edge
    or love.graphics.newShader([[
    uniform vec2 far;
    vec4 effect(vec4 colour, Image t, vec2 uv, vec2 at) {
      vec4 c = Texel(t, uv);
      float l = Texel(t, uv - vec2(far.x, 0.0)).a;
      float r = Texel(t, uv + vec2(far.x, 0.0)).a;
      float u = Texel(t, uv - vec2(0.0, far.y)).a;
      float d = Texel(t, uv + vec2(0.0, far.y)).a;
      float a = max(c.a, max(max(l, r), max(u, d)));
      vec2 s = far * 0.7; // round corners
      a = max(a, max(max(Texel(t, uv + s).a, Texel(t, uv - s).a), max(Texel(t, uv + vec2(s.x, -s.y)).a, Texel(t, uv - vec2(s.x, -s.y)).a)));
      return vec4((c.rgb + vec3(0.09, 0.06, 0.07) * (a - c.a)) / max(a, 0.001), a);
    }]])
  return edge
end

-- How high it is while it stands, and how far it reaches from its feet to the sides, for most of it: wings and tails stand out. Some hover
local function measured(m, anim)
  local bones, tall, low, far = Glb.pose(m, anim, 0, { bones = Glb.bones(m) }), 0, math.huge, {}
  for _, p in ipairs(m.parts) do
    for i = 1, #p.vertices, 3 do
      local v = p.vertices[i]
      local at = { 0, 0, 0 }
      for k = 1, 4 do
        for r = 1, 3 do
          local b = bones[v[8 + k] * 3 + r]
          at[r] = at[r] + v[12 + k] * (b[1] * v[1] + b[2] * v[2] + b[3] * v[3] + b[4])
        end
      end
      tall, low = math.max(tall, at[2]), math.min(low, at[2])
      if i % 600 == 1 and Glb.pause then Glb.pause() end
      far[#far + 1] = math.sqrt(at[1] * at[1] + at[3] * at[3])
    end
  end
  table.sort(far)
  return tall - 0.6 * math.max(0, low), far[math.ceil(#far * 0.8)] or 0
end

-- At a hard edge a place has several normals. A line that follows them tears there, so all vertices of a place go the same
-- way: the middle of its normals. Not where front and back of a wing lie in the same place.
function M.rims(parts)
  local far = 1e-9
  for _, p in ipairs(parts) do
    for _, v in ipairs(p.vertices) do
      far = math.max(far, math.abs(v[1]), math.abs(v[2]), math.abs(v[3]))
    end
  end
  local fine, sums = 50000 / far, {}
  local function place(v)
    local x, y, z = math.floor(v[1] * fine + 0.5), math.floor(v[2] * fine + 0.5), math.floor(v[3] * fine + 0.5)
    return (x * 131072 + y) * 131072 + z
  end
  for _, p in ipairs(parts) do
    if Glb.pause then Glb.pause() end
    for _, v in ipairs(p.vertices) do
      local k = place(v)
      local s = sums[k]
      if s then
        s[1], s[2], s[3] = s[1] + v[4], s[2] + v[5], s[3] + v[6]
      else
        sums[k] = { v[4], v[5], v[6] }
      end
    end
  end
  for _, p in ipairs(parts) do
    if Glb.pause then Glb.pause() end
    for _, v in ipairs(p.vertices) do
      local s = sums[place(v)]
      local long = math.sqrt(s[1] * s[1] + s[2] * s[2] + s[3] * s[3])
      if s[1] * v[4] + s[2] * v[5] + s[3] * v[6] > 0.2 * long then
        v[17], v[18], v[19] = s[1] / long, s[2] / long, s[3] / long
      else
        v[17], v[18], v[19] = v[4], v[5], v[6]
      end
      v[20], v[21], v[22], v[23] = 1, 1, 1, 1
    end
  end
end

-- The meshes of a file: { model = ..., images = { [key] = image }, tall, wide = units, { mesh, colour }, ... }
local function meshes(model, file)
  local names = {}
  for _, name in pairs(model.animations) do
    names[name] = true
  end
  local images = {}
  local out = { model = Glb.read(model.read(file) or "", names), images = images }
  out.tall, out.wide = measured(out.model, model.animations.stand)
  M.rims(out.model.parts)
  for i, p in ipairs(out.model.parts) do
    if Glb.pause then Glb.pause() end
    local mesh = FixedMesh.mesh(FORMAT, p.vertices, #p.vertices, p.map)
    if p.picture then
      if not images[p.key] then
        if Glb.pause then Glb.pause() end
        local data = love.image.newImageData(love.filesystem.newFileData(p.picture, "model.png"))
        images[p.key] = love.graphics.newImage(data, { mipmaps = true })
        data:release() -- Lua does not know how large it is, and would keep it for long
        images[p.key]:setWrap("repeat", "repeat")
      end
      mesh:setTexture(images[p.key])
    end
    out[i] = { mesh = mesh, colour = p.colour, kind = p.kind }
    p.vertices, p.map, p.picture = nil, nil, nil
  end
  return out
end

local kept = Cache.new(MODELS)
function kept.free(all)
  for _, p in ipairs(all) do
    p.mesh:release()
  end
  for _, image in pairs(all.images) do
    image:release()
  end
end

-- What is there for this level: the key of its meshes, and the file
local function found(model, l)
  for _, name in ipairs(l.files) do
    if model[name] then return numberOf(model) .. ":" .. name, model[name] end
  end
end

local function loaded(model, l)
  local key, file = found(model, l)
  if key then return kept:get(key) or kept:put(key, meshes(model, file)) end
end

function M.loaded(model, detail) return loaded(model, LEVELS[detail]) end
function M.has(model, detail)
  local key = found(model, LEVELS[detail])
  return key ~= nil and kept:get(key) ~= nil
end

local task -- { key, file, co }: the one that is loading
function M.begin(model, detail, seconds)
  local key, file = found(model, LEVELS[detail])
  if not key then return false end
  if not task then task = { key = key, file = file, co = coroutine.create(function() return meshes(model, file) end) } end
  local own = task.key == key -- else another one was begun, and nobody may be asking for it any more: it goes on all the same
  local now = love.timer.getTime
  local stop = now() + seconds
  Glb.pause = function()
    if now() >= stop then coroutine.yield() end
  end
  local ok, all = coroutine.resume(task.co)
  Glb.pause = nil
  if coroutine.status(task.co) ~= "dead" then return true end
  local done = task
  task = nil
  if not ok then
    Log.warn("mod", "3D model %s: %s", done.file, tostring(all))
    return not own
  end
  kept:put(done.key, all)
  return true
end

local function made(w, h, msaa)
  local c = { w = w, h = h, msaa = msaa, used = clock }
  c.canvas = love.graphics.newCanvas(w, h, { msaa = msaa, dpiscale = 1 })
  c.canvas:setFilter("linear", "linear")
  return c
end

-- A canvas of this size: one that is not on the screen any more, or a new one. New ones cost time and, on the Vita,
-- memory that is only free some frames later.
local function canvas(w, h)
  local old, last
  for i, c in ipairs(pictures) do
    if c.w == w and c.h == h and clock - c.used > SEEN and (not old or c.used < old.used) then old = c end
    if not last or c.used < pictures[last].used then last = i end
  end
  if old then return old end
  if #pictures >= KEPT then table.remove(pictures, last).canvas:release() end
  pictures[#pictures + 1] = made(w, h, 0)
  return pictures[#pictures]
end

-- What is nearer, for a canvas of this size. LÖVE can bring one of its own ({ canvas, depth = true }), but throws that
-- away when it was not used for some frames. With Vulkan the next battle was then drawn with one that was gone: no Digimon
-- was seen, or the game crashed. nil: this graphics chip has none that can be made, then it is the one of LÖVE.
local function depthFor(w, h, msaa)
  for _, format in ipairs({ "depth24", "depth16", "depth24stencil8" }) do
    local ok, c = pcall(love.graphics.newCanvas, w, h, { format = format, msaa = msaa, dpiscale = 1, readable = false })
    if ok then return c end
  end
end

-- Where all models are drawn before they get their line: one canvas with room for the largest so far
local function room(w, h, msaa)
  if not layer or layer.w < w or layer.h < h or layer.msaa ~= msaa then
    local old = layer
    w, h = math.max(w, ROOM), math.max(h, ROOM)
    if old and old.msaa == msaa then
      w, h = math.max(w, old.w), math.max(h, old.h)
    end
    layer = made(math.min(LARGEST, math.ceil(w / 64) * 64), math.min(LARGEST, math.ceil(h / 64) * 64), msaa)
    layer.depth = depthFor(layer.w, layer.h, msaa)
    if old then
      old.canvas:release()
      if old.depth then old.depth:release() end
    end
  end
  return layer
end

local function draw(model, all, out, name, back, share, zoom, msaa, line)
  local lg, on = love.graphics, room(out.w, out.h, msaa)
  local anim = model.animations[name] or model.animations.stand
  local a = all.model.anims[anim]
  local s = shader(#all.model.joints)
  s:send("bones", unpack(Glb.pose(all.model, anim, a and a.length * share or 0)))
  local depth = 0.45 * model.scale / math.max(model.w, model.h)
  s:send("place", { (back and model.w - model.fx or model.fx) * zoom, model.fy * zoom, model.scale * zoom, depth })
  local turn = model.turn + (back and math.pi or 0)
  s:send("turn", { math.sin(turn), math.cos(turn), math.sin(model.tilt), math.cos(model.tilt) })
  lg.setCanvas(on.depth and { on.canvas, depthstencil = on.depth } or { on.canvas, depth = true })
  lg.clear(0, 0, 0, 0, true, true)
  s:send("rim", { 0, 0 })
  s:send("ink", 0)
  lg.setShader(s)
  lg.setDepthMode("less", true)
  lg.setBlendMode("replace", "premultiplied")
  for _, p in ipairs(all) do
    lg.setColor(p.colour)
    lg.draw(p.mesh)
  end
  if line == "high" then
    s:send("rim", { RIM / model.scale, BEHIND * 0.45 / math.max(model.w, model.h) })
    s:send("ink", 1)
    for _, p in ipairs(all) do
      lg.draw(p.mesh)
    end
  end
  lg.setDepthMode()
  lg.setCanvas(out.canvas)
  lg.clear(0, 0, 0, 0)
  local e, far = outline(), line == "off" and 0 or math.max(1, zoom * (line == "high" and RIM or FLAT))
  e:send("far", { far / on.w, far / on.h })
  lg.setShader(e)
  lg.setColor(1, 1, 1, 1)
  lg.draw(on.canvas)
end

-- The picture of a model `share` (0 to 1) through a pose that lasts so many ticks, and px of it for one of the sheet;
-- nil: the sheet is to be shown. back: seen from behind; wanted: how many px of the screen one of the sheet has; nil: as the last time
function M.picture(model, name, back, share, ticks, wanted)
  local settings = require("src.settings")
  local detail, line = settings.models, settings.outline
  if detail == "low" and love._os == "Vita" then detail = "lowest" end
  local l = LEVELS[detail]
  if not l or model.broken then return nil end
  wanted = wanted or model.wanted or 1
  model.wanted = wanted
  local fits = math.floor(LARGEST / math.max(model.w, model.h))
  local zoom = math.max(1, math.min(l.zoom, math.ceil(wanted - 0.01), fits))
  local steps = math.max(1, math.floor(ticks / l.ticks))
  local step = math.min(steps - 1, math.floor(share * steps))
  local key = ("%d:%s:%s:%d:%d:%s:%s"):format(numberOf(model), name, tostring(back), step, zoom, detail, line)
  clock = clock + 1
  for _, c in ipairs(pictures) do
    if c.key == key then
      c.used = clock
      return c.canvas, zoom
    end
  end
  love.graphics.push("all")
  love.graphics.reset()
  local ok, out = pcall(function()
    local w, h, all = model.w * zoom, model.h * zoom, loaded(model, l)
    local c = canvas(w, h)
    c.key = nil
    draw(model, all, c, name, back, step / steps, zoom, l.msaa, line)
    c.key, c.used = key, clock
    return c.canvas
  end)
  love.graphics.pop()
  if ok then return out, zoom end
  model.broken = true -- the sheet from now on
  Log.warn("mod", "3D model %s: %s", tostring(model.high or model.medium or model.low or model.lowest), tostring(out))
  return nil
end

return M
