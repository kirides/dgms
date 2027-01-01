-- Water and lava of the areas in 3D (src/ui/landview.lua) for graphics chips that can do more: foam along the shores and where
-- something falls in, waves that go the way it flows, the sky in it, crust and bubbles on lava. All of it is made of flat
-- colours with sharp edges, like the pictures of the game. Everything else has the simple shaders of landview.lua, and never
-- compiles these.
--   F.wanted(detail)          are they for this device, and this level of detail?
--   F.ready(area, detail, head, stand, colour)   loads what they need, or nothing;  head, stand, colour: how landview.lua begins
--                             a shader, where it puts a corner, and which colour that has
--   F.shader(area, p)         the one for a fluid or the sea of the area; nil: the simple one
--   F.send(shader, area, p, eye, t)   its colours and all it needs but `by` and what STAND does
--   F.copy(scene)             the picture so far, for a shader; and one through its size. scene: see src/ui/glass.lua
--   F.leave(), F.left()       the area, all views
--   F.apart(p)                is this one drawn later, by others? Like glass
-- For them: F.strong(), F.pfx(), F.grain(head), F.build(...), F.from(eye), F.MIRROR, F.heaven(area)
-- shores.png of an area, made by tools/places3d/shores.py, says how far away the shore is. Without it there is no foam.
local Settings = require("src.settings")
local Log = require("src.log")
local Sky = require("src.ui.sky")
local F = {}

local LEVELS = { high = true, medium = true }
local WEAK = { Vita = true, Web = true }
-- { fall, stream }, and those of water and lava by what they need, see `parts`
local shaders, broken
local kind, make = {}, nil -- of each shader; make(kind, parts) a new one
local known = {} -- the shader for each fluid of the area, { [sky in it?] = shader or false }
local map, of, falls, flows -- shores.png as an image, the area it is of, and whether something falls in or flows there
local blank, grain
local round, round_, rounded -- the picture for MIRROR, of which one, and the shader for it

local able
-- OpenGL ES 3.1 and more: what is older belongs to phones that have enough to do with the land
local function strong()
  if able == nil then
    able = false
    local lg = love.graphics
    if lg and lg.getSupported and not WEAK[love._os or ""] and love.getVersion() >= 12 then
      local has = lg.getSupported()
      able = (has.glsl3 and has.glsl4) and true or false
    end
  end
  return able
end

F.strong = strong
-- The setting "pfx", as far as this device can do it: 0 "off" to 3 "high"
local PFX = { low = 1, medium = 2, high = 3 }
function F.pfx() return strong() and PFX[Settings.pfx] or 0 end
function F.wanted(detail) return LEVELS[detail] == true and not broken and strong() end

local NOISE = [[
  uniform Image grain; // see GRAIN
  // How coarse grain may be where one px of the canvas covers so many of the ground: set by effect() first. The lookups say it
  // themselves, so they may stand behind an if: most of them are only needed near a shore, or where something falls in
  float coarse;
  void covers(float px) { coarse = log2(max(px, 0.0001) * 8.0); }
  // p: in cells, LOG(so many px has the smallest side of one). pair: two that have nothing to do with each other
  TONE float noise(vec2 p, float cell) { return textureLod(grain, p / 64.0, coarse - cell).r; }
  TONE vec2 pair(vec2 p, float cell) { return textureLod(grain, p / 64.0, coarse - cell).rb; }
  TONE float edge(TONE float at, TONE float v, TONE float soft) { return smoothstep(at - soft, at + soft, v); } // sharp, but without steps
]]

-- What the surfaces have in common: where one is on the ground, and what shores.png says there. In px of space, so that a
-- step to the south is as long as one to the east
local SURFACE = [[
  uniform float by;
  uniform float time;
  uniform Image shores;
  uniform vec4 sheet; // one through its size in px of the area, how far it reaches, 1: there is one
  uniform vec3 basin; // the middle and radius of a round one with a spring in it, or 0
  vec4 shore(vec2 p) {
    if (basin.z > 0.0) {
      float away = length((p - basin.xy) * vec2(1.0, 2.0));
      return vec4(max(0.0, basin.z - away), 2.0 * away + 2.0, 0.0, 0.0);
    }
    vec2 uv = p * sheet.xy;
    vec4 s = Texel(shores, uv);
    vec2 q = abs(uv - 0.5);
    float in_ = sheet.w * step(max(q.x, q.y), 0.5);
    return vec4(mix(vec2(999.0), s.rg * sheet.z, in_), mix(vec2(0.0), s.ba * 2.0 - 1.0039, in_));
  }
]]

-- What of the sky is seen in the direction r. heaven: see F.heaven
F.MIRROR = [[
  uniform Image heaven;
  TONE vec3 mirrored(vec3 r) { return textureLod(heaven, r.xy / (2.0 + 2.0 * max(r.z, 0.0)) + 0.5, 0.0).rgb; }
]]
-- The upper half of the sky (src/ui/sky.lua), round: straight up in the middle, the horizon at the edge. Once worked out as a
-- picture, so that nobody needs an angle in each px. Beyond the edge the horizon goes on
local ROUND = 512
local HEAVEN = [[
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    vec3 k = vec3(0.0);
    for (int i = 0; i < 4; i++) {
      vec2 q = 2.0 * (uv + (vec2(mod(float(i), 2.0), floor(float(i) / 2.0)) - 0.5) / 1024.0) - 1.0;
      float far = dot(q, q);
      vec3 r = far < 1.0 ? vec3(2.0 * q, 1.0 - far) / (1.0 + far) : vec3(q / sqrt(far), 0.0);
      // sky.lua: the angle is 0.45 s + 0.55 s^3. This is the s for it, right to 0.003
      float z = clamp(r.z, 0.0, 1.0), a = sqrt(1.0 - z);
      float s = z * (0.99715 + a * (-0.38418 + a * (0.66946 + a * (-0.2528 + a * 0.47274))));
      k += textureLod(t, vec2(atan(r.x, -r.y) / 6.2831853 + 0.5, 0.5 - 0.5 * s), 0.0).rgb;
    }
    return vec4(k * 0.25, 1.0);
  }
]]

local WATER = NOISE
  .. SURFACE
  .. [[
  uniform vec3 light;  // of the waves, and what is darker than the water
  uniform vec3 shade;
  uniform vec4 from;   // where the eye is, w: 1 in perspective, else the way it looks
  uniform vec3 film;   // how much one sees of the water itself, of the net of light in it, and of the foam
  uniform float skies; // how much of the sky is seen in it
  uniform Image picture; // for water that is painted on the land: the picture so far, one through its size, 1: there is one
  uniform vec3 room;
]]
  .. F.MIRROR
  .. [[
  // the net of light that the sun draws through waves
  TONE float net(vec2 p, TONE float px) {
    vec2 bend = pair(p / 26.0 + time * vec2(0.16, -0.13), LOG(26)) - 0.5;
    return 1.0 - edge(0.045, textureLod(grain, (p / 30.0 + bend * 0.9) / 16.0, coarse - LOG(7.5)).g, 0.03 + px / 40.0);
  }
  // short curved lines that come and go, each in its own piece of the ground
  TONE float glints(vec2 p, TONE float px) {
    const vec2 room = vec2(50.0, 44.0);
    float line = floor(p.y / room.y);
    p.x += room.x * 0.41 * mod(line, 2.0);
    vec2 cell = floor(p / room), in_ = p - cell * room;
    vec2 n = textureLod(grain, (cell + 0.0625) / 64.0, 0.0).rb; // the middle of the px at a corner: any chance
    vec2 d = in_ - room * (vec2(0.3, 0.25) + vec2(0.4, 0.5) * n);
    float len = d.x / (5.5 + 9.5 * n.y); // the long ones are paler
    len = min(len * len, 1.0); // 1 at its ends
    float life = sin(time * (0.5 + 0.4 * n.y) + 40.0 * n.x);
    TONE float thick = 1.7 * max(0.0, 1.0 - len) * smoothstep(0.0, 0.6, life);
    return step(0.4, n.x) * step(len, 0.9999) * edge(0.0, thick - abs(d.y + 1.6 - len * (6.4 - 3.2 * len)), px * 0.6) * min(1.0, 2.5 / px) * (1.0 - 0.3 * n.y);
  }
  CLOSE
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    CLOSER
    vec4 s = shore(at.xy);
    vec2 p = at.xy * vec2(1.0, 2.0);
    float px = max(length(dFdx(p)), length(dFdy(p))); // so much of the ground is in one px of the canvas
    covers(px);
    float quick = length(s.zw);
    vec2 way = mix(vec2(3.0, 1.0), s.zw * 26.0, min(1.0, quick * 2.0));
    vec2 f = p - way * mod(time, 400.0);
    TONE float near = exp(-px * 0.35);

    // two tones, slowly changing places
    TONE float big = noise(p / 31.0 + time * 0.08, LOG(31));
    big = noise(f / 74.0 + 0.4 * big, LOG(74)) * 0.65 + noise(f / 29.0 - time * 0.05, LOG(29)) * 0.35;
    TONE vec3 k = mix(shade, c.rgb, edge(0.42, big, 0.02 + px / 60.0));
    k = mix(k, mix(c.rgb, light, 0.16), edge(0.64, big, 0.02 + px / 60.0) * 0.8);
    // Near the shore: lighter where it is not deep; foam along it, and a second line that leaves it. Nothing of that reaches
    // further than this
    TONE float foam = 0.0;
    if (s.x < 22.0 + px) {
      TONE float wobble = noise(p / 11.0 + vec2(time * 0.35, -time * 0.2), LOG(11)) - 0.5, far = s.x + wobble * 5.0;
      k = mix(k, mix(c.rgb, light, 0.4), (1.0 - edge(13.0, far, 0.5 + px)) * 0.55 * near);
      TONE vec2 slow = pair(p / 75.0, LOG(75));
      TONE float breath = 1.9 + 0.9 * sin(time * 0.9 + 6.0 * slow.x);
      foam = 1.0 - edge(breath, s.x + wobble * 2.4, 0.35 + px * 0.5);
      TONE float leaves = fract(time * 0.13 + slow.y * 0.7), ring = abs(far - 3.0 - 15.0 * leaves);
      foam = max(foam, (1.0 - edge(0.9 * (1.0 - leaves), ring, 0.3 + px * 0.5)) * edge(0.42, noise(p / 17.0 + 7.0, LOG(17)), 0.05) * (1.0 - leaves));
    }
#ifdef FALLS
    // all around what falls in
    if (s.y < max(60.0, 31.0 + px)) {
      TONE float boil = noise(p / 6.0 + vec2(0.0, time * 2.2), LOG(6)) * 0.6 + noise(p / 13.0 - vec2(time * 1.3, 0.0), LOG(13)) * 0.4;
      foam = max(foam, edge(s.y / 26.0, boil + 0.12, 0.05 + px / 30.0));
      TONE float waves = abs(fract(s.y / 15.0 - time * 0.55) - 0.5);
      foam = max(foam, (1.0 - edge(0.09, waves, 0.05 + px / 30.0)) * edge(0.35, boil, 0.1) * smoothstep(60.0, 20.0, s.y) * 0.8);
    }
#endif
    foam *= film.z;

    // the sky, the more the flatter one looks at it
    TONE float sky = 0.0;
#ifdef SKY
    vec3 look = from.w > 0.5 ? normalize(vec3(p, at.z * 1.1547005) - from.xyz) : from.xyz;
    TONE vec2 tilt = pair(p / vec2(21.0, 10.5) + vec2(time * 0.1, time * 0.4), LOG(10.5)) - 0.5;
    vec3 up = normalize(vec3(tilt * 0.22 * near, 1.0));
    TONE float flat_ = 1.0 - clamp(-dot(look, up), 0.0, 1.0);
    sky = skies * (0.04 + 0.62 * flat_ * flat_ * flat_);
    k = mix(k, mirrored(reflect(look, up)), sky);
#endif

    // light on the waves
    TONE float g = quick > 0.3 ? 0.0 : glints(f + way * time * 0.6, px);
#ifdef FLOWS
    if (quick > 0.2) { // streaks where it flows
      vec2 along = s.zw / quick;
      vec2 r = vec2(dot(f, along) / 34.0, dot(f, vec2(-along.y, along.x)) / 4.5) + noise(p / 40.0, LOG(40));
      g = max(g, smoothstep(0.2, 0.6, quick) * edge(0.79, noise(r, LOG(4.5)), 0.03 + px / 20.0) * near);
    }
#endif
    TONE float web = 0.0;
#ifdef NET
    web = film.y * near * net(p + way * time * 0.3, px);
    k = mix(k, light, web);
#endif
    k = mix(k, light, g * 0.9);

    TONE vec3 white = mix(light, vec3(1.0), 0.6);
    k = mix(k, white, foam * mix(0.35, 0.95, near));
    TONE float all_ = max(max(foam * 0.9, sky), max(web, g * 0.9));
#ifdef PICTURE
    if (room.z > 0.5) {
      // of what is painted only the shadows stay: its lines would stand still under those that move
      const vec3 eyes = vec3(0.3, 0.6, 0.1);
      k *= clamp(dot(Texel(picture, dot_ * room.xy).rgb + by, eyes) / dot(c.rgb, eyes), 0.35, 1.0);
      return vec4(max(k - by, vec3(0.0)), 1.0);
    }
#endif
    return vec4(max(k - by, vec3(0.0)), mix(film.x, 1.0, all_));
  }
]]

local LAVA = NOISE
  .. SURFACE
  .. [[
  uniform vec3 bright;
  // rings that grow and burst
  TONE vec2 bubbles(vec2 p, float room, float px) {
    vec2 cell = floor(p / room);
    vec2 n_ = textureLod(grain, (cell + 0.0625) / 64.0, 0.0).rb; // the middle of the px at a corner: any chance
    float n = n_.x, m = n_.y;
    float age = fract(time * (0.10 + 0.08 * m) + n) * 4.0; // the most of the time there is none
    vec2 d = p - (cell + 0.25 + 0.5 * vec2(m, fract(37.0 * n + 91.0 * m))) * room;
    float r = age < 1.0 ? 5.5 * sqrt(age) : 5.5 + 9.0 * (age - 1.0);
    float away = length(d) - r;
    float line = 1.0 - edge(age < 1.0 ? 1.1 : 1.1 - 1.8 * (age - 1.0), abs(away), 0.3 + px * 0.5);
    return step(0.45, n) * step(age, 1.6) * vec2(line, age < 1.0 ? 1.0 - edge(0.0, away, 0.3 + px * 0.5) : 0.0);
  }
  CLOSE
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    CLOSER
    vec4 s = shore(at.xy);
    vec2 p = at.xy * vec2(1.0, 2.0);
    float px = max(length(dFdx(p)), length(dFdy(p))), near = exp(-px * 0.3);
    covers(px);
    vec2 way = mix(vec2(1.6, 0.9), s.zw * 12.0, min(1.0, length(s.zw) * 2.0));
    vec2 f = p - way * mod(time, 400.0);
    vec2 bend = pair(f / 47.0 + time * vec2(0.03, -0.03), LOG(47)) * 1.5;
    float n = noise(f / 63.0 + bend, LOG(40)) * 0.62 + noise(f / 24.0 + bend * 1.6, LOG(17)) * 0.38;
    TONE vec3 dark = c.rgb * vec3(0.76, 0.35, 0.6), hot = mix(bright, vec3(1.0, 0.72, 0.1), 0.35), white = vec3(1.0, 0.86, 0.35);
    TONE float soft = 0.012 + px / 90.0;
    TONE float crust = 1.0 - edge(0.40, n, soft);
    TONE vec3 k = mix(c.rgb, dark, crust * 0.75 * near);
    // it glows between the plates, stronger and weaker
    TONE float pulse = 0.75 + 0.25 * sin(time * 0.8 + 5.0 * bend.x);
    TONE float seam = 1.0 - edge(0.017 * pulse, abs(n - 0.415), soft * 0.8);
    k = mix(k, bright, seam * near);
    k = mix(k, mix(c.rgb, bright, 0.45), edge(0.66, n, soft) * 0.9 * near);
    TONE vec2 b = bubbles(p, 88.0, px);
    k = mix(k, mix(c.rgb, bright, 0.6), b.y);
    k = mix(k, hot, b.x);
    // hottest where it touches something
    if (s.x < 10.6 + px) {
      TONE float wobble = noise(p / 9.0 + vec2(time * 0.25, -time * 0.15), LOG(9)) - 0.5, far = s.x + wobble * 5.0;
      k = mix(k, bright, 1.0 - edge(6.5 * pulse + 1.0, far, 0.5 + px * 0.5));
      k = mix(k, hot, 1.0 - edge(3.0 * pulse, far, 0.4 + px * 0.5));
      k = mix(k, white, 1.0 - edge(0.9 * pulse, s.x + wobble * 2.0, 0.4 + px * 0.5));
    }
#ifdef FALLS
    if (s.y < 41.0 + px * 1.2) {
      TONE float boil = noise(p / 7.0 + vec2(0.0, time * 1.1), LOG(7)) * 0.6 + noise(p / 15.0 - vec2(time * 0.7, 0.0), LOG(15)) * 0.4;
      k = mix(k, hot, edge(s.y / 34.0, boil + 0.14, 0.05 + px / 30.0));
      k = mix(k, white, edge(s.y / 18.0, boil, 0.05 + px / 30.0));
    }
#endif
    return vec4(max(k - by, vec3(0.0)), 1.0);
  }
]]

-- at: px across a fall and from its top down, z: the height
local FALL = NOISE
  .. [[
  uniform float by;
  uniform float time;
  uniform vec3 bright;
  uniform vec3 white;
  uniform vec2 ends; // how high its foot is, how fast it falls
  float strands(vec2 p, vec2 size, float speed) {
    float cell = log2(size.x);
    float ahead = 0.55 * size.y * noise(vec2(p.x / size.x * 1.7, 9.0), cell - 0.77); // not all of it at the same time
    return noise(vec2(p.x / size.x, (p.y - ahead - time * speed) / size.y), cell);
  }
  CLOSE
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    CLOSER
    vec2 p = at.xy;
    float px = max(length(dFdx(p)), length(dFdy(p))), near = exp(-px * 0.25);
    covers(px);
    p.x += 1.8 * (noise(vec2(p.x / 14.0, p.y / 30.0 - time * 1.2), LOG(14)) - 0.5);
    TONE float soft = 0.03 + px / 24.0;
    TONE float wide = strands(p, vec2(11.0, 46.0), ends.y), thin = strands(p + 31.0, vec2(4.5, 27.0), ends.y * 1.35);
    TONE vec3 k = mix(c.rgb * 0.86, c.rgb, edge(0.34, wide, soft));
    k = mix(k, mix(c.rgb, bright, 0.55), edge(0.52, wide, soft) * mix(0.6, 1.0, near));
    k = mix(k, bright, edge(0.63, thin, soft) * mix(0.5, 1.0, near));
    // white where it breaks over the edge, and where it arrives
    if (min(at.y / 9.0, (at.z - ends.x) / 22.0) < 1.08 + px / 20.0) {
      TONE float froth = noise(p / vec2(5.0, 7.0) - vec2(0.0, time * ends.y / 7.0), LOG(5)) * 0.6 + noise(p / vec2(11.0, 13.0) - vec2(0.0, time * ends.y / 16.0), LOG(11)) * 0.4;
      k = mix(k, white, edge(at.y / 9.0, froth, 0.08 + px / 20.0) * 0.8);
      k = mix(k, white, edge((at.z - ends.x) / 22.0, froth, 0.08 + px / 20.0));
    }
    return vec4(max(k - by, vec3(0.0)), 1.0);
  }
]]

-- Thin water that falls freely, as from a fountain: one sees through it. at: as for FALL
local STREAM = NOISE
  .. [[
  uniform float by;
  uniform float time;
  uniform vec3 bright;
  uniform vec3 white;
  uniform vec2 ends;
  CLOSE
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    CLOSER
    vec2 p = at.xy;
    float px = max(length(dFdx(p)), length(dFdy(p))), soft = 0.05 + px / 20.0;
    covers(px);
    // it gets faster on its way down, so what it carries gets longer
    float down = sqrt(p.y + 4.0) * 9.0 - time * ends.y * 0.62;
    TONE float wide = noise(vec2(p.x / 4.2 + 3.0, down / 15.0), LOG(4.2)), thin = noise(vec2(p.x / 1.7 + 11.0, down / 8.0), LOG(1.7));
    TONE vec4 k = vec4(c.rgb, 0.34);
    k = mix(k, vec4(mix(c.rgb, bright, 0.5), 0.62), edge(0.46, wide, soft));
    k = mix(k, vec4(bright, 0.88), edge(0.66, thin, soft));
    // drops where it arrives
    float up = at.z - ends.x;
    if (up < 9.2 + px * 0.45) {
      TONE float froth = noise(vec2(p.x / 2.2, up / 3.0 + time * 3.0), LOG(2.2)) * 0.55 + noise(vec2(p.x / 4.0 + 20.0, up / 5.0 - time * 4.0), LOG(4)) * 0.45;
      k = mix(k, vec4(white, 0.85), edge(0.12 + up / 9.0, froth, 0.14 + px / 20.0));
    }
    return vec4(max(k.rgb - by, vec3(0.0)), k.a);
  }
]]

local FINE = "\n#ifdef GL_ES\nprecision highp float;\n#endif\n"
-- For colours and shares: phones work twice as fast with fewer digits, which are too few for a place on the map
local TONE = "#ifdef GL_ES\n#define TONE mediump\n#else\n#define TONE\n#endif\n"
-- r: noise, g: how far it is to the edges of cells like those of a net, b: other noise, in 64, 16 and 64 cells that repeat:
-- once worked out as a picture, for many of them in each px would be too much
local SIDE = 512
local GRAIN = [[
  float chance(vec2 p, float n) {
    vec3 q = fract(vec3(mod(p, n).xyx) * 0.1031 + 0.07);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
  }
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    vec2 p = uv * 64.0, i = floor(p), f = p - i, o = vec2(1.0, 0.0);
    f = f * f * (3.0 - 2.0 * f);
    float n = mix(mix(chance(i, 64.0), chance(i + o.xy, 64.0), f.x), mix(chance(i + o.yx, 64.0), chance(i + o.xx, 64.0), f.x), f.y);
    vec4 q = vec4(mod(i, 64.0), mod(i + 1.0, 64.0)) + 101.0; // the same for other numbers
    float n2 = mix(mix(chance(q.xy, 211.0), chance(q.zy, 211.0), f.x), mix(chance(q.xw, 211.0), chance(q.zw, 211.0), f.x), f.y);
    p = uv * 16.0;
    i = floor(p);
    float a = 9.0, b = 9.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
      vec2 g = i + vec2(float(x), float(y));
      float e = length(g + 0.5 + 0.8 * (vec2(chance(g, 16.0), chance(g.yx + 5.0, 16.0)) - 0.5) - p);
      if (e < a) { b = a; a = e; } else b = min(b, e);
    }
    return vec4(n, min(1.0, b - a), n2, 1.0);
  }
]]
local function grained(head)
  local lg = love.graphics
  local formats, made = lg.getTextureFormats({ canvas = true, readable = true })
  for _, format in ipairs({ "rgb10a2", "rgba16f", "rgba8" }) do
    if formats[format] and not made then
      local ok, canvas = pcall(lg.newCanvas, SIDE, SIDE, { format = format, mipmaps = "manual", dpiscale = 1 })
      made = ok and canvas or nil
    end
  end
  if not made then error("no canvas for the noise", 0) end
  local one, shader =
    lg.newImage(love.image.newImageData(1, 1)),
    lg.newShader(
      head
        .. "#ifdef PIXEL"
        .. FINE
        .. GRAIN:gsub("  vec4 effect", FINE:gsub("highp", "mediump") .. "%0"):gsub("vec2 dot_%) {", "%0" .. FINE)
        .. "\n#endif"
    )
  lg.push("all")
  lg.reset()
  lg.setCanvas(made)
  lg.setBlendMode("replace", "premultiplied")
  lg.setShader(shader)
  lg.draw(one, 0, 0, 0, SIDE, SIDE)
  lg.pop()
  made:generateMipmaps()
  made:setFilter("linear", "linear")
  made:setWrap("repeat", "repeat")
  one:release()
  shader:release()
  return made
end

-- A shader for a mesh of an area. where: what its corners hand on besides `at`; pixel: with CLOSE before effect() and CLOSER as
-- its first line; more: other varyings
function F.build(head, stand, colour, where, pixel, more)
  -- With less than "highp" phones count too coarsely for a whole area. LÖVE has declared effect() with "mediump"
  pixel = pixel:gsub("LOG%(([%d.]+)%)", function(n) return ("%.3f"):format(math.log(n) / math.log(2)) end)
  pixel = pixel:gsub("CLOSER", FINE):gsub("CLOSE", FINE:gsub("highp", "mediump"))
  local corner = stand:gsub("REST", colour .. where)
  return love.graphics.newShader(
    ("%s#ifdef GL_ES\n#define FAR highp\n#else\n#define FAR\n#endif\nvarying FAR vec3 at;\n%s#ifdef VERTEX\n%s\n#endif\n#ifdef PIXEL\n%s\n%s\n#endif"):format(
      head,
      more or "",
      corner,
      TONE .. FINE,
      pixel
    )
  )
end

-- What is in it: see GRAIN
function F.grain(head)
  grain = grain or grained(head)
  return grain
end

-- What a surface needs of its shader. What it doesn't is not even in there: small chips work out both sides of an if
local function parts(p, hot, sky)
  local need = (falls or p.round) and "#define FALLS\n" or ""
  if hot then return need end
  if flows then need = need .. "#define FLOWS\n" end
  if (p.net or 0) > 0 then need = need .. "#define NET\n" end
  if p.over == 1 then need = need .. "#define PICTURE\n" end
  if sky then need = need .. "#define SKY\n" end
  return need
end

local AT, DOWN = "at = v.xyz;", "at = vec3(VertexTexCoord.xy * 1024.0, v.z);"
local CODE = { water = { AT, WATER }, lava = { AT, LAVA }, fall = { DOWN, FALL }, stream = { DOWN, STREAM } }
local function compiler(head, stand, colour)
  F.grain(head)
  return function(which, need)
    local s = F.build(head, stand, colour, CODE[which][1], need .. CODE[which][2])
    kind[s] = which
    s:send("grain", grain)
    return s
  end
end

-- The one for a fluid or the sea, made when it is first asked for
local function shaderOf(which, need)
  local key = which .. need
  if shaders[key] == nil then
    local ok, made = pcall(make, which, need)
    shaders[key] = ok and made or false
    if not ok then Log.warn("mod", "%s stays simple: %s", which, tostring(made)) end
  end
  return shaders[key] or nil
end

-- The sky of the area for MIRROR; nil: it has none
function F.heaven(area)
  local sky = Sky.picture(area)
  if not sky then return nil end
  if round_ == sky then return round end
  local lg = love.graphics
  rounded = rounded
    or lg.newShader("#pragma language glsl3\n#ifdef PIXEL\n" .. HEAVEN:gsub("vec2 dot_%) {", "%0" .. FINE) .. "\n#endif")
  round = round or lg.newCanvas(ROUND, ROUND, { dpiscale = 1 })
  round:setFilter("linear", "linear")
  round:setWrap("clamp", "clamp")
  lg.push("all")
  lg.reset()
  lg.setCanvas(round)
  lg.setBlendMode("replace", "premultiplied")
  lg.setShader(rounded)
  lg.draw(sky, 0, 0, 0, ROUND / sky:getWidth(), ROUND / sky:getHeight())
  lg.pop()
  round_ = sky
  return round
end

-- Does one of the films need the picture so far?
function F.covers(area)
  for _, p in ipairs(area.films or {}) do
    if p.over == 1 then return true end
  end
  return false
end

-- What is drawn so far, to look it up while drawing on: the picture, and one through its size
local behind
function F.copy(scene)
  local lg = love.graphics
  local w, h = scene.canvas:getDimensions()
  if not behind or behind:getWidth() ~= w or behind:getHeight() ~= h then
    if behind then behind:release() end
    behind = lg.newCanvas(w, h, { dpiscale = 1 })
    behind:setFilter("linear", "linear")
    behind:setWrap("clamp", "clamp")
  end
  lg.setCanvas(behind)
  lg.setShader()
  lg.setDepthMode()
  lg.setBlendMode("replace", "premultiplied")
  lg.setColor(1, 1, 1)
  lg.draw(scene.canvas)
  scene.bind()
  return behind, { 1 / w, 1 / h }
end

-- The view is left
function F.left()
  F.leave()
  if behind then behind:release() end
  behind = nil
end

function F.leave()
  if map then map:release() end
  if round then round:release() end
  map, of, falls, flows, round, round_ = nil, nil, nil, nil, nil, nil
  known = {}
end

function F.ready(area, detail, head, stand, colour)
  if not F.wanted(detail) then return F.leave() end
  local some = area.sea or area.films and area.films[1]
  for _, p in ipairs(area.fluids or {}) do
    some = some or not F.apart(p)
  end
  if not some then return F.leave() end
  if not shaders then
    local ok, made = pcall(compiler, head, stand, colour)
    if not ok then
      broken = true
      return Log.warn("mod", "water and lava stay simple: %s", tostring(made))
    end
    shaders, make = {}, made
  end
  if of == area then return end
  F.leave()
  of = area
  local s = area.shores
  local bytes = s and area.read(s.file)
  local ok, image = pcall(function()
    if not bytes then return nil end
    local data = love.image.newImageData(love.filesystem.newFileData(bytes, s.file))
    falls, flows = false, false
    for y = 0, data:getHeight() - 1, 3 do -- both are larger than that, and each px takes phones too long
      for x = 0, data:getWidth() - 1, 3 do
        local _, g, b, a = data:getPixel(x, y)
        if g * s.reach < 60 then falls = true end
        if math.abs(b - 0.502) > 0.01 or math.abs(a - 0.502) > 0.01 then flows = true end
      end
      if falls and flows then break end
    end
    local made = love.graphics.newImage(data, { linear = true })
    data:release()
    made:setFilter("linear", "linear")
    made:setWrap("clamp", "clamp")
    return made
  end)
  if ok then map = image end
  -- now, and not when they come into view
  for _, list in ipairs({ { area.sea }, area.films or {}, area.fluids or {} }) do
    for _, p in ipairs(list) do
      F.shader(area, p)
    end
  end
end

-- Is it drawn when all the rest is there, since one sees through it?
function F.thin(area, p) return p.kind == "stream" and F.shader(area, p) ~= nil end

function F.apart(p) return p.kind == "glass" or p.kind == "glow" end

local function lava(p) return p.kind == "lava" or not p.kind and p.colour[1] > 0.6 and p.colour[3] < 0.35 end

function F.shader(area, p)
  if not shaders or of ~= area or F.apart(p) then return nil end
  if p.kind == "stream" or p.fall then return shaderOf(p.kind == "stream" and "stream" or "fall", "") end
  local sky = Settings.reflections and not p.bed and Sky.picture(area) ~= nil
  local mine = known[p]
  if not mine then
    mine = {}
    known[p] = mine
  end
  if mine[sky] == nil then
    local hot = lava(p)
    mine[sky] = shaderOf(hot and "lava" or "water", parts(p, hot, sky)) or false
  end
  return mine[sky] or nil
end

-- Where the eye is, in px of space, and a 1; without perspective the way it looks, and a 0
function F.from(eye)
  -- into the picture, see STAND in landview.lua
  local x, y, z = eye.sin * eye.flat, -eye.cos * eye.flat, -eye.down
  if not eye.far then return { x, y, z, 0 } end
  return { eye.x - x * eye.far, 2 * eye.y - y * eye.far, eye.h * 1.1547005 - z * eye.far, 1 }
end

-- picture, room: see F.copy, for what covers painted water (over = 1)
function F.send(shader, area, p, eye, t, picture, room)
  local which = kind[shader]
  shader:send("time", t % 1000)
  if which ~= "water" then shader:send("bright", p.bright or { 1, 0.4, 0 }) end
  if which == "fall" or which == "stream" then
    local b, hot = p.bright, lava(p)
    shader:send("white", hot and { 1, 0.86, 0.35 } or { 0.4 + 0.6 * b[1], 0.4 + 0.6 * b[2], 0.4 + 0.6 * b[3] })
    return shader:send("ends", { p.space and p.space[3] or -1e6, hot and 34 or 95 })
  end
  if not blank then blank = love.graphics.newImage(love.image.newImageData(1, 1)) end
  shader:send("shores", map or blank)
  if map then
    local w, h = map:getDimensions()
    shader:send("sheet", { 1 / (w * area.shores.cell), 1 / (h * area.shores.cell), area.shores.reach, 1 })
  else
    shader:send("sheet", { 0, 0, 0, 0 })
  end
  shader:send("basin", p.round or { 0, 0, 0 })
  if which ~= "water" then return end
  -- in some areas the waves of the game are darker than the water, then what is light comes from the water itself
  local c, b = p.colour, p.bright or { 0.62, 0.66, 0.96 }
  local dark = b[1] + 2 * b[2] + b[3] < c[1] + 2 * c[2] + c[3]
  local function mixed(x, y, k) return { x[1] + (y[1] - x[1]) * k, x[2] + (y[2] - x[2]) * k, x[3] + (y[3] - x[3]) * k } end
  shader:send("light", dark and mixed(c, { 1, 1, 1 }, 0.5) or b)
  local painted = picture and p.over == 1
  shader:send(
    "shade",
    dark and mixed(c, b, 0.4) or painted and { c[1] * 0.86, c[2] * 0.95, c[3] * 0.99 } or mixed(c, { 0, 0, 0 }, 0.1)
  )
  if shader:hasUniform("picture") then
    shader:send("picture", painted and picture or blank)
    shader:send("room", painted and { room[1], room[2], 1 } or { 0, 0, 0 })
  end
  shader:send("film", { p.over or p.alpha or p == area.sea and 0.86 or 1, p.net or 0, p.foam or 1 })
  if not shader:hasUniform("heaven") then return end
  local sky = eye.far and F.heaven(area)
  shader:send("from", F.from(eye))
  shader:send("heaven", sky or blank)
  shader:send("skies", sky and 1 or 0)
end

return F
