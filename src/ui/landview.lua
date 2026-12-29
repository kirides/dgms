-- Draws a place in 3D: the landscape of an area (src/land.lua) with the light that is painted on its textures already, its
-- sea, and the sprites of everyone as upright pictures in it, so that a wall before them hides them. All of it goes into
-- a canvas of its own with a depth buffer, before the picture of the frame is begun.
--   V.ready(area)        loads what the setting asks for; false when that is not possible
--   V.paint(field)       the picture for this frame; false when that is not possible
--   V.show(field)        draws it over the whole view      V.leave()  frees everything
--   V.under(field, x, y) which px of the place is seen at x, y of the view
local G = require("src.gfx")
local Land = require("src.land")
local Settings = require("src.settings")
local Sprites = require("src.rom.fieldsprites")
local View = require("src.core.view")
local Reuse = require("src.reuse")
local V = {}

local MSAA = { high = 4, medium = 2, low = 0 }
-- Px that everyone is nearer to the eye than the ground at their feet: what of them lies on the ground, like their shadow,
-- would be in it otherwise
local BEFORE = 24
local TALL = 64 -- px, between two points that say how a sprite stands in the depth
local SMOOTH = 0.2 -- of the way to the height of the player in each frame

local new = love and love.getVersion and love.getVersion() >= 12
local FORMAT = new
    and {
      { location = 0, format = "floatvec3" },
      { location = 1, format = "unorm16vec2" },
      { location = 3, format = "unorm8vec4" },
    }
  or { { "VertexPosition", "float", 3 }, { "VertexTexCoord", "unorm16", 2 }, { "VertexNormal4", "byte", 4 } }
local BYTES = 20 -- of a vertex: also its normal, for a light of our own one day

local here -- what is loaded: { area, detail, parts = { { mesh, image, box }, ... } }
local shown -- { canvas, depth, w, h, msaa }
local cast = Reuse.list()

-- x, y: px of the area on the ground without height, z: the height, see Land.look
local STAND = [[
  uniform vec4 eye;  // what it looks at: x, y, height; one through the distance, 0: no perspective
  uniform vec4 page; // px of the canvas: the middle, and for one of the area
  uniform vec2 deep;
  vec4 position(mat4 all, vec4 v) {
    vec3 p = v.xyz - eye.xyz;
    float into = -(1.7320508 * p.y + 0.5773503 * p.z);
    float w = 1.0 + into * eye.w;
    vec4 s = all * vec4(page.x * w + p.x * page.z, page.y * w + (p.y - p.z) * page.z, 0.0, w);
    s.z = deep.x * into + deep.y;
    REST
    return s;
  }
]]
local ground, sea, people
local function shaders()
  if ground then return end
  local head = new and "#pragma language glsl3\n" or ""
  ground = love.graphics.newShader(head .. "#ifdef VERTEX\n" .. STAND:gsub("REST", "") .. [[
    #endif
    #ifdef PIXEL
    uniform float by; // as in G.darker
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      return vec4(max(Texel(t, uv).rgb * c.rgb - by, vec3(0.0)), 1.0);
    }
    #endif]])
  -- Short bright lines that come and go, as in the pictures of the game
  sea = love.graphics.newShader(head .. [[
    #ifdef GL_FRAGMENT_PRECISION_HIGH
    #define FINE highp
    #else
    #define FINE
    #endif
    varying FINE vec2 at;
    #ifdef VERTEX
    ]] .. STAND:gsub("REST", "at = v.xy;") .. [[
    #endif
    #ifdef PIXEL
    uniform float by;
    uniform float time;
    uniform vec3 bright;
    FINE float chance(FINE vec2 c) { return fract(sin(dot(mod(c, 61.0), vec2(12.9898, 78.233))) * 437.585); }
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      FINE vec2 room = vec2(46.0, 34.0);
      FINE float line = floor(at.y / room.y);
      FINE vec2 q = vec2(at.x + 19.0 * mod(line, 2.0) + time * 1.5, at.y);
      FINE vec2 cell = floor(q / room), in_ = q - cell * room;
      float n = chance(cell), m = chance(cell + 17.0);
      vec2 far = abs(in_ - vec2(12.0 + 22.0 * n, 8.0 + 18.0 * m)) / vec2(4.0 + 4.0 * m, 1.3);
      float wave = step(0.45, n) * max(0.0, sin(time * (0.5 + 0.4 * m) + 40.0 * n)) * smoothstep(1.0, 0.6, max(far.x, far.y));
      return vec4(max(mix(c.rgb, bright, wave) - by, vec3(0.0)), c.a);
    }
    #endif]])
  people = love.graphics.newShader(head .. [[
    #ifdef VERTEX
    uniform vec4 stand; // two lines of the canvas, and how deep the sprite is there: line, depth, line, depth
    vec4 position(mat4 all, vec4 v) {
      vec4 s = all * v;
      float a = (ProjectionMatrix * vec4(0.0, stand.x, 0.0, 1.0)).y, b = (ProjectionMatrix * vec4(0.0, stand.z, 0.0, 1.0)).y;
      s.z = clamp(mix(stand.y, stand.w, (s.y / s.w - a) / (b - a)), 0.0, 1.0) * s.w;
      return s;
    }
    #endif
    #ifdef PIXEL
    uniform vec3 more; // brighter, or darker
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      vec4 k = Texel(t, uv) * c;
      return vec4(clamp(k.rgb + more, vec3(0.0), vec3(1.0)), k.a);
    }
    #endif]])
end

-- Loading ---------------------------------------------------------------------------------------------------------------

local function free(all)
  for _, p in ipairs(all and all.parts or {}) do
    p.mesh:release()
    p.image:release()
  end
end

function V.leave()
  free(here)
  here = nil
  if shown then
    shown.canvas:release()
    if shown.depth then shown.depth:release() end
  end
  shown = nil
end

local function part(area, p)
  local bytes = area.read(p.file) or error("there is no file " .. p.file, 0)
  local size = p.vertices * BYTES
  if #bytes ~= size + p.corners * 2 then error(p.file .. ": not as large as area.lua says", 0) end
  local vertices, corners = love.data.newByteData(bytes:sub(1, size)), love.data.newByteData(bytes:sub(size + 1))
  local mesh = love.graphics.newMesh(FORMAT, p.vertices, "triangles", "static")
  mesh:setVertices(vertices)
  mesh:setVertexMap(corners, "uint16")
  vertices:release()
  corners:release()
  local picture = area.read(p.texture) or error("there is no file " .. p.texture, 0)
  local data = love.image.newImageData(love.filesystem.newFileData(picture, p.texture))
  local image = love.graphics.newImage(data, { mipmaps = true })
  data:release()
  image:setFilter("linear", "linear", 4)
  mesh:setTexture(image)
  return { mesh = mesh, image = image, box = p.box }
end

function V.ready(area)
  if not (love.graphics and love.graphics.newMesh) then return false end
  local files, detail = Land.files(area, Settings.lands)
  if here and here.area == area and here.detail == detail then return true end
  V.leave()
  local all = { area = area, detail = detail, parts = {} }
  local ok, why = pcall(function()
    if not files then error("no meshes", 0) end
    shaders()
    Land.height(area, 0, 0)
    for i, p in ipairs(files) do
      all.parts[i] = part(area, p)
    end
  end)
  if not ok then
    free(all)
    Land.fail(area, why)
    return false
  end
  here = all
  return true
end

-- Drawing ---------------------------------------------------------------------------------------------------------------

local function canvas(w, h, msaa)
  if shown and shown.w == w and shown.h == h and shown.msaa == msaa then return shown end
  if shown then
    shown.canvas:release()
    if shown.depth then shown.depth:release() end
  end
  shown = { w = w, h = h, msaa = msaa }
  shown.canvas = love.graphics.newCanvas(w, h, { msaa = msaa, dpiscale = 1 })
  shown.canvas:setFilter("nearest", "nearest")
  -- one of our own, see depthFor in src/model.lua
  for _, format in ipairs({ "depth24", "depth32f", "depth24stencil8", "depth16" }) do
    local ok, c = pcall(love.graphics.newCanvas, w, h, { format = format, msaa = msaa, dpiscale = 1, readable = false })
    if ok then
      shown.depth = c
      break
    end
  end
  return shown
end

-- Where the field looks: the eye, the middle of the canvas, and px of it for one of the area
local function look(field)
  local W, H, zoom, fine = field:frame()
  local cx, cy = field:camera()
  local at = here.area.places[field.index]
  local x, y = field.p.x + at[1], field.p.y + at[2]
  local goal = Land.height(here.area, x, y)
  local h = here.h or goal
  if here.t ~= field.t then h = h + (goal - h) * SMOOTH end
  if math.abs(goal - h) < 0.1 then h = goal end
  here.h, here.t = h, field.t
  local w2, h2 = W / zoom / 2, H / zoom / 2
  local deep = Settings.landView == "deep"
  return Land.look(cx + at[1] + w2, cy + at[2] + h2, deep and h or 0, deep), w2 * fine, h2 * fine, fine, at
end

local function near(box, eye, mx, my, fine)
  if eye.far then return true end
  local w, h = mx / fine, my / fine
  local x, y = eye.x, eye.y - eye.h
  return box[1] < x + w and box[3] > x - w and box[2] < y + h and box[4] > y - h
end

local seaMesh
local function water(area, eye, dark, t)
  local s = area.sea
  if not s then return end
  local lg = love.graphics
  seaMesh = seaMesh
    or lg.newMesh(new and { { location = 0, format = "floatvec3" } } or { { "VertexPosition", "float", 3 } }, 4, "fan", "stream")
  local x, y, h = eye.x, eye.y, s.height
  seaMesh:setVertices({ { x - 6000, y - 5000, h }, { x + 6000, y - 5000, h }, { x + 6000, y + 1200, h }, { x - 6000, y + 1200, h } })
  lg.setShader(sea)
  sea:send("by", dark)
  sea:send("time", t % 1000)
  local c, b = s.colour, s.bright or { 0.62, 0.66, 0.96 }
  sea:send("bright", b)
  lg.setColor(c[1], c[2], c[3], s.alpha or 0.86)
  lg.setDepthMode("lequal", false)
  lg.draw(seaMesh)
end

local function further(a, b)
  if a.depth ~= b.depth then return a.depth < b.depth end
  if a.into ~= b.into then return a.into > b.into end
  return a.nr > b.nr
end

-- draw() with the feet at 0, 0 in px of the place; over: in front of everything
local function upright(eye, mx, my, fine, x, y, h, over, draw)
  local lg = love.graphics
  local sx, sy, s, into = Land.spot(eye, x, y, h)
  local px, py = math.floor(mx + sx * fine + 0.5), math.floor(my + sy * fine + 0.5)
  if over then
    people:send("stand", { 0, 0, 1, 0 })
  else
    local _, ty, _, up = Land.spot(eye, x, y - TALL, h + TALL)
    people:send("stand", { py, Land.depth(eye, into - BEFORE), my + ty * fine, Land.depth(eye, up - BEFORE) })
  end
  lg.origin()
  lg.translate(px, py)
  lg.scale(fine * s)
  draw()
end

local function everyone(field, eye, mx, my, fine, at)
  local lg, area, events = love.graphics, here.area, field.events
  local dim = events.shades and events:shaded("people") or 0
  local function put(o, x, y, over, draw)
    upright(eye, mx, my, fine, x + at[1], y + at[2], Land.height(area, x + at[1], y + at[2]), over, draw)
  end
  local list = Reuse.clear(cast)
  local function add(o, nr)
    local x, y = o.x + at[1], o.y + at[2]
    local e = Reuse.add(list)
    e.o, e.nr, e.over = o, nr, o ~= field.p and field:level(o) == "over"
    e.depth = (e.over and 1000 or 0) + (o.depth or 0)
    e.into = select(4, Land.spot(eye, x, y, Land.height(area, x, y)))
  end
  add(field.p, 1)
  for i, o in ipairs(field.objects) do
    -- some things are part of the landscape
    if not o.hidden and not (area.built and area.built[o.number]) then add(o, i + 1) end
  end
  table.sort(list, further)
  lg.setShader(people)
  lg.setDepthMode("lequal", false)
  G.through = people
  G.darker(dim > 0 and dim or nil)
  if field.target then
    put(nil, field.target.x, field.target.y, false, function()
      lg.setColor(1, 1, 1, 0.6)
      lg.ellipse("line", 0, 0, 6, 3)
    end)
  end
  local walking = field.walking or field.p.walking
  for _, e in ipairs(list) do
    local o = e.o
    put(o, o.x, o.y, e.over, function()
      if o == field.p then
        field:drawPlayer(0, 0, walking)
      else
        field:drawObject(o, o.x, o.y)
      end
    end)
  end
  G.darker()
  local bubbles = require("src.app").content.emotes
  for o, e in pairs(bubbles and events.emotes or {}) do
    local anim = bubbles.anims[e.n]
    if anim and not o.hidden then
      local sp = o == field.p and field:heroSprite() or o ~= field.p and o.sprite or nil
      local x, y = Sprites.corner(sp, sp and Sprites.at(sp, (o == field.p and field.dir or o.dir) % 8, 0))
      put(o, o.x, o.y, true, function() G.fieldSprite(bubbles, e.n, math.min(e.ticks, anim.length - 1), x, y) end)
    end
  end
  for _, p in ipairs(events.effects or {}) do
    if not p.hidden then
      local function draw() G.fieldSprite(p.sprite, p.anim, events.effectTick(p), 0, 0, p.ghost and events.alpha) end
      if p.map then
        put(p, p.x, p.y, true, draw)
      else -- on the screen of the DS, in the middle of ours
        people:send("stand", { 0, 0, 1, 0 })
        lg.origin()
        lg.translate(math.floor(mx + (p.x - 128) * fine), math.floor(my + (p.y - 96) * fine))
        lg.scale(fine)
        draw()
      end
    end
  end
  G.through = nil
end

local function paint(field)
  local lg, area = love.graphics, here.area
  local W, H = field:frame()
  local k = View.density()
  local on = canvas(math.ceil(W * k), math.ceil(H * k), MSAA[here.detail])
  local eye, mx, my, fine, at = look(field)
  local dark = field.events.shades and field.events:shaded("back") or 0
  local clear = area.sea and area.sea.colour or field.back or { 0, 0, 0 }
  lg.setCanvas(on.depth and { on.canvas, depthstencil = on.depth } or { on.canvas, depth = true })
  lg.clear(math.max(0, clear[1] - dark), math.max(0, clear[2] - dark), math.max(0, clear[3] - dark), 1, true, true)
  for _, s in ipairs({ ground, sea }) do
    s:send("eye", { eye.x, eye.y, eye.h, eye.far and 1 / eye.far or 0 })
    s:send("page", { mx, my, fine, 0 })
    s:send("deep", { eye.a, eye.b })
  end
  lg.setShader(ground)
  ground:send("by", dark)
  lg.setDepthMode("less", true)
  lg.setBlendMode("replace", "premultiplied")
  for _, p in ipairs(here.parts) do
    if near(p.box, eye, mx, my, fine) then lg.draw(p.mesh) end
  end
  lg.setBlendMode("alpha")
  water(area, eye, dark, field.t)
  everyone(field, eye, mx, my, fine, at)
  lg.setDepthMode()
end

function V.paint(field)
  if not here or here.area ~= field.land then return false end
  local lg = love.graphics
  lg.push("all")
  lg.reset()
  local ok, why = pcall(paint, field)
  G.through = nil
  lg.pop()
  if not ok then
    Land.fail(here.area, why)
    V.leave()
  end
  return ok
end

function V.show()
  if not shown then return false end
  local k = 1 / View.density()
  love.graphics.setColor(1, 1, 1)
  love.graphics.setBlendMode("replace", "premultiplied")
  love.graphics.draw(shown.canvas, 0, 0, 0, k, k)
  love.graphics.setBlendMode("alpha")
  return true
end

function V.under(field, x, y)
  if not here or here.area ~= field.land then return nil end
  local eye, mx, my, fine, at = look(field)
  local k = View.density()
  local ax, ay = Land.under(here.area, eye, (x * k - mx) / fine, (y * k - my) / fine)
  return ax - at[1], ay - at[2]
end

return V
