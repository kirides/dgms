-- Draws a place in 3D: the landscape of an area (src/land.lua) with the light that is painted on its textures already, its
-- sea, and the sprites of everyone as upright pictures in it, so that a wall before them hides them. All of it goes into
-- a canvas of its own with a depth buffer, before the picture of the frame is begun.
--   V.ready(area, index, x, y, on)   loads what the setting asks for around the player, who is at x, y of place `index`;
--                        on: he has walked there; false when that is not possible
--   V.paint(field)       the picture for this frame; false when that is not possible
--   V.show(field)        draws it over the whole view      V.leave()  frees everything
--   V.under(field, x, y) which px of the place is seen at x, y of the view
--   V.at(field, o)       the other way round for someone, and how large the px are; as it is once a balloon is there
--   V.still(area, detail), V.farm(...), V.release(all)   the picture of a farm, see there
-- With the setting "free camera" the player can look from all sides:
--   V.free(field)        is that so now?     V.turn  { yaw, tilt, zoom }, what is seen
--   V.behind(field)      the same from close behind the player, see "Behind the player"
--   V.steer(field, dt)   buttons and the right stick; also what is left of the way to where the camera should be
--   V.swing(yaw, tilt, zoom)   turns it by so much     V.usual()  back to the view of the game
--   V.heading(field, x, y)     the way on the map for one on the screen
local G = require("src.gfx")
local Frames = require("data.games.frames")
local Land = require("src.land")
local Bc1 = require("src.bc1")
local FixedMesh = require("src.core.fixedmesh")
local Settings = require("src.settings")
local Sprites = require("src.rom.fieldsprites")
local View = require("src.core.view")
local Input = require("src.core.input")
local U = require("data.ui.field")
local Reuse = require("src.reuse")
local Native = require("src.native")
local Figures = require("src.ui.figures")
local Solid = require("src.solid")
local Sky = require("src.ui.sky")
local Fluids = require("src.ui.fluids")
local Glass = require("src.ui.glass")
local Glow = require("src.ui.glow")
local Undersea = require("src.ui.undersea")
local Perf = require("src.perf")
local V = {}

-- Px of the canvas for one of the view. The player can have fewer of them for the 3D picture alone: it is a canvas of its
-- own anyway, and only drawn larger then.
local function density() return View.density() * Settings.landScale end
-- Px that everyone is nearer to the eye than the ground at their feet: what of them lies on the ground, like their shadow,
-- would be in it otherwise. They stand less upright than they are, so that what is low and before them hides their feet, and
-- a wall behind them does not take their heads
local BEFORE, LEAN = 10.5, 0.35
-- With a free camera they stand where they are, only so many px nearer, and what is drawn below their feet lies on the ground
local NEARER, ROW = 2.5, 16
local LIES = "6.0" -- and so many a sprite that lies on the ground
local TALL = 64 -- px, between two points that say how a sprite stands in the depth
local SMOOTH = 0.2 -- of the way to the height of the player in each frame

local new = love and love.getVersion and love.getVersion() >= 12
local FORMAT = new
    and {
      { location = 0, format = "floatvec3" },
      { location = 1, format = "unorm16vec2" },
      { location = 2, format = "unorm8vec4" }, -- the normal in the place of the colour, see COLOUR
    }
  or { { "VertexPosition", "float", 3 }, { "VertexTexCoord", "unorm16", 2 }, { "VertexNormal4", "byte", 4 } }
-- Of what stands about many times and shares its texture, like trees: with its light instead. Half of it, and an alpha of 0
local LIT = new
    and {
      { location = 0, format = "floatvec3" },
      { location = 1, format = "unorm16vec2" },
      { location = 2, format = "unorm8vec4" },
    }
  or { { "VertexPosition", "float", 3 }, { "VertexTexCoord", "unorm16", 2 }, { "VertexColor", "byte", 4 } }
-- LÖVE's shaders always read a colour. For a mesh without one, the driver of old phones (Adreno 306) makes a copy of all
-- vertices in each draw call: 1.8 ms instead of 0.2. So the normal, with an alpha of 1, is given as the colour and ignored.
local COLOUR = new and "VaryingColor = VertexColor.a > 0.5 ? ConstantColor : VertexColor * ConstantColor;" or ""
local BYTES = 20 -- of a vertex: also its normal, for a light of our own one day

-- Free camera: degrees and times. Lower than the first only where there is a sky.
local TILT, ZOOM = { 20, 75 }, { 0.6, 2.5 }
local SPEED = { yaw = 130, tilt = 60 } -- degrees a second
local QUICK = 14 -- how soon the camera is where it should be, each second
local VEIL = { 0.16, 0.2, 0.42, 0.55 } -- of the player behind a wall, and how much of it is seen

local CLOSE = 260 -- px: parts so near are as fine as they should be before one sees them

local here -- what is loaded: { area, detail, parts = { { mesh, image, level, spec = its entry in area.lua }, ... } }
local shown -- { canvas, depth, w, h, msaa }
local cast = Reuse.list()
local stood = setmetatable({}, { __mode = "k" }) -- where everyone was and how high, see Land.stand
local function height(o, x, y)
  local was = stood[o]
  if not was then
    was = {}
    stood[o] = was
  end
  return Land.stand(here.area, was, x, y)
end
-- The player comes to a place at its edge, often a little beside the ground
local function feet(field, x, y)
  local p, map = field.p, field.map
  if not (p and map and map.blocked) or not Land.fresh(stood[p], x, y) then return height(p, x, y) end
  stood[p] = Land.enter(here.area, x, y, function(dx, dy) return not map.blocked(p.x + dx, p.y + dy) end)
  return height(p, x, y)
end

-- x, y: px of the area on the ground without height, z: the height, see Land.look
local STAND = [[
  uniform vec4 eye;  // what it looks at: x, y, height; one through the distance, 0: no perspective
  uniform vec4 page; // px of the canvas: the middle, and for one of the area
  uniform vec2 deep;
  uniform vec4 side; // cos and sin of the turn around it, sin and cos of how far from above
  vec4 position(mat4 all, vec4 v) {
    vec3 p = v.xyz - eye.xyz;
    float up = 1.1547005 * p.z;
    vec2 r = vec2(p.x * side.x + 2.0 * p.y * side.y, 2.0 * p.y * side.x - p.x * side.y);
    float into = -(r.y * side.w + up * side.z);
    float w = 1.0 + into * eye.w;
    vec4 s = all * vec4(page.x * w + r.x * page.z, page.y * w + (r.y * side.z - up * side.w) * page.z, 0.0, w);
    s.z = deep.x * into + deep.y;
    REST
    return s;
  }
]]
local HEAD = new and "#pragma language glsl3\n" or ""
local ground, bare, holed, lid, sea, fall, people, lying
local function shaders()
  if ground then return end
  local head = HEAD
  ground = love.graphics.newShader(head .. "#ifdef VERTEX\n" .. STAND:gsub("REST", COLOUR) .. [[
    #endif
    #ifdef PIXEL
    uniform float by; // as in G.darker
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      return vec4(max(Texel(t, uv).rgb * c.rgb * (2.0 - c.a) - by, vec3(0.0)), 1.0);
    }
    #endif]])
  -- For parts whose faces have their colour in the vertices
  bare = love.graphics.newShader(head .. "#ifdef VERTEX\n" .. STAND:gsub("REST", COLOUR) .. [[
    #endif
    #ifdef PIXEL
    uniform float by;
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      return vec4(max(c.rgb * (2.0 - c.a) - by, vec3(0.0)), 1.0);
    }
    #endif]])
  -- The same with a hole around the player: what stands before him and is higher than his feet is left out there, with a
  -- soft edge of single dots
  holed = love.graphics.newShader(head .. "varying vec2 before;\n#ifdef VERTEX\nuniform vec2 feet;\n" .. STAND:gsub("REST", COLOUR .. "before = vec2(r.y, v.z) - feet;") .. [[
    #endif
    #ifdef PIXEL
    uniform float by;
    uniform vec3 hole; // px of the canvas: the middle, and how far
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      if (before.x > 4.0 && before.y > 10.0) {
        float far = length((p - hole.xy) * vec2(1.0, 0.8)) / hole.z;
        if (far < 0.75 + 0.25 * fract(dot(floor(p), vec2(0.7548777, 0.5698403)))) discard;
      }
      return vec4(max(Texel(t, uv).rgb * c.rgb * (2.0 - c.a) - by, vec3(0.0)), 1.0);
    }
    #endif]])
  -- Only a depth, the same everywhere
  lid = love.graphics.newShader(head .. [[
    #ifdef VERTEX
    uniform float z;
    vec4 position(mat4 all, vec4 v) {
      vec4 s = all * v;
      s.z = z * s.w;
      return s;
    }
    #endif
    #ifdef PIXEL
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return c; }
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
    ]] .. STAND:gsub("REST", COLOUR .. "at = v.xy;") .. [[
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
  -- What runs down, water or lava: bands with teeth, each column of them a little further than the next
  fall = love.graphics.newShader(head .. [[
    #ifdef GL_FRAGMENT_PRECISION_HIGH
      #define FINE highp
    #else
      #define FINE
    #endif
    varying FINE vec2 at;
    #ifdef VERTEX
    ]] .. STAND:gsub("REST", COLOUR .. "at = VertexTexCoord.xy * 1024.0;") .. [[
    #endif
    #ifdef PIXEL
    uniform float by;
    uniform float time;
    uniform vec3 bright;
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      FINE float column = floor(at.x / 8.0);
      float n = fract(sin(mod(column, 53.0) * 12.9898) * 437.585);
      float tooth = abs(fract(at.x / 8.0) - 0.5) * 2.0;
      FINE float down = at.y + 5.0 * tooth + 7.0 * n - time * 48.0;
      float band = abs(fract(down / 18.0) - 0.5) * 2.0;
      float streak = abs(fract(down / 61.0 + n) - 0.5) * 2.0;
      float k = 0.65 * smoothstep(0.35, 0.65, band) + 0.35 * smoothstep(0.55, 0.8, streak);
      return vec4(max(mix(c.rgb, bright, k) - by, vec3(0.0)), 1.0);
    }
    #endif]])
  -- A sprite that lies on the ground, like an arrow: each of its px on the spot of the ground that it covers in the picture
  local spread = STAND:gsub("vec3 p = v.xyz", [[vec4 g = TransformMatrix * v;
    all = ProjectionMatrix;
    float h = spot.z + dot(slope, g.xy);
    v = vec4(spot.xy + g.xy + vec2(0.0, h), h, 1.0);
    vec3 p = v.xyz]]):gsub("REST", "s.z = (s.z - deep.x * " .. LIES .. ") * s.w / max(s.w - " .. LIES .. " * eye.w, 0.01);")
  lying = love.graphics.newShader(head .. "#ifdef VERTEX\nuniform vec3 spot;\nuniform vec2 slope;\n" .. spread .. [[
    #endif
    #ifdef PIXEL
    uniform vec3 more;
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      vec4 k = Texel(t, uv) * c;
      return vec4(clamp(k.rgb + more, vec3(0.0), vec3(1.0)), k.a);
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
    uniform vec4 veil; // only its outline in this colour
    uniform vec2 part; // a line of the canvas, and 1: only what is above it, -1: only what is below, 0: all
    ]] .. Undersea.wets() .. [[
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      vec4 k = Texel(t, uv) * c;
      k.a *= step(0.0, part.y * (part.x - p.y));
      k.rgb = wet(clamp(k.rgb + more, vec3(0.0), vec3(1.0)), p);
      return veil.a > 0.0 ? vec4(veil.rgb, k.a * veil.a) : k;
    }
    #endif]])
end

local function freed()
  if shown and shown.canvas then
    shown.canvas:release()
    if shown.depth then shown.depth:release() end
  end
  shown = nil
end

-- Loading ---------------------------------------------------------------------------------------------------------------

-- Each part of an area is there in one level of detail, which one depends on how far away it is (Land.wanted). So a large
-- area takes hardly more memory than a small one. The files are read and unpacked on a thread, and one part keeps what it
-- has until its next level is ready.
local WORK = [[
require("love.filesystem")
require("love.data")
require("love.image")
local todo, over = ...
local function read(s)
  local file = assert((love.filesystem.openFile or love.filesystem.newFile)(s.path, "r"))
  if not file:isOpen() then assert(file:open("r")) end
  if s.at then file:seek(s.at) end
  local bytes = s.at and file:read(s.bytes) or file:read()
  file:close()
  return s.deflated and love.data.decompress("string", "deflate", bytes) or bytes
end
while true do
  local job = todo:demand()
  if not job then return end
  local ok, a, b, c = pcall(function()
    local bytes = read(job.mesh)
    if #bytes ~= job.size + job.corners then error("not as large as area.lua says", 0) end
    local pixels
    if job.picture then
      pixels = read(job.picture)
      if job.first then pixels = require("src.bc1").first(pixels) end
      local picture = love.filesystem.newFileData(pixels, job.name)
      pixels = job.packed and love.image.newCompressedData(picture) or love.image.newImageData(picture)
    end
    return love.data.newByteData(bytes:sub(1, job.size)), love.data.newByteData(bytes:sub(job.size + 1)), pixels
  end)
  over:push(ok and { true, a, b, c } or { false, tostring(a) })
end
]]
local FIRST = false -- see Bc1.first
if love ~= nil and love._os == "Vita" then
  local ok, power = pcall(require, "vita.power")
  FIRST = not (ok and type(power) == "table" and power.mipmaps)
end
local worker, todo, over -- worker: false where there are no threads
local job -- the one that is on its way: { area, i, level, got }

local function begin()
  if worker ~= nil then return worker end
  worker = false
  if love.thread and love._os ~= "Web" then
    local ok, made = pcall(function()
      local t = love.thread.newThread(WORK)
      todo, over = love.thread.newChannel(), love.thread.newChannel()
      return t:start(todo, over) ~= false and t
    end)
    worker = ok and made or false
  end
  return worker
end

-- Graphics chips can read a texture as BC1 (.dds) or ETC1 (.ktx), which takes an eighth of the room and need not be
-- unpacked. It has a little less colour, so only small devices take it (Settings.compress). Many phones know only ETC1.
local KINDS = { dds = "DXT1", ktx = "ETC1" }
local packs
local function texture(p)
  if p.compressed and Settings.compress then
    if packs == nil then
      local lg = love.graphics
      packs = lg.getTextureFormats and lg.getTextureFormats({ canvas = false }) or lg.getImageFormats()
    end
    local kind = KINDS[p.compressed:match("%.(%w+)$")]
    if kind and packs[kind] then return p.compressed, kind end
  end
  return p.texture, false
end

-- Parts can have the same texture: it is there once, and goes with the last of them. Without an image: nil where there is none
local function hold(all, name, image)
  all.images = all.images or {}
  local h = all.images[name]
  if not h then
    if not image then return nil end
    h = { image = image, name = name, from = all.images, count = 0 }
    all.images[name] = h
  elseif image and image ~= h.image then
    image:release()
  end
  h.count = h.count + 1
  return h
end

local function letgo(h)
  h.count = h.count - 1
  if h.count > 0 then return end
  h.image:release()
  h.from[h.name] = nil
end

local function release(p)
  if p.mesh then
    p.mesh:release()
    letgo(p.held)
  end
  p.mesh, p.held, p.level = nil, nil, nil
end

local function free(all)
  for _, p in ipairs(all and all.parts or {}) do
    release(p)
  end
  for _, mesh in ipairs(all and all.fluids or {}) do
    mesh:release()
  end
  for _, mesh in ipairs(all and all.films or {}) do
    mesh:release()
  end
  if all then all.fluids, all.films = nil, nil end
end

V.STAYS = not ({ Vita = true, Android = true, iOS = true, Web = true })[love and love._os or ""]
-- index: the place one is in now. While the player has 3D switched off there, a PC keeps it: it is back at once then
function V.leave(index)
  if here and V.STAYS and index and Settings.lands == "off" and here.area.places[index] then return end
  local was = here and here.area
  free(here)
  here = nil
  Sky.leave()
  Fluids.left()
  Glow.leave()
  Undersea.leave()
  if was then was.solid = nil end
  freed()
end

local function meshOf(p, vertices, corners)
  local mesh = FixedMesh.mesh((p.lit or p.plain) and LIT or FORMAT, vertices, p.vertices, corners)
  vertices:release()
  corners:release()
  return mesh
end

local function imageOf(data)
  local image = love.graphics.newImage(data, { mipmaps = true })
  data:release()
  image:setFilter("linear", "linear", 4)
  return image
end

local function take(part, p, level, mesh, held)
  release(part)
  mesh:setTexture(held.image)
  part.mesh, part.held, part.level, part.spec = mesh, held, level, p
end

local function shape(area, p)
  local bytes = area.read(p.file) or error("there is no file " .. p.file, 0)
  local size = p.vertices * BYTES
  if #bytes ~= size + p.corners * 2 then error(p.file .. ": not as large as area.lua says", 0) end
  return meshOf(p, love.data.newByteData(bytes:sub(1, size)), love.data.newByteData(bytes:sub(size + 1)))
end

-- What flows is small, and there in one level only
local function fluids(all)
  if not all.films and Fluids.wanted(all.detail) then
    all.films = {}
    for i, p in ipairs(all.area.films or {}) do
      all.films[i] = shape(all.area, p)
    end
  end
  if all.fluids then return end
  all.fluids = {}
  for i, p in ipairs(all.area.fluids or {}) do
    all.fluids[i] = shape(all.area, p)
  end
end

-- At once, while it is dark anyway or where there are no threads
local function load(all, i, level)
  local area, p = all.area, Land.level(all.area, i, level)
  local name, packed = texture(p)
  local held = hold(all, name)
  if not held then
    local pixels = area.read(name) or error("there is no file " .. name, 0)
    if packed == "DXT1" and FIRST then pixels = Bc1.first(pixels) end
    local picture = love.filesystem.newFileData(pixels, name)
    held = hold(all, name, imageOf(packed and love.image.newCompressedData(picture) or love.image.newImageData(picture)))
  end
  take(all.parts[i], p, level, shape(area, p), held)
end

local function drop(got)
  for k = 2, 4 do
    if got[1] and got[k] then got[k]:release() end
  end
end

-- What only the camera behind the player sees is there only with it
local function needless(p) return p.behind and Settings.landView ~= "behind" end

-- The next piece of work for the parts that should be finer or simpler, once for each frame. Nothing here takes long: a
-- mesh, or a texture, or a new job for the thread.
local function stream(all, x, y)
  if job then
    if not job.got then
      job.got = over:pop()
      if not job.got then return end
    end
    local got = job.got
    if job.all ~= all or all ~= here then
      if job.mesh then
        job.mesh:release()
        got[2], got[3] = nil, nil
      end
      drop(got)
      if job.held then letgo(job.held) end
      job = nil
    elseif not got[1] then
      if job.held then letgo(job.held) end
      job = nil
      error(got[2], 0)
    elseif not job.mesh then
      job.mesh = meshOf(job.spec, got[2], got[3])
    else
      take(all.parts[job.i], job.spec, job.level, job.mesh, job.held or hold(all, job.name, imageOf(got[4])))
      job = nil
    end
    return
  end
  local area, best, far, level = all.area, nil, math.huge, nil
  for i, part in ipairs(all.parts) do
    local want = Land.wanted(area, i, all.detail, x, y, part.level)
    if want ~= part.level and not needless(part.spec) then
      local d = Land.far(part.spec.box, x, y)
      if d < far then
        best, far, level = i, d, want
      end
    end
  end
  if not best then return end
  local p = Land.level(area, best, level)
  local name, packed = texture(p)
  local mesh, picture = area.source and area.source(p.file), area.source and area.source(name)
  if not (mesh and picture and begin()) then return load(all, best, level) end
  local held = hold(all, name)
  todo:push({
    mesh = mesh,
    picture = not held and picture or nil,
    name = name,
    packed = packed,
    first = packed == "DXT1" and FIRST,
    size = p.vertices * BYTES,
    corners = p.corners * 2,
  })
  job = { all = all, i = best, level = level, spec = p, name = name, held = held }
end

-- Everything there is something of, and what is near as it should be. The rest gets finer while one plays.
local function arrive(all, x, y)
  for i, part in ipairs(all.parts) do
    local p = Land.level(all.area, i, all.detail)
    local near = Land.far(p.box, x, y)
    if (not part.mesh or near == 0) and not needless(p) then
      local level = near < CLOSE and all.detail or all.detail == "plain" and "plainer" or all.area.far and "far" or "lowest"
      level = select(2, Land.level(all.area, i, level))
      if part.level ~= level then load(all, i, level) end
    end
  end
end

-- index, x, y: where the player is; on: he came walking
function V.ready(area, index, x, y, on)
  if not (love.graphics and love.graphics.newMesh) then return false end
  local detail, at = Settings.lands, area.places[index]
  if here and here.area == area and here.detail == detail and on then
    Sky.ready(area, detail, index)
    return true
  end
  if here and here.area ~= area then V.leave() end
  local all = here or { area = area, parts = {} }
  all.detail = detail
  if not on then -- nobody walks yet, there is time to load
    all.fresh, all.h = true, nil
  end
  local ok, why = pcall(function()
    local files = Land.files(area, detail)
    if not files then error("no meshes", 0) end
    shaders()
    Land.height(area, 0, 0)
    for i, p in ipairs(files) do
      all.parts[i] = all.parts[i] or { spec = p }
    end
    fluids(all)
    Sky.ready(area, detail, index)
    Fluids.ready(area, detail, HEAD, STAND, COLOUR)
    arrive(all, x + at[1], y + at[2])
  end)
  if not ok then
    free(all)
    here = nil
    Land.fail(area, why)
    return false
  end
  here = all
  return true
end

-- What is loaded: { level, bytes of the mesh, of its texture unless another has it too } for each part, for tests and measurements
function V.loaded()
  local out, seen = {}, {}
  for i, p in ipairs(here and here.parts or {}) do
    local image, size = p.held and p.held.image, 0
    if image and not seen[image] then
      local w, h = image:getDimensions()
      local small = image:getMipmapCount() > 1 and 4 / 3 or 1
      size = w * h * small * (image:getFormat() == "DXT1" and 0.5 or 4)
      seen[image] = true
    end
    out[i] = { p.level, p.spec.vertices * BYTES + p.spec.corners * 2, size }
  end
  return out, job ~= nil
end

-- Drawing ---------------------------------------------------------------------------------------------------------------

local function canvas(w, h, msaa)
  if shown and shown.canvas and shown.w == w and shown.h == h and shown.msaa == msaa then return shown end
  freed()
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

-- On phones the picture is drawn right into the window where nothing needs it as a canvas, see View.direct: a canvas costs
-- their graphics chips a round through the memory
local DIRECT = love and (love._os == "Android" or love._os == "iOS")
local function straight(field)
  if not DIRECT or not View.direct or Settings.landScale ~= 1 or field.pane or Settings.msaa > 0 then return false end
  if Fluids.strong() or Undersea.on(here.area) then return false end
  local W, H = field:frame()
  local w, h, flags = love.window.getMode()
  local k = density()
  return flags.depth and flags.depth ~= 0 and math.abs(W * k - w) < 1 and math.abs(H * k - h) < 1
end

local function bind(on)
  if not on.canvas then return love.graphics.setCanvas() end
  love.graphics.setCanvas(on.depth and { on.canvas, depthstencil = on.depth } or { on.canvas, depth = true })
end

-- Free camera ------------------------------------------------------------------------------------------------------------

V.turn = { yaw = 0, tilt = 30, zoom = 1 }
local goal = { yaw = 0, tilt = 30, zoom = 1 }
local function clamp(v, range) return math.max(range[1], math.min(range[2], v)) end

function V.behind(field) return field.land ~= nil and not field.pane and Settings.landView == "behind" end
function V.free(field) return field.land ~= nil and not field.pane and Settings.landView == "free" or V.behind(field) end

-- Behind the player: the eye is so many px of space away from his shoulders and looks along the ground, with a wide lens.
-- A wall in between brings it nearer. It turns after him by itself while he walks and nobody turns it.
local BY_HIM = { away = 150, up = 23, lens = 0.95, low = 0.58, near = 5, farthest = 12000, tilt = { -8, 60 }, usual = 14, zoom = { 0.6, 2 } }
local WALL = { skin = 5, least = 16, beside = 7, back = 3 } -- px: before a wall, at least, to each side; how soon it goes back
local AFTER, WAITS = 55, 1.2 -- degrees a second, and seconds after the last turn by hand
local rest, distance = 0, nil
local function limits()
  if Settings.landView == "behind" then return BY_HIM end
  return { tilt = here and here.area.sky and { 6, TILT[2] } or TILT, zoom = ZOOM, usual = 30 }
end

function V.swing(yaw, tilt, zoom)
  local l = limits()
  if yaw ~= 0 or tilt ~= 0 then rest = WAITS end
  goal.yaw, goal.tilt, goal.zoom = goal.yaw + yaw, clamp(goal.tilt + tilt, l.tilt), clamp(goal.zoom * (zoom or 1), l.zoom)
end

-- To the back of the player
local function after(field)
  local way = field.way or 180
  goal.yaw = goal.yaw + (180 - way - goal.yaw + 180) % 360 - 180
end

function V.usual()
  -- the short way round
  goal.yaw, goal.tilt, goal.zoom = math.floor(goal.yaw / 360 + 0.5) * 360, limits().usual, 1
end

function V.steer(field, dt)
  local t = V.turn
  if not V.free(field) then
    goal.yaw, goal.tilt, goal.zoom = 0, 30, 1
    t.yaw, t.tilt, t.zoom = 0, 30, 1
    V.close = nil
    return
  end
  local close = V.behind(field)
  if close ~= V.close then
    V.close, distance = close, nil
    V.usual()
    if close then after(field) end
    t.yaw, t.tilt, t.zoom = goal.yaw, goal.tilt, goal.zoom
  end
  local left, right = Input.isDown("tab_prev"), Input.isDown("tab_next")
  local x, y = Input.second()
  if left and right then
    V.usual()
    if close then after(field) end
  else
    V.swing(((right and 1 or 0) - (left and 1 or 0) + x) * SPEED.yaw * dt, y * SPEED.tilt * dt)
  end
  rest = math.max(0, rest - dt)
  if close and rest == 0 and field.walking and field.way then
    goal.yaw = goal.yaw + math.sin(math.rad(180 - field.way - goal.yaw)) * AFTER * dt
  end
  local by = 1 - math.exp(-QUICK * dt)
  for k, v in pairs(goal) do
    t[k] = math.abs(v - t[k]) < 0.001 and v or t[k] + (v - t[k]) * by
  end
end

function V.heading(field, x, y)
  if V.behind(field) then return Land.along(V.turn, x, y) end
  if not V.free(field) or math.abs(math.sin(math.rad(V.turn.yaw / 2))) < 0.02 then return nil end
  return Land.steer(V.turn, x, y)
end

-- How near the eye has to be so that nothing is between it and the player: to the middle of the view and to its corners.
-- some: only one of the corners, the others are as they were in the frames before
local corners = { 1, 1, 1, 1, at = 0 }
local function room(turn, more, x, y, h, away, place, feet, some)
  local area = here.area
  area.solid = area.solid or Solid.new(area, x, y + h)
  Solid.more(area.solid, here.fresh and 0.05 or 0.002) -- what is near counts as soon as it is there
  local yaw, tilt = math.rad(turn.yaw), math.rad(turn.tilt + more)
  local cos, sin, down, flat = math.cos(yaw), math.sin(yaw), math.sin(tilt), math.cos(tilt)
  local fx, fy, fz, least = x, 2 * (y + h), Land.LIFT * h, 1
  local ex, ey, ez = fx - sin * flat * away, fy + cos * flat * away, fz + down * away
  if feet then -- they are to be seen too
    local up = BY_HIM.up - 6
    least = Solid.free(area.solid, fx, fy, fz - Land.LIFT * up, ex, ey, ez, place)
  end
  if some then corners.at = corners.at % 4 + 1 end
  for i = 0, feet and 0 or 4 do
    local a = i > 0 and (i % 2 * 2 - 1) * WALL.beside or 0
    local b = i > 0 and (i > 2 and 1 or -1) * WALL.beside * 0.6 or 0
    -- to the right of the view, and up in it
    local rx, ry, rz = cos * a + sin * down * b, sin * a - cos * down * b, flat * b
    local free = some and i > 0 and i ~= corners.at and corners[i] or Solid.free(area.solid, fx, fy, fz, ex + rx, ey + ry, ez + rz, place)
    if i > 0 then corners[i] = free end
    least = math.min(least, free)
  end
  return least >= 1 and away or math.max(WALL.least, least * away - WALL.skin)
end

-- With a wall right behind him the eye rises until there is enough room, if that helps
local RISE = { by = { 0, 14, 28, 42 }, enough = 0.55, soon = 2.5 } -- degrees; of the usual way; how soon
local LOOKS = 12 -- frames from one look for room to the next; each of the ways is looked at in a frame of its own
local risen, rises, looks, ways = 0, 0, 0, { at = 0, best = 0, most = 0 }
local function rise(turn, x, y, h, away, place, dt)
  local fresh = here.fresh or not distance
  looks = looks - 1
  if looks > 0 and not fresh then
    risen = risen + (rises - risen) * math.min(1, RISE.soon * dt)
    return
  end
  if fresh then ways.at = 0 end
  repeat
    if ways.at == 0 then ways.best, ways.most = 0, 0 end
    ways.at = ways.at + 1
    local more, over = RISE.by[ways.at], ways.at == #RISE.by
    if turn.tilt + more > BY_HIM.tilt[2] then
      over = true
    else
      local free = room(turn, more, x, y, h, away, place, more > 0)
      if free > ways.most * 1.15 then ways.best, ways.most = more, free end
      over = over or free >= away * RISE.enough
    end
    if over then
      rises, ways.at, looks = ways.most < away * RISE.enough and 0 or ways.best, 0, LOOKS
    end
  until over or not fresh
  if fresh then
    risen = rises
  else
    risen = risen + (rises - risen) * math.min(1, RISE.soon * dt)
  end
end

-- Nothing in the way moves, so there is room as before while the player and the camera stay as they are: that takes 1 to 2 ms
-- on old phones. Not before all walls are there.
local was = {}
local function same(...)
  local all = here.area.solid and here.area.solid.ready and not here.fresh
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if was[i] ~= v then all, was[i] = false, v end
  end
  return all
end

-- He comes through a door, with the wall it is in right behind him: then the eye starts at his side, where there is more room.
-- When he walks on it goes behind him as always
local ASIDE = { by = { 25, -25, 50, -50, 75, -75 }, enough = 0.45, better = 1.3 }
local function aside(t, x, y, h, want, place)
  local usual = t.yaw
  local most, best = room(t, risen, x, y, h, want, place), usual
  if most >= want * ASIDE.enough then return end
  for _, by in ipairs(ASIDE.by) do
    t.yaw = usual + by
    local free = room(t, risen, x, y, h, want, place)
    if free > most * ASIDE.better then most, best = free, t.yaw end
    if most >= want * ASIDE.enough then break end
  end
  t.yaw, goal.yaw = best, best
end

local by_him = {} -- what Land.look gets
local function behind(field, x, y, h)
  local t = V.turn
  y, h = y - BY_HIM.up, h + BY_HIM.up -- above the same spot of the ground
  local want = BY_HIM.away / t.zoom
  local dt = math.max(0, field.t - (here.back or field.t))
  local still = same(here.area, field.index, x, y, h, want, t.yaw, t.tilt)
  if not still then
    was.free, was.looked = nil, false
    rise(t, x, y, h, want, field.index, dt)
  elseif not was.looked then
    looks = 0
    rise(t, x, y, h, want, field.index, dt)
    was.looked = looks > 0
  elseif risen ~= rises then
    risen = math.abs(rises - risen) < 0.1 and rises or risen + (rises - risen) * math.min(1, RISE.soon * dt)
  end
  if not distance then aside(t, x, y, h, want, field.index) end
  local free = was.free or room(t, risen, x, y, h, want, field.index, false, not still and not here.fresh and distance ~= nil)
  was.free = still and risen == rises and free or nil
  -- at once to it, and slowly back
  if not distance or free < distance then
    distance = free
  elseif here.back ~= field.t then
    distance = distance + (free - distance) * math.min(1, WALL.back * dt)
  end
  here.back = field.t
  by_him.yaw, by_him.tilt, by_him.far = t.yaw, t.tilt + risen, distance
  by_him.near, by_him.farthest = BY_HIM.near / distance, BY_HIM.farthest / distance
  local eye = Land.look(x, y, h, true, by_him)
  eye.behind = true
  return eye
end

-- Where the field looks: the eye, the middle of the canvas, and px of it for one of the area
local function look(field, coming)
  local W, H, zoom, fine = field:frame()
  fine = fine * Settings.landScale
  local cx, cy = field:camera(coming, Settings.landView ~= "straight")
  local at = here.area.places[field.index]
  local x, y = field.p.x + at[1], field.p.y + at[2]
  local floor_ = feet(field, x, y)
  local h = here.h or floor_
  if here.t ~= field.t then h = h + (floor_ - h) * SMOOTH end
  if math.abs(floor_ - h) < 0.1 then h = floor_ end
  here.h, here.t = h, field.t
  local w2, h2 = W / zoom / 2, H / zoom / 2
  if V.free(field) then -- around the player, also at the edge of the picture
    local mx, my = field:middle()
    local down = (coming and field.raise or field.raised) * fine
    local across = w2 * fine
    if field.beside then across = math.max(across, (field.beside + U.upper.clear) * density()) end
    if V.behind(field) then
      if not (field.look and (field.look.free or field.look ~= field.p)) then -- he himself, not what is before him
        local r = field.glide
        mx, my = field.p.x - (r and r.x or 0), field.p.y - (r and r.y or 0)
      end
      local eye = behind(field, mx + at[1], my + at[2], h)
      return eye, w2 * fine, 2 * h2 * fine * BY_HIM.low + down, 2 * h2 * fine * BY_HIM.lens / eye.far, at
    end
    return Land.look(mx + at[1], my + at[2], h, true, V.turn), across, h2 * fine + down, fine * V.turn.zoom, at
  end
  local deep = Settings.landView ~= "straight"
  return Land.look(cx + at[1] + w2, cy + at[2] + h2, deep and h or 0, deep), w2 * fine, h2 * fine, fine, at
end

-- Can something of a part be seen? w, h: px of the canvas, mx, my: where on it the eye looks
local function near(p, eye, mx, my, fine, w, h, place)
  if not Land.shown(p, place) then return false end
  if p.space then return not Land.outside(eye, p.space, mx / fine, (w - mx) / fine, my / fine, (h - my) / fine) end
  if eye.far then return true end
  local box = p.box
  w, h = mx / fine, my / fine
  local x, y = eye.x, eye.y - eye.h
  return box[1] < x + w and box[3] > x - w and box[2] < y + h and box[4] > y - h
end

-- Draws a part, or of one with pieces those that are in the view. With a hole (see Land.seen) they are only put into `later`:
-- mesh, first corner, how many, shader, may the hole cut it?, again and again
local corners = 0 -- drawn in this picture
local later = {}
-- detail: with it goes how many px of a picture 1080 px high a surface may be off, where there are simpler triangles for it
local OFF = { high = 2, medium = 4, low = 7 }
local function landscape(part, eye, mx, my, fine, w, h, hole, shader, detail, open)
  local lg, mesh, pieces, lods = love.graphics, part.mesh, part.spec.pieces, part.spec.lods
  local function draw(first, n, cut)
    corners = corners + n
    if hole then
      local k = #later
      later[k + 1], later[k + 2], later[k + 3], later[k + 4], later[k + 5] = mesh, first, n, shader, cut
      return
    end
    if pieces or lods then mesh:setDrawRange(first, n) end
    lg.draw(mesh)
  end
  local off = lods and (OFF[detail] or OFF.low) * h / 1080 / fine
  if not pieces and not lods then return draw(1, part.spec.corners, true) end
  Land.seen(eye, pieces, mx / fine, (w - mx) / fine, my / fine, (h - my) / fine, draw, hole, eye.behind and part.spec.things, lods, off, open)
end

-- Everything that flows, but the sea. seen(p): is it in the view? films: what lies on water that is part of the land,
-- picture, room: what is drawn already; thin: only what one sees through, or only all others
local function flowing(all, send, seen, dark, t, eye, films, picture, room, thin)
  local lg, last = love.graphics, nil
  for i, p in ipairs(films and all.area.films or not films and all.area.fluids or {}) do
    if not Fluids.apart(p) and Fluids.thin(all.area, p) == (thin or false) and seen(p) and (not films or Fluids.shader(all.area, p)) then
      local better = Fluids.shader(all.area, p)
      local shader = better or p.fall and fall or sea
      if last ~= shader then
        send(shader)
        lg.setShader(shader)
        shader:send("by", dark)
        if not better then shader:send("time", t % 1000) end
        last = shader
      end
      if better then
        Fluids.send(better, all.area, p, eye, t, picture, room)
      else
        shader:send("bright", p.bright)
      end
      lg.setColor(p.colour[1], p.colour[2], p.colour[3], 1)
      if thin then lg.setMeshCullMode("back") end -- a tube of water: only the side one looks at
      lg.draw((films or all.fluids)[i])
      if thin then lg.setMeshCullMode("none") end
    end
  end
end

-- What the others need to draw in the picture: send(shader) tells it what STAND needs, seen(p): is it in the view?
local function sceneOf(on, send, seen, dark, eye, t)
  local scene = { send = send, seen = seen, dark = dark, eye = eye, t = t, head = HEAD, stand = STAND, colour = COLOUR, canvas = on.canvas }
  function scene.bind() bind(on) end
  return scene
end

local seaMesh
local function water(area, eye, send, dark, t)
  local s = area.sea
  if not s then return end
  local lg = love.graphics
  seaMesh = seaMesh
    or lg.newMesh(new and { { location = 0, format = "floatvec3" } } or { { "VertexPosition", "float", 3 } }, 4, "fan", "stream")
  local x, y, h = eye.x, eye.y, s.height
  local side, north, south = 6000, 5000, 1200
  if eye.free then
    side, north, south = 12000, 6000, 6000
  end
  seaMesh:setVertices({
    { x - side, y - north, h },
    { x + side, y - north, h },
    { x + side, y + south, h },
    { x - side, y + south, h },
  })
  local better = Fluids.shader(area, s)
  local shader = better or sea
  send(shader)
  lg.setShader(shader)
  shader:send("by", dark)
  if better then
    Fluids.send(better, area, s, eye, t)
  else
    shader:send("time", t % 1000)
    shader:send("bright", s.bright or { 0.62, 0.66, 0.96 })
  end
  local c = s.colour
  lg.setColor(c[1], c[2], c[3], s.alpha or 0.86)
  lg.setDepthMode("lequal", false)
  lg.draw(seaMesh)
end

local function further(a, b)
  if a.depth ~= b.depth then return a.depth < b.depth end
  if a.into ~= b.into then return a.into > b.into end
  return a.nr > b.nr
end

local water_ -- the scene, when it is under water
local function wet(shader, eye, into, size) Undersea.wet(shader, water_, here.area, into, size) end

-- Without a free camera most are near enough to the eye for their shadow. What reaches more px below its feet, like a crystal
-- that stands on its middle, lies on the ground there as well
local LOW = 10
local function low(o)
  local sp = o.sprite
  if type(sp) ~= "table" or not sp.anims then return false end
  return (select(3, Sprites.middle(sp, o.dir))) > LOW
end

-- draw() with the feet at 0, 0 in px of the place; over: in front of everything; deep: see low()
local function upright(eye, mx, my, fine, x, y, h, over, draw, deep)
  local lg = love.graphics
  local sx, sy, s, into = Land.spot(eye, x, y, h)
  if Land.behind(eye, into) then return end
  local px, py = math.floor(mx + sx * fine + 0.5), math.floor(my + sy * fine + 0.5)
  wet(people, eye, into, fine * s)
  local before, nearer = 0, eye.free and NEARER or BEFORE
  if over then
    people:send("stand", { 0, 0, 1, 0 })
  elseif eye.free then
    before = Land.depth(eye, into - NEARER)
    local _, ty, _, up = Land.spot(eye, x, y - TALL, h + TALL)
    people:send("stand", { py, before, my + ty * fine, Land.depth(eye, up - NEARER) })
    -- not with a scissor: on a canvas that is upside down in part on the PS Vita (vitaGL)
    people:send("part", { py, 1 })
  else
    local _, ty, _, up = Land.spot(eye, x, y - TALL, h + TALL)
    before = Land.depth(eye, into - BEFORE)
    people:send("stand", { py, before, my + ty * fine, Land.depth(eye, into + (up - into) * LEAN - BEFORE) })
    if deep then people:send("part", { py, 1 }) end
  end
  lg.origin()
  lg.translate(px, py)
  lg.scale(fine * s)
  draw()
  if over or not (eye.free or deep) then return end
  if py < shown.h then
    -- a point of the ground nearer to the eye, right below in the picture
    local _, by, _, near = Land.spot(eye, x - (eye.sin or 0) * ROW, y + (eye.cos or 1) * ROW / 2, h)
    by = my + by * fine
    if by > py + 0.5 then
      people:send("stand", { py, before, by, Land.depth(eye, near - nearer) })
      people:send("part", { py, -1 })
      draw()
    end
  end
  people:send("part", { 0, 0 })
end

-- An arrow at a door is on the wall in the picture, or on what is behind it: the next floor around it that one can see,
-- rather before it than beside it. Else the spot itself. The spot and its height
local BY = 48 -- px
local function open(area, x, y)
  local h = Land.height(area, x, y)
  for dy = -8, 8, 8 do
    for dx = -16, 16, 8 do
      if math.abs(Land.height(area, x + dx, y + dy) - h) > 2 or Land.covered(area, x + dx, y + dy) then return end
    end
  end
  return h
end
local function foot(x, y, h)
  local area = here.area
  if not Land.covered(area, x, y) and Land.height(area, x, y - 8) - Land.height(area, x, y + 8) < 11 then return x, y, h end
  area.feet = area.feet or {}
  local key = math.floor(x) * 65536 + math.floor(y)
  local found = area.feet[key]
  if not found then
    found = { x, y, h }
    local least = math.huge
    for dy = -16, BY, 4 do
      for dx = -BY, BY, 4 do
        local far = dx * dx + dy * dy * (dy < 0 and 4 or 1)
        if far < least then
          local at = open(area, x + dx, y + dy)
          if at then found, least = { x + dx, y + dy, at }, far end
        end
      end
    end
    area.feet[key] = found
  end
  return found[1], found[2], found[3]
end

-- How much the ground rises at a spot h px high, for each px of the picture to the right and down
local AWAY = 8 -- px
local function rises(x, y, h)
  local function rise(dx, dy)
    local up, down = Land.height(here.area, x + dx, y + dy) - h, h - Land.height(here.area, x - dx, y - dy)
    return math.abs(up - down) <= 4 and math.abs(up + down) <= 2 * AWAY and (up + down) / (2 * AWAY) or 0 -- else an edge
  end
  return rise(AWAY, 0), rise(0, AWAY)
end

-- draw() on the ground, which may rise there: seen from another side it is turned like the ground
-- cx, cy: the middle of the picture, from the spot on
local function lie(eye, x, y, cx, cy, draw, send)
  x, y = x + cx, y + cy
  local h
  x, y, h = foot(x, y, Land.height(here.area, x, y))
  if Land.behind(eye, select(4, Land.spot(eye, x, y, h))) then return end
  love.graphics.setShader(lying)
  G.through = lying
  send(lying)
  local sx, sy = rises(x, y, h)
  lying:send("spot", { x - cx, y - cy, h - sx * cx - sy * cy })
  lying:send("slope", { sx, sy })
  love.graphics.origin()
  draw()
  love.graphics.setShader(people)
  G.through = people
end

-- Whoever walks about has a picture for each direction, and is seen from another side. Things have other pictures there.
local function turned(turn, o, sprite, draw)
  local dir = o.dir
  if turn and type(sprite) == "table" and sprite.anims and sprite.anims[15] then o.dir = Land.facing(turn, dir) end
  draw()
  o.dir = dir
end

-- The player behind a wall is seen through it
local function hidden(field, walking)
  people:send("veil", VEIL)
  love.graphics.setDepthMode("greater", false)
  turned(V.turn, field, field:heroSprite(), function() field:drawPlayer(0, 0, walking) end)
  love.graphics.setDepthMode("lequal", false)
  people:send("veil", { 0, 0, 0, 0 })
end

-- The player like the others: who, and what he does
local player = { hero = true }
local function hero(field, walking)
  local p = field.p
  player.number, player.sprite = field:heroNumber(), field:heroSprite()
  player.x, player.y, player.dir, player.walking = p.x, p.y, field.dir, walking and not p.fixed
  player.pose, player.ghost = p.pose, p.ghost
  return player.sprite and player
end

-- The team comes to a place on the spot of the player, sprites behind one another. Models would stand in each other: who
-- follows is seen when there is room between him and those before him. 0 to 1
local ROOM, FADE = 7, 7 -- px
local function apart(field, o)
  local far = math.huge
  local function from(x)
    if x and not x.hidden then far = math.min(far, math.sqrt((x.x - o.x) ^ 2 + 4 * (x.y - o.y) ^ 2)) end
  end
  from(field.p)
  for i = 1, 3 do
    local x = field.slots[i]
    if x and x.behind and x.behind < o.behind then from(x) end
  end
  return math.max(0, math.min(1, (far - ROOM) / FADE))
end

-- With a wall right behind the player the eye is so near that he would fill the picture. 0: he is not seen at all, to 1
local HIDES = { 26, 44 } -- px
function V.near(eye) return eye.behind and math.max(0, math.min(1, (eye.far - HIDES[1]) / (HIDES[2] - HIDES[1]))) or 1 end

-- Where a model is: a slanted way goes in steps of different directions, which would make it tremble. Those who follow
-- the player walk in the middle of the steps before and after, and look along them
local function smooth(field, o)
  local trail = field.trail
  local i = trail and o.behind and not o.away and #trail - o.behind or 0
  if i < 1 or trail[i][3] ~= o.dir or trail[i][1] ~= o.x or trail[i][2] ~= o.y then return o.x, o.y end
  local n, x, y = math.min(field.AROUND, i - 1, #trail - i), 0, 0
  for k = i - n, i + n do
    x, y = x + trail[k][1], y + trail[k][2]
  end
  local a, b = trail[i - n], trail[i + n]
  local dx, dy = b[1] - a[1], 2 * (b[2] - a[2])
  local way = dx * dx + dy * dy > 4 * n * n and math.deg(math.atan2(dx, dy)) or nil
  return x / (2 * n + 1), y / (2 * n + 1), way
end

-- From behind the player his team would be in the way: there it goes to both sides of him, where the ground is as high
local BESIDES = { -30, 30, -46 } -- px of space to the right of the view
local function aside(field, eye, o, x, y)
  local want, i = 0, nil
  for k = 1, 3 do
    if field.slots[k] == o then i = k end
  end
  if not i then return x, y end
  local h = Land.height(here.area, x, y)
  for part = 1, 0.25, -0.25 do
    local by = BESIDES[i] * part
    if math.abs(Land.height(here.area, x + eye.cos * by, y + eye.sin * by / 2) - h) < 6 then
      want = by
      break
    end
  end
  here.aside = here.aside or {}
  local now = here.fresh and want or here.aside[i] or 0
  here.aside[i] = now + (want - now) * (math.abs(want) < math.abs(now) and 2 or 0.5) * SMOOTH -- soon away from an edge
  return x + eye.cos * now, y + eye.sin * now / 2
end

-- As a model of a resource pack, if there is one; false: as a sprite
local see = { stand = STAND, more = { 0, 0, 0 } }
local function figure(field, o, eye, x, y, way, over, dim, send)
  local model = Figures.of(require("src.app").content, o.number, o.pose and o.pose.anim or o.dir)
  if not model then return false end
  local h = height(o == player and field.p or o, x, y)
  local into = select(4, Land.spot(eye, x, y, h))
  if Land.behind(eye, into) then return true end
  local all = Figures.ready(model, field.t, here.fresh)
  if not all then return false end
  local glow = o.glow and G.glow(o.glow)
  for i = 1, 3 do
    see.more[i] = (glow and glow[i] or 0) - dim
  end
  see.x, see.y, see.h, see.way, see.over, see.t, see.send = x, y + h, h, way, over, field.t, send
  see.wet = water_ and function(on) wet(on, eye, into, shown.h / 200) end or function(on) Undersea.wet(on) end
  see.veil = o == player and eye.free and VEIL or nil
  see.alpha = o.ghost and field.events.alpha or 1
  if eye.behind and into < -eye.far + 34 then return true end -- the eye would be in it
  if o.behind and not o.away then see.alpha = see.alpha * apart(field, o) end
  if o == player then see.alpha = see.alpha * V.near(eye) end
  if see.alpha <= 0 then return true end
  love.graphics.origin()
  Figures.shade(o, all, see)
  Figures.draw(o, all, model, see)
  love.graphics.setShader(people)
  love.graphics.setDepthMode("lequal", false)
  return true
end

-- A thing with a model of its own, like a chest; false: as a sprite
local put = { stand = STAND, more = { 0, 0, 0 }, before = 13, closed = "back" }
local function thing(field, o, eye, x, y, dim, send)
  local one = Figures.thing(require("src.app").content, o.number)
  local all = one and Figures.ready(one.model, field.t, here.fresh)
  if not all then return false end
  if one.at then
    x, y = x + one.at[1], y + one.at[2]
  elseif one.lies then
    local cx, cy = Sprites.middle(o.sprite, o.pose and o.pose.anim or o.dir)
    x, y = x + cx, y + cy
  end
  local h = Land.height(here.area, x, y)
  if one.lies and eye.free then
    x, y, h = foot(x, y, h)
  end
  h = h + (one.on[field.index] or one.up)
  local into = select(4, Land.spot(eye, x, y, h))
  if Land.behind(eye, into) then return true end
  local glow = o.glow and G.glow(o.glow)
  for i = 1, 3 do
    put.more[i] = (glow and glow[i] or 0) - dim
  end
  put.x, put.y, put.h, put.t, put.send = x, y + h, h, field.t, send
  put.hold = one.free and 0 or 0.8 -- what stands free has no wall behind it to come out of
  put.slope = one.lies and eye.free and { rises(x, y, h) } or nil -- else as flat as its picture
  put.alpha = o.ghost and field.events.alpha or 1
  put.wet = water_ and function(on) wet(on, eye, into, shown.h / 200) end or function(on) Undersea.wet(on) end
  love.graphics.origin()
  Figures.place(o, all, one, put)
  love.graphics.setShader(people)
  love.graphics.setDepthMode("lequal", false)
  return true
end

-- Does someone stand in a closed room the player is not in, or outside of the one he is in?
local function elsewhere(field, o)
  return o.beyond and Land.apart(here.area, o.beyond, field.index) or false
end

-- Things that are there only at times, like a rock in the way, can have a model in the area. It is shown instead of the
-- sprite, as long as that is there: here.models[object] = true, and part.stands
local BY = 48 -- px at most between the two
local function models(field, at)
  local parts, found = here.parts, here.models or {}
  here.models = found
  for o in pairs(found) do
    found[o] = nil
  end
  for _, p in ipairs(parts) do
    p.stands = nil
  end
  local content = require("src.app").content
  for _, o in ipairs(field.objects) do
    if not o.hidden and not o.pose and not elsewhere(field, o) and not Figures.thing(content, o.number) then
      local best, far = nil, BY
      for _, p in ipairs(parts) do
        if p.spec.sprite and p.spec.sprite == o.number then
          local d = math.abs(p.spec.at[1] - o.x - at[1]) + math.abs(p.spec.at[2] - o.y - at[2])
          if d < far then
            best, far = p, d
          end
        end
      end
      if best then
        best.stands, found[o] = true, true
      end
    end
  end
end

-- Wild Digimon (src/mods/roaming.lua) that are after the player but not in the picture of the camera behind him: a "!" at
-- its lower edge, on the side they come from
local EDGE = { up = 14, side = 0.42 } -- px from the edge; how far to the sides, of the width
local function unseen(field, eye, mx, my, fine, at, bubbles)
  local lg, W, H = love.graphics, shown.w, shown.h
  local n = Frames.emotes.exclamation
  local anim = bubbles.anims[n]
  for _, r in ipairs(anim and field.roaming.list or {}) do
    if r.state == "chase" or r.state == "startled" then
      local x, y = r.o.x + at[1], r.o.y + at[2]
      local sx, sy, s, into = Land.spot(eye, x, y, height(r.o, x, y))
      local before = into > -eye.far + BY_HIM.near
      local px, py = mx + sx * fine, my + sy * fine
      if not before or px < 0 or px > W or py < 0 or py - 20 * s * fine > H then
        local side = sx / s -- px of space to the right of the player
        side = side / math.max(60, math.abs(side), math.abs(into))
        people:send("stand", { 0, 0, 1, 0 })
        lg.origin()
        lg.translate(math.floor(W * (0.5 + EDGE.side * side)), math.floor(H - EDGE.up * fine))
        lg.scale(fine * 1.2)
        G.fieldSprite(bubbles, n, anim.length - 1, 0, 0)
      end
    end
  end
end

local BESIDE = 120 -- px: nobody reaches further to a side, or up
local function everyone(field, eye, mx, my, fine, at, send)
  local lg, area, events = love.graphics, here.area, field.events
  local dim = events.shades and events:shaded("people") or 0
  local function put(o, x, y, over, draw, deep)
    local px, py = x + at[1], y + at[2]
    upright(eye, mx, my, fine, px, py, o and height(o, px, py) or Land.height(area, px, py), over, draw, deep)
  end
  local list = Reuse.clear(cast)
  local W, H, room = shown.w, shown.h, BESIDE * fine
  local function add(o, nr)
    local x, y = o.x + at[1], o.y + at[2]
    if o ~= field.p and not o.over and not o.pose then
      local sx, sy, s = Land.spot(eye, x, y, height(o, x, y))
      sx, sy, s = mx + sx * fine, my + sy * fine, room * s
      if sx < -s or sx > W + s or sy < -s or sy > H + s then return end -- nobody sees that one
    end
    local e = Reuse.add(list)
    e.o, e.nr, e.over = o, nr, o ~= field.p and field:level(o) == "over"
    e.depth = (e.over and 1000 or 0) + (o.depth or 0)
    e.into = select(4, Land.spot(eye, x, y, height(o, x, y)))
  end
  add(field.p, 1)
  for i, o in ipairs(field.objects) do
    -- some things are part of the landscape
    if not o.hidden and not here.models[o] and not (area.built and area.built[o.number]) and not elsewhere(field, o) then add(o, i + 1) end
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
  local walking, turn = field.walking or field.p.walking, eye.free and V.turn or nil
  local function show(e)
    local o = e.o
    if o ~= field.p and thing(field, o, eye, o.x + at[1], o.y + at[2], dim, send) then return end
    local who = o == field.p and hero(field, walking) or o
    local x, y, way = smooth(field, o)
    if o == field.p and eye.behind and field.wayDir == field.dir then way = field.way end
    if eye.behind and o.behind and not o.away then
      local ax, ay = aside(field, eye, o, x + at[1], y + at[2])
      x, y = ax - at[1], ay - at[2]
    end
    if eye.free and area.flat and area.flat[o.number] then
      local px, py = x + at[1], y + at[2]
      local cx, cy = Sprites.middle(o.sprite, o.dir)
      lie(eye, px, py, cx, cy, function() field:drawObject(o, o.x, o.y) end, send)
    elseif not figure(field, who, eye, x + at[1], y + at[2], way, e.over, dim, send) then
      local team = eye.behind and o.behind and not o.away
      -- a sprite can't fade: who would cover the player, or the picture, is left out
      local covers = team and apart(field, o) < 1 or eye.behind and (team or o == field.p) and V.near(eye) < 0.5
      put(o, team and x or o.x, team and y or o.y, e.over, function()
        if covers then return end
        if o == field.p then
          if turn then hidden(field, walking) end
          turned(turn, field, field:heroSprite(), function() field:drawPlayer(0, 0, walking) end)
        else
          turned(turn, o, o.sprite, function() field:drawObject(o, o.x, o.y) end)
        end
      end, not eye.free and o ~= field.p and low(o))
    end
  end
  -- First what lies on the ground, everyone else stands on it
  local content = require("src.app").content
  for _, e in ipairs(list) do
    local one = e.o ~= field.p and Figures.thing(content, e.o.number)
    e.lies = one and one.lies or false
    if e.lies then show(e) end
  end
  for _, e in ipairs(list) do
    if not e.lies then show(e) end
  end
  lg.origin()
  if Figures.panes() then
    lg.setShader(people)
    lg.setDepthMode("lequal", false)
  end
  here.fresh = false
  G.darker()
  local bubbles = require("src.app").content.emotes
  if bubbles and eye.behind and field.roaming then unseen(field, eye, mx, my, fine, at, bubbles) end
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

-- Rooms that stand beside each other in 3D may hide a part of each other, which none of the pictures did. How wide the hole
-- is there now: it opens and closes. With "discard" in a shader the graphics chip of a PS Vita works out every px of all that
-- lies behind one another, 50 to 75 ms for a whole landscape instead of 10. So only the square around the hole is drawn like
-- that, and in it only what the hole may cut, see through().
local HOLE, OPENS = 46, 0.15 -- px, and how much of the way in each frame
local open = 0
local cuts = {} -- for Land.seen
local function hole(field, eye, mx, my, fine, at, scene)
  local x, y = field.p.x + at[1], field.p.y + at[2]
  local want = not eye.free and not field.p.hidden and Land.covered(here.area, x, y) and 1 or 0
  open = here.fresh and want or open + (want - open) * OPENS
  if open < 0.05 then return nil end
  local h = feet(field, x, y)
  local sx, sy = Land.spot(eye, x, y, h)
  local dx, dy = x - eye.x, y + h - eye.y
  local holed = Undersea.land(scene, here.area, true) or holed
  local row = 2 * dy * eye.cos - dx * eye.sin
  holed:send("feet", { row, h })
  holed:send("hole", { mx + sx * fine, my + (sy - 16) * fine, HOLE * open * fine })
  -- the numbers of the shader; the hole is a little higher than wide
  cuts.x, cuts.y, cuts.reach, cuts.row, cuts.h = sx, sy - 16, HOLE * open / 0.8, row + 4, h + 10
  return holed, cuts
end

-- Draws what is in `later`. The square is closed first, with the least depth there is, while what the hole may cut is drawn
-- around it; then it is empty again for the same with the hole; all others are drawn as always.
local function through(mx, my, fine, w, h, use, holed, cut)
  local lg = love.graphics
  local x, y = mx + cut.x * fine, my + cut.y * fine
  local left, right = math.max(0, math.floor(x - cut.reach * 0.8 * fine) - 1), math.min(w, math.ceil(x + cut.reach * 0.8 * fine) + 1)
  local top, low = math.max(0, math.floor(y - cut.reach * fine) - 1), math.min(h, math.ceil(y + cut.reach * fine) + 1)
  local function draw(which, shader)
    for i = 1, #later, 5 do
      if later[i + 4] == which then
        use(shader or later[i + 3])
        later[i]:setDrawRange(later[i + 1], later[i + 2])
        lg.draw(later[i])
      end
    end
  end
  local square = right > left and low > top
  -- lg.clear() would be simpler, but LÖVE 12 clears all then, whatever the scissor says
  local function fill(z)
    use(lid)
    lid:send("z", z)
    lg.setDepthMode("always", true)
    lg.setColorMask(false, false, false, false)
    lg.rectangle("fill", left, top, right - left, low - top)
    lg.setColorMask()
    lg.setDepthMode("less", true)
  end
  if square then fill(-1) end
  draw(true)
  if square then
    fill(1)
    -- a scissor is upside down in part, see upright(), so this one is the same from both sides. Below and
    -- above the square nothing changes: all of this is there already.
    local first = math.min(top, h - low)
    lg.setScissor(left, first, right - left, h - 2 * first)
    draw(true, holed)
    lg.setScissor()
  end
  draw(false)
  for i = #later, 1, -1 do
    later[i] = nil
  end
end

local function paint(field, direct)
  local lg, area = love.graphics, here.area
  local W, H = field:frame()
  local k = density()
  local on
  if direct then
    if shown and shown.canvas then freed() end
    on = shown or {}
    on.w, on.h = lg.getPixelDimensions()
    shown = on
  else
    on = canvas(math.ceil(W * k), math.ceil(H * k), Settings.msaa)
  end
  local clock, t0 = love.timer.getTime, love.timer.getTime()
  corners = 0
  local eye, mx, my, fine, at = look(field)
  local t1 = clock()
  stream(here, field.p.x + at[1], field.p.y + at[2])
  models(field, at)
  local dark = field.events.shades and field.events:shaded("back") or 0
  local clear = area.backs and area.backs[field.index] or area.sea and area.sea.colour or field.back or { 0, 0, 0 }
  bind(on)
  lg.clear(math.max(0, clear[1] - dark), math.max(0, clear[2] - dark), math.max(0, clear[3] - dark), 1, true, true)
  local sent = {} -- it is the same for all in this picture
  local function send(s)
    if sent[s] then return end
    sent[s] = true
    s:send("eye", { eye.x, eye.y, eye.h, eye.far and 1 / eye.far or 0 })
    s:send("page", { mx, my, fine, 0 })
    s:send("deep", { eye.a, eye.b })
    s:send("side", { eye.cos, eye.sin, eye.down, eye.flat })
  end
  local function seen(p) return near(p, eye, mx, my, fine, on.w, on.h, field.index) end
  -- only from behind the player: from further up, parts that hide others are not there (spec.behind)
  local sight = eye.behind and area.sight and area.sight[field.index]
  if sight and not sight.data then sight.data = area.read(sight.file) end
  local found = sight and Land.open(sight, eye)
  local scene = sceneOf(on, send, seen, dark, eye, field.t)
  scene.bloom, scene.mx, scene.my, scene.fine = true, mx, my, fine -- there is a Glow.bloom
  local under = Undersea.on(area)
  water_ = under and scene or nil
  local holed, cut = hole(field, eye, mx, my, fine, at, scene)
  local land, now = Undersea.land(scene, area) or ground, nil
  local function use(shader)
    if shader == now then return end
    now = shader
    lg.setShader(shader)
    if shader == lid then return end
    send(shader)
    shader:send("by", dark)
  end
  lg.setDepthMode("less", true)
  lg.setBlendMode("replace", "premultiplied")
  lg.setColor(1, 1, 1)
  for i, p in ipairs(here.parts) do
    local of = found and not cut and p.spec.lods and (p.level == "far" and found.far or found)[i] or nil
    -- a wall right before the eye is not in the way; leaves have only one side
    if eye.free then lg.setMeshCullMode(p.spec.lit and "none" or "back") end
    if p.mesh and of ~= Land.NOTHING and (p.stands or not p.spec.sprite) and (eye.behind or not p.spec.behind) and near(p.spec, eye, mx, my, fine, on.w, on.h, field.index) then
      local shader = land == ground and p.spec.plain and bare or land
      if not cut then use(shader) end
      landscape(p, eye, mx, my, fine, on.w, on.h, cut, shader, here.detail, of)
    end
  end
  if cut then through(mx, my, fine, on.w, on.h, use, holed, cut) end
  lg.setMeshCullMode("none")
  if eye.free then Sky.draw(area, eye, mx, my, fine, dark) end
  flowing(here, send, seen, dark, field.t, eye)
  lg.setBlendMode("alpha")
  if here.films and not under then
    local picture, room
    if Fluids.covers(area) then
      picture, room = Fluids.copy(scene)
    end
    lg.setBlendMode("alpha")
    lg.setDepthMode("lequal", false)
    flowing(here, send, seen, dark, field.t, eye, here.films, picture, room)
  end
  water(area, eye, send, dark, field.t)
  Glow.draw(here, scene)
  Glass.draw(here, scene)
  lg.setDepthMode("lequal", false)
  flowing(here, send, seen, dark, field.t, eye, nil, nil, nil, true)
  local t2 = clock()
  everyone(field, eye, mx, my, fine, at, send)
  Undersea.over(scene, area)
  Glow.bloom(scene)
  lg.setDepthMode()
  if Perf.on() then
    Perf.also("camera", t1 - t0)
    Perf.also("land", t2 - t1)
    Perf.also("people", clock() - t2)
    Perf.also("triangles", corners / 3)
  end
end

local waiting -- the field that V.show() paints, right into the window
local function picture(field, direct)
  local lg = love.graphics
  lg.push("all")
  lg.reset()
  local ok, why = pcall(paint, field, direct)
  G.through = nil
  lg.pop()
  if not ok then
    Land.fail(here.area, why)
    V.leave()
  end
  return ok
end

function V.paint(field)
  waiting = nil
  if not here or here.area ~= field.land then return false end
  if straight(field) then
    waiting = field
    return true
  end
  return picture(field)
end

function V.show(field)
  -- drawn once more without V.paint() before: there is no canvas with the picture then
  if waiting ~= field and shown and shown.canvas then field = nil end
  waiting = nil
  if field and here and here.area == field.land then
    -- something may move the view, cut it or draw it into a canvas
    local lg = love.graphics
    local x, y = lg.transformPoint(0, 0)
    local direct = not lg.getCanvas() and not lg.getScissor() and math.abs(x) < 0.01 and math.abs(y) < 0.01
    if not picture(field, direct) then
      field:anew()
      return false
    end
    if direct then return true end
  end
  if not shown or not shown.canvas then return false end
  local k, soft = 1 / density(), Settings.landScale < 1 and "linear" or "nearest"
  shown.canvas:setFilter(soft, soft)
  love.graphics.setColor(1, 1, 1)
  love.graphics.setBlendMode("replace", "premultiplied")
  Undersea.show(function(sways)
    if sways then shown.canvas:setFilter("linear", "linear") end
    love.graphics.draw(shown.canvas, 0, 0, 0, k, k)
  end)
  love.graphics.setBlendMode("alpha")
  return true
end

-- Farms -----------------------------------------------------------------------------------------------------------------

-- A farm is one picture without anybody walking through, seen as in the original. It is shown beside the place one is in,
-- so it has its own parts and its own canvas.
local farm
-- Its parts, all of them loaded; nil: it can't be shown
function V.still(area, detail)
  if not (love.graphics and love.graphics.newMesh) then return nil end
  local all = { area = area, detail = detail, parts = {} }
  local ok, why = pcall(function()
    shaders()
    for i, p in ipairs(Land.files(area, detail)) do
      all.parts[i] = { spec = p }
      if not p.behind then load(all, i, select(2, Land.level(area, i, detail))) end
      Native.pause()
    end
    fluids(all)
  end)
  if ok then return all end
  free(all)
  Land.fail(area, why)
end
V.release = free

local BEHIND = { 0.1, 0.16, 0.14 } -- a farm
local function still(all, at, cx, cy, w, h, fine, draw)
  local lg = love.graphics
  local mx, my = w * fine / 2, h * fine / 2
  local on = canvas(math.ceil(w * fine), math.ceil(h * fine), Settings.msaa)
  local eye = Land.look(at[1] + cx + w / 2, at[2] + cy + h / 2, 0, false)
  bind(on)
  local sea = all.area.sea and all.area.sea.colour or BEHIND
  lg.clear(sea[1], sea[2], sea[3], 1, true, true)
  ground:send("by", 0)
  local function send(s)
    s:send("eye", { eye.x, eye.y, eye.h, 0 })
    s:send("page", { mx, my, fine, 0 })
    s:send("deep", { eye.a, eye.b })
    s:send("side", { eye.cos, eye.sin, eye.down, eye.flat })
  end
  send(ground)
  lg.setShader(ground)
  lg.setDepthMode("less", true)
  lg.setBlendMode("replace", "premultiplied")
  lg.setColor(1, 1, 1)
  for _, p in ipairs(all.parts) do
    if not p.spec.sprite and not p.spec.behind and near(p.spec, eye, mx, my, fine, on.w, on.h) then
      landscape(p, eye, mx, my, fine, on.w, on.h, nil, nil, all.detail)
    end
  end
  lg.setMeshCullMode("none")
  local function seen(p) return near(p, eye, mx, my, fine, on.w, on.h) end
  flowing(all, send, seen, 0, love.timer.getTime(), eye)
  lg.setBlendMode("alpha")
  local scene = sceneOf(on, send, seen, 0, eye, love.timer.getTime())
  Glow.draw(all, scene)
  Glass.draw(all, scene)
  lg.setDepthMode("lequal", false)
  flowing(all, send, seen, 0, love.timer.getTime(), eye, nil, nil, nil, true)
  Undersea.wet(people)
  local function sprites()
    lg.setShader(people)
    lg.setDepthMode("lequal", false)
    lg.setColor(1, 1, 1)
    lg.origin()
    lg.scale(fine)
  end
  sprites()
  people:send("more", { 0, 0, 0 })
  people:send("veil", { 0, 0, 0, 0 })
  G.through = people
  -- What is drawn next stands there, in px of the picture from the corner of the view; nothing: it lies over everything
  draw(function(x, y)
    if not x then return people:send("stand", { 0, 0, 1, 0 }) end
    local _, sy, _, into = Land.spot(eye, eye.x - w / 2 + x, eye.y - h / 2 + y, 0)
    local _, ty, _, up = Land.spot(eye, eye.x - w / 2 + x, eye.y - h / 2 + y - TALL, TALL)
    local a, b = Land.depth(eye, into - BEFORE), Land.depth(eye, into + (up - into) * LEAN - BEFORE)
    people:send("stand", { my + sy * fine, a, my + ty * fine, b })
  end, function(o, x, y, t)
    local model = Figures.of(require("src.app").content, o.number, o.dir)
    local parts = model and Figures.ready(model, t)
    if not parts then return false end
    local glow = o.glow and G.glow(o.glow) or { 0, 0, 0 }
    local view = { stand = STAND, more = { glow[1], glow[2], glow[3] }, h = 0, t = t, send = send, alpha = 1 }
    view.x, view.y = eye.x - w / 2 + x, eye.y - h / 2 + y
    lg.origin()
    Figures.shade(o, parts, view)
    Figures.draw(o, parts, model, view)
    sprites()
    return true
  end)
end

-- What is seen of it from cx, cy on, w x h px of its picture, fine px for each of them. draw(stand, model) draws who is
-- there; model(o, x, y, t) does it for one with a model in a resource pack: o = { number, sprite, dir, walking }, t in
-- seconds, false: there is none.
-- Returns the canvas, nil: the picture is to be shown.
function V.farm(all, at, cx, cy, w, h, fine, draw)
  local lg, before = love.graphics, shown
  shown = farm
  lg.push("all")
  lg.reset()
  local ok, why = pcall(still, all, at, cx, cy, w, h, fine, draw)
  G.through = nil
  lg.pop()
  farm, shown = shown, before
  if ok then return farm.canvas end
  Land.fail(all.area, why)
end

function V.under(field, x, y)
  if not here or here.area ~= field.land then return nil end
  local eye, mx, my, fine, at = look(field)
  local k = density()
  local ax, ay = Land.under(here.area, eye, (x * k - mx) / fine, (y * k - my) / fine)
  if not ax then return nil end -- the sky
  return ax - at[1], ay - at[2]
end

function V.at(field, o)
  if not here or here.area ~= field.land then return nil end
  local eye, mx, my, fine, at = look(field, true)
  local px, py = o.x + at[1], o.y + at[2]
  local sx, sy, s = Land.spot(eye, px, py, height(o, px, py))
  local k = density()
  return (mx + sx * fine) / k, (my + sy * fine) / k, fine * s / k
end

return V
