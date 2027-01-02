-- Digimon in places in 3D (src/ui/landview.lua) as models of a resource pack, in the place of their sprites. They stand in
-- the landscape itself: walls hide them, and they are seen from where the camera is.
--   F.of(content, number, anim)  the model for a sprite of the map, nil: the sprite is to be shown. anim: a pose it has now
--   F.ready(model, frame, atOnce)  its meshes, nil while there was no time to load them yet: it goes bit by bit
--   F.draw(o, all, model, see)  o = who: { dir, walking, pose, ghost, glow, sprite }; see = { eye, page (as the shaders get
--     them), x, y, h = the feet, over, more = { r, g, b } to add, alpha, veil =
--     colour behind walls, t = seconds, way = where it goes, in degrees to the left of the south, nil: as its sprite }
--   F.shade(o, all, see, k)   the shadow under it; k: px in space for a unit, nil: as high as its sprite
--   F.panes()                what is of glass in the things placed so far; true: there was some. Call it after everybody
--   F.thing(content, number)  what a resource pack has for a thing of the map, like a chest: { model, turns, open, lies, glows, ... }
--   F.place(o, all, thing, see)  draws that; see also has slope = { x, y }, how much the ground rises for each px of the picture
local Glb = require("src.glb")
local Land = require("src.land")
local Model = require("src.model")
local Undersea = require("src.ui.undersea")
local Settings = require("src.settings")
local Sprites = require("src.rom.fieldsprites")
local F = {}

-- Directions of the sprites (Sprites.DIRS) as degrees to the left of the south, seen from above; 16 and up are poses
local ROUND = { [0] = 180, [1] = 135, [2] = 90, [3] = 45, [4] = 225, [5] = 270, [6] = 315, [7] = 0 }
-- Most have four pictures for these eight. Who stands about looks to where its picture does, as 5 and 7 show that of 6
local SEEN = { [0] = 135, [1] = 135, [2] = 45, [3] = 45, [4] = 225, [5] = 315, [6] = 315, [7] = 315 }
local POSES = { [16] = { 0 }, [17] = { 0, "cheer" }, [18] = { 135 }, [19] = { 45 }, [20] = { 225 }, [21] = { 315 } }
-- How fast it turns to where it goes, each second, in two stages: between two of the eight directions somebody who walks
-- goes in both by turns, and the model looks between them instead of trembling
local TURNING = 14
local HALT = 0.08 -- seconds without a step until it stands
local CHANGE = 0.14 -- seconds from one animation to the next
local STEPS = { high = 1, medium = 1, low = 2, plain = 2 } -- frames for which the bones stay as they are
local WIDEST = 0.85 -- how far it may reach to a side, for its height as a sprite
local SUN = { -0.517, 0.776, 0.362 } -- where the light of the landscapes comes from: east, up, south
local BEFORE = 3 -- px nearer than they are: no toes in the snow
-- The dark line around them is the model once more, so many px in space larger and farther away: arms before the body get it, too
local RIM, BEHIND = 0.35, 2
local LINE = { 0.09, 0.06, 0.07 }

-- Which model ----------------------------------------------------------------------------------------------------------

-- { [content.modArt] = { [number of a sprite] = model } }: that is a new one when other packs are on
local known = setmetatable({}, { __mode = "k" })
function F.of(content, number, anim)
  local art, bodies = content.modArt and content.modArt.figures, content.modArt and content.modArt.bodies
  if not (art and number and Settings.walkers) then return nil end
  local by = known[content.modArt]
  if not by then
    by = {}
    for id, sp in pairs(content.species) do
      local a = type(sp) == "table" and sp.walker and art[id]
      if a and a.model and a.model.read then by[sp.walker] = by[sp.walker] or a.model end
    end
    for n, a in pairs(bodies or {}) do -- of people
      by[n] = a.model
    end
    known[content.modArt] = by
  end
  if anim and anim >= 16 and bodies and bodies[number] then return nil end -- what people do in scenes only their sprites can
  local model = by[number]
  return model and not model.broken and model or nil
end

function F.thing(content, number)
  local things = content.modArt and content.modArt.things
  local thing = things and number and things[number]
  return thing and not thing.model.broken and thing or nil
end

local SLICE = 0.003 -- seconds of a frame for loading while somebody walks
local turn -- the frame in which something was loaded already
function F.ready(model, frame, atOnce)
  local detail = Settings.lands
  if detail == "plain" or detail == "low" and love._os == "Vita" then detail = "lowest" end
  if not Model.has(model, detail) then
    if turn == frame and not atOnce then return nil end
    turn = frame
    repeat
      if not Model.begin(model, detail, atOnce and 1 or SLICE) then
        model.broken = true
        return nil
      end
    until not atOnce or Model.has(model, detail)
    if not Model.has(model, detail) then return nil end
  end
  return Model.loaded(model, detail)
end

-- Moving ----------------------------------------------------------------------------------------------------------------

local states = setmetatable({}, { __mode = "k" })
local count = 0
local function near(a) return (a + 180) % 360 - 180 end

-- What it does now: the bones, and where it looks
local function state(o, all, model, t, way)
  local pose = o.pose and POSES[o.pose.anim] or o.dir >= 16 and POSES[o.dir]
  local dir = o.pose and o.pose.anim < 16 and o.pose.anim or o.dir
  local round = pose and pose[1] or not o.pose and way or ROUND[dir % 8]
  local names = model.animations
  local name = pose and pose[2] or (o.walking and not o.fixed or dir >= 8 and dir < 16) and "walk" or "stand"
  if not pose and name == "stand" and not (o.behind or o.hero) then round = SEEN[dir % 8] end
  name = names[name] and name or "stand"
  local key = o.behind and not o.away and o.behind or o -- the team is made anew in each place, and goes on as it was
  local s = states[key]
  if not s or s.model ~= all.model then
    count = count + 1
    s = { model = all.model, name = name, at = count * 0.37, round = round, goal = round, t = t, halt = 0, share = 0, frames = 0 }
    s.bones = Glb.bones(all.model)
    states[key] = s
  end
  local dt = math.max(0, math.min(0.1, t - s.t))
  s.t = t
  s.halt = name == "stand" and s.name == "walk" and s.halt + dt or 0
  if s.halt > 0 and s.halt < HALT then name = "walk" end
  if s.name ~= name then
    s.from, s.fromAt, s.share, s.name, s.at = s.name, s.at, 1, name, 0
  end
  s.at, s.share = s.at + dt, math.max(0, s.share - dt / CHANGE)
  local part = 1 - math.exp(-TURNING * dt)
  s.goal = s.goal + near(round - s.goal) * part
  s.round = s.round + near(s.goal - s.round) * part
  if s.frames <= 0 then
    s.frames = STEPS[Settings.lands] or 1
    local a, b = all.model.anims[names[name]], s.from and all.model.anims[names[s.from]]
    local more = { bones = s.bones, share = s.share }
    if b then
      more.from, more.at = names[s.from], s.fromAt % math.max(b.length, 0.01)
    end
    Glb.pose(all.model, names[name], a and s.at % math.max(a.length, 0.01) or 0, more)
  end
  s.frames = s.frames - 1
  return s
end

-- Px in space for a unit of the model, so that it is as high as its sprite
function F.size(o, all)
  local f = Sprites.at(o.sprite, 7, 0)
  local high = (f and Sprites.height(o.sprite, f) or 24) * Land.LIFT
  return math.min(high / math.max(all.tall, 0.001), high * WIDEST / math.max(all.wide, 0.001))
end

-- Drawing ---------------------------------------------------------------------------------------------------------------

local shaders, spot, disc = {}, nil, nil
local VERTEX = [[
  uniform vec4 foot; // on the ground: x, y, height; px in space for a unit
  uniform float rim; // px in space it is larger: the line
  uniform vec4 turned; // sine and cosine; how much nearer it is, and how flat its depth is
  uniform float hold; // how much of what is behind its spot is brought to it: the lid of a chest that stands at a wall
  ONTO
  vec4 position(mat4 all, vec4 v) {
    vec3 p, n, o;
    bend(v, p, n, o);
    o = vec3(o.x * turned.y + o.z * turned.x, o.y, o.z * turned.y - o.x * turned.x);
    p = vec3(p.x * turned.y + p.z * turned.x, p.y, p.z * turned.y - p.x * turned.x) * foot.w;
    normal = vec3(n.x * turned.y + n.z * turned.x, n.y, n.z * turned.y - n.x * turned.x);
    p += normalize(o + vec3(0.0, 0.0001, 0.0)) * rim;
    return onto(all, vec4(foot.x + p.x, foot.y + p.z * 0.5, foot.z + p.y * 0.8660254, 1.0));
  }
]]
local PIXEL = [[
  uniform vec3 sun;
  uniform vec3 more;
  vec4 effect(vec4 colour, Image t, vec2 uv, vec2 at) {
    vec3 n = normalize(normal);
    float light = smoothstep(-0.05, 0.12, dot(n, sun));
    vec3 k = lit(Texel(t, uv).rgb * colour.rgb, light, vec3(0.62, 0.66, 0.82), facing);
    return vec4(wet(clamp(k + more, vec3(0.0), vec3(1.0)), at), colour.a);
  }
]]
-- Shaders of their own, not branches in the one above: where a shader can discard, the graphics chip works out all px that
-- lie behind one another, and the line is mostly hidden behind the figure
local INKED = [[
  uniform vec3 ink;
  vec4 effect(vec4 colour, Image t, vec2 uv, vec2 at) { return vec4(wet(ink, at), colour.a); }
]]
-- every other px in this colour: a figure lies over itself, so it can't be mixed in
local VEILED = [[
  uniform vec3 ink;
  vec4 effect(vec4 colour, Image t, vec2 uv, vec2 at) {
    if (mod(floor(at.x) + floor(at.y), 2.0) < 0.5) discard;
    return vec4(ink, 1.0);
  }
]]

-- The two sides of a cape lie in the same place: the one that looks this way is a little nearer. In front of everything: all
-- of its depth in a slice before the rest. Nearer by so many px: with perspective both z and w change with them
local NEARER = "s.z = (s.z - deep.x * (BY)) * s.w / max(s.w - (BY) * eye.w, 0.01);"
local DEEP = [[
    float away = -((normal.z * side.x - normal.x * side.y) * side.w + normal.y * side.z);
    facing = -away;
    float by = turned.z - 0.5 * away - (rim > 0.0 && away < 0.0 ? 12.0 : 0.0); // a wing seen from its edge would be all black
    vec3 home = foot.xyz - eye.xyz;
    by += hold * max(0.0, into + (2.0 * home.y * side.x - home.x * side.y) * side.w + 1.1547005 * home.z * side.z);
    ]] .. NEARER:gsub("BY", "by") .. [[
    s.z = s.z * turned.w - (1.0 - turned.w) * 0.98 * s.w;]]
local function onto(stand, depth) return (stand:gsub("position", "onto"):gsub("REST", depth)) end

-- stand: the function that brings a point of the area into the picture (src/ui/landview.lua)
local function shader(stand, bones, kind)
  local steps = Model.steps(bones)
  local key = steps .. (kind or Settings.outline == "high" and "+" or "")
  if not shaders[key] then
    local pixel = kind == "line" and Undersea.wets() .. INKED or kind == "veil" and VEILED or Model.light() .. Undersea.wets() .. PIXEL
    shaders[key] = Model.skinned(bones, "varying vec3 normal;\nvarying float facing;", (VERTEX:gsub("ONTO", onto(stand, DEEP))), pixel)
  end
  return shaders[key]
end

-- k: px in space for a unit, a: where it looks
local turned = {}
local function drawn(all, see, bones, k, a)
  local lg = love.graphics
  local before = see.before or BEFORE
  local function use(kind, rim, nearer)
    local on = shader(see.stand, #all.model.joints, kind)
    see.send(on)
    on:send("bones", unpack(bones))
    on:send("foot", { see.x, see.y, see.h, k })
    turned[1], turned[2], turned[3], turned[4] = math.sin(a), math.cos(a), nearer, see.over and 0.1 or 1
    on:send("turned", turned)
    on:send("rim", rim)
    on:send("hold", see.hold or 0)
    lg.setShader(on)
    return on
  end
  local function draw()
    for _, p in ipairs(all) do
      if not (see.parts and p.kind) then
        lg.setColor(p.colour[1], p.colour[2], p.colour[3], see.alpha)
        lg.draw(p.mesh)
      end
    end
  end
  if see.veil then -- what a wall hides is seen through it. First, or it would be hidden by itself, too
    use("veil", 0, before):send("ink", see.veil)
    lg.setDepthMode("greater", false)
    draw()
  end
  local on = use(nil, 0, before)
  on:send("sun", SUN)
  on:send("more", see.more)
  if see.wet then see.wet(on) end
  lg.setDepthMode("lequal", true)
  if see.closed then lg.setMeshCullMode(see.closed) end
  draw()
  if see.closed then lg.setMeshCullMode("none") end
  if Settings.outline ~= "off" then
    local line = use("line", RIM, before - BEHIND)
    line:send("ink", LINE)
    if see.wet then see.wet(line) end
    draw()
  end
end

function F.draw(o, all, model, see)
  local s = state(o, all, model, see.t, see.way)
  drawn(all, see, s.bones, F.size(o, all), math.rad(s.round))
end

local new = love and love.getVersion and love.getVersion() >= 12
function F.shade(o, all, see, k)
  local lg = love.graphics
  spot = spot
    or lg.newShader((new and "#pragma language glsl3\n" or "") .. "varying vec2 far;\n#ifdef VERTEX\nuniform vec4 foot;\n" .. onto(see.stand, (NEARER:gsub("BY", "6.0"))) .. [[
      vec4 position(mat4 all, vec4 v) {
        far = v.xy;
        return onto(all, vec4(foot.x + v.x * foot.w, foot.y + v.y * foot.w * 0.5, foot.z + 0.5, 1.0));
      }
      #endif
      #ifdef PIXEL
      vec4 effect(vec4 c, Image t, vec2 uv, vec2 at) { return vec4(c.rgb, c.a * smoothstep(1.0, 0.55, length(far))); }
      #endif]])
  disc = disc
    or lg.newMesh(new and { { location = 0, format = "floatvec3" } } or { { "VertexPosition", "float", 3 } }, {
      { -1, -1, 0 }, { 1, -1, 0 }, { 1, 1, 0 }, { -1, 1, 0 },
    }, "fan", "static")
  see.send(spot)
  spot:send("foot", { see.x, see.y, see.h, all.wide * (k or F.size(o, all)) * 1.05 })
  lg.setShader(spot)
  lg.setColor(0.05, 0.07, 0.2, 0.42 * see.alpha)
  lg.setDepthMode("lequal", false)
  lg.draw(disc)
end

-- Things ----------------------------------------------------------------------------------------------------------------

-- What glows needs no light and no shadow. The rows of its picture are the time, so light wanders over it and it comes and
-- goes, though the mesh stays as it is
local GLOW = [[
  uniform vec4 foot;
  uniform vec4 turned;
  uniform vec2 slope;
  ONTO
  vec4 position(mat4 all, vec4 v) {
    vec3 p, n, o;
    bend(v, p, n, o);
    p = vec3(p.x * turned.y + p.z * turned.x, p.y, p.z * turned.y - p.x * turned.x) * foot.w;
    float rise = (slope.x * p.x + slope.y * p.z * 0.5) / (1.0 + slope.y);
    return onto(all, vec4(foot.x + p.x, foot.y + p.z * 0.5, foot.z + p.y * 0.8660254 + rise, 1.0));
  }
]]
local GLOWS = [[
  uniform vec2 flow;
  uniform vec4 more; // to add; how much of it is there
  vec4 effect(vec4 colour, Image t, vec2 uv, vec2 at) {
    vec4 k = Texel(t, uv + flow);
    vec2 px = mod(floor(at), 2.0); // half of it there: every other px
    if (k.a * more.a < 0.125 + 0.25 * (px.x * 2.0 + px.y * 3.0 - px.x * px.y * 4.0)) discard;
    return vec4(wet(clamp(k.rgb * colour.rgb + more.rgb, vec3(0.0), vec3(1.0)), at), 1.0);
  }
]]
local glows = {}
local function glowing(stand, bones)
  local steps = Model.steps(bones)
  if not glows[steps] then
    local vertex = GLOW:gsub("ONTO", onto(stand, (NEARER:gsub("BY", "turned.z"))))
    glows[steps] = Model.skinned(bones, "", vertex, Undersea.wets() .. GLOWS)
  end
  return glows[steps]
end

-- Parts of a thing that are of light or of glass: light has no shadow, and moves along its picture as above; where that is
-- empty there is nothing. Glass has a shine that wanders as one walks around it, and is less clear towards its edges.
local PARTS = [[
  uniform float glass;
  uniform float flow;
  uniform vec4 more; // to add; how much of it is there
  vec4 effect(vec4 colour, Image t, vec2 uv, vec2 at) {
    vec4 k = Texel(t, uv + vec2(0.0, flow));
    if (glass < 0.5) {
      if (k.a < 0.5) discard;
      return vec4(wet(clamp(k.rgb + more.rgb, vec3(0.0), vec3(1.0)), at), more.a);
    }
    float edge = 1.0 - clamp(abs(facing), 0.0, 1.0);
    float s = fract((spot.x + spot.y + 26.0 * facing) / 44.0) * 44.0;
    float shine = smoothstep(1.2, 0.0, abs(s - 14.0) - 4.0) + smoothstep(1.2, 0.0, abs(s - 23.0) - 1.2);
    vec3 c = mix(k.rgb * (0.85 + 0.15 * normalize(normal).y), vec3(1.0), 0.45 * shine);
    float a = mix(k.a, 0.9, edge * edge); // no mix() in another one: vcg cannot read that with vitaGL
    a = mix(a, 0.8, 0.45 * shine);
    return vec4(wet(clamp(c + more.rgb, vec3(0.0), vec3(1.0)), at), a * more.a);
  }
]]
local clear = {}
local function parted(stand, bones)
  local steps = Model.steps(bones)
  if not clear[steps] then
    local vertex = VERTEX:gsub("ONTO", onto(stand, DEEP)):gsub("return onto", "spot = vec2(p.x - p.z, p.y);\n    return onto")
    clear[steps] = Model.skinned(bones, "varying vec3 normal;\nvarying float facing;\nvarying vec2 spot;", vertex, Undersea.wets() .. PARTS)
  end
  return clear[steps]
end

local function part(all, see, bones, k, a, thing, kind)
  local lg, on = love.graphics, parted(see.stand, #all.model.joints)
  see.send(on)
  on:send("bones", unpack(bones))
  on:send("foot", { see.x, see.y, see.h, k })
  on:send("turned", { math.sin(a), math.cos(a), see.before or BEFORE, 1 })
  on:send("rim", 0)
  on:send("hold", see.hold or 0)
  on:send("glass", kind == "glass" and 1 or 0)
  on:send("flow", kind == "light" and thing.flow and see.t / thing.flow % 1 or 0)
  on:send("more", { see.more[1], see.more[2], see.more[3], see.alpha })
  if see.wet then see.wet(on) end
  lg.setShader(on)
  lg.setDepthMode("lequal", kind ~= "glass")
  lg.setMeshCullMode("back")
  for _, p in ipairs(all) do
    if p.kind == kind then
      lg.setColor(p.colour[1], p.colour[2], p.colour[3], 1)
      lg.draw(p.mesh)
    end
  end
  lg.setMeshCullMode("none")
end

-- Glass waits until everybody is drawn, or who stands behind it would be drawn over it. In the order they came: far to near
local panes, waiting = {}, 0
function F.panes()
  if waiting == 0 then return false end
  for i = 1, waiting do
    local w = panes[i]
    part(w.all, w.see, w.bones, w.k, w.a, w.thing, "glass")
    w.all, w.bones, w.thing = nil, nil, nil
  end
  waiting = 0
  return true
end

local function wait(all, see, bones, k, a, thing)
  waiting = waiting + 1
  local w = panes[waiting] or { see = { more = {} } }
  panes[waiting] = w
  w.all, w.bones, w.k, w.a, w.thing = all, bones, k, a, thing
  for key, v in pairs(see) do
    if key ~= "more" then w.see[key] = v end
  end
  for i = 1, 3 do
    w.see.more[i] = see.more[i]
  end
end

local things = setmetatable({}, { __mode = "k" }) -- { model, open, since, bones, name, at }
local FLAT = { 0, 0 }

-- The animation of its sprite: that of a pose a script gave it, or of where it looks
local function anim(o) return o.pose and o.pose.anim or o.dir end

-- What it does now. Who comes to a place finds a chest open that has been opened before; else he sees how it opens, and
-- how it closes where it has an animation for that (shuts)
local function pose(o, all, thing, t)
  local now = anim(o)
  local open, s = thing.open[now] or false, things[o]
  if not s then
    s = { open = open, since = -math.huge }
    things[o] = s
  end
  if s.model ~= all.model then
    s.model, s.bones, s.name = all.model, Glb.bones(all.model), nil
  end
  if s.open ~= open then
    s.open, s.since = open, t + (thing.wait[now] or 0)
  end
  local moves = thing.model.animations
  local shuts = not open and moves.open and thing.shuts[now] and (all.model.anims[moves.open] or {}).length or 0
  shuts = math.min(shuts, shuts - t + s.since) -- so much is left until it is closed
  local name = moves[(open or shuts > 0) and "open" or "stand"]
  local length = (all.model.anims[name] or {}).length or 0
  local at = open and math.max(0, math.min(t - s.since, length)) or shuts > 0 and shuts or length > 0.05 and t % length or 0
  if s.name ~= name or s.at ~= at then
    s.name, s.at = name, at
    Glb.pose(all.model, name, at, { bones = s.bones, share = 0 })
  end
  return s.bones
end

function F.place(o, all, thing, see)
  local bones, k = pose(o, all, thing, see.t), thing.model.scale
  local a = math.rad(thing.turns[anim(o)] or ROUND[o.dir % 8])
  if not thing.glows then
    if not thing.bare then F.shade(o, all, see, k) end
    local light, glass = false, false
    for _, p in ipairs(all) do
      light, glass = light or p.kind == "light", glass or p.kind == "glass"
    end
    see.parts = light or glass
    drawn(all, see, bones, k, a)
    if light then part(all, see, bones, k, a, thing, "light") end
    if glass then wait(all, see, bones, k, a, thing) end
    return
  end
  local lg, on = love.graphics, glowing(see.stand, #all.model.joints)
  see.send(on)
  on:send("bones", unpack(bones))
  on:send("foot", { see.x, see.y, see.h, k })
  on:send("turned", { math.sin(a), math.cos(a), see.before or BEFORE, 1 })
  on:send("slope", see.slope or FLAT)
  on:send("flow", { (thing.across or 0) * (o.dir % 8), thing.flow and see.t / thing.flow % 1 or 0 })
  on:send("more", { see.more[1], see.more[2], see.more[3], see.alpha })
  if see.wet then see.wet(on) end
  lg.setShader(on)
  -- What lies on the ground leaves no depth: who stands on it is drawn later, and would lose the feet to it
  lg.setDepthMode("lequal", not thing.lies)
  if thing.lies then lg.setMeshCullMode("back") end
  for _, p in ipairs(all) do
    lg.setColor(p.colour[1], p.colour[2], p.colour[3], 1)
    lg.draw(p.mesh)
  end
  lg.setMeshCullMode("none")
end

return F
