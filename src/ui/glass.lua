-- The glass of the areas in 3D (src/ui/landview.lua): `kind = "glass"` among the fluids of an area. The setting "glass" says how
-- it looks: "simple": as a surface one cannot look through, as in the pictures of the game; "translucent": what is behind it is
-- seen through it, and the sky in it; "refractions": what is behind it is also bent. What cannot do that has the simple one, and
-- never compiles the others.
--   Glass.draw(all, scene)   all panes in the view. scene: { send, seen, dark, eye, head, stand, colour, canvas, bind }, see there;
--                            canvas: the picture so far, bind(): goes on drawing in it
--   Glass.leave()
local Settings = require("src.settings")
local Log = require("src.log")
local Fluids = require("src.ui.fluids")
local Sky = require("src.ui.sky")
local Glass = {}

local shaders = {} -- by the setting; false: this device can't
local behind -- a copy of the picture, for "refractions"
local blank

-- One tone for each side of it, and nothing else: also for the weakest devices
local SIMPLE = [[
  uniform float by;
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    return vec4(max(c.rgb * (0.93 + 0.07 * max(0.0, facing.z) + 0.03 * facing.x) - by, vec3(0.0)), 1.0);
  }
]]

-- Layers over what is behind the pane: its own colour, a shine that wanders as one walks past, the sky
local CLEAR = [[
  uniform float by;
  uniform vec4 from;
  uniform vec3 light;
  uniform vec3 tint;
  uniform float skies;
  void over(inout vec4 k, vec3 c, float a) { k = vec4(mix(k.rgb, c, a), mix(k.a, 1.0, a)); }
  CLOSE
  vec4 effect(vec4 c, Image t, vec2 uv, vec2 dot_) {
    CLOSER
    vec3 p = at * vec3(1.0, 2.0, 1.1547005), n = normalize(facing);
    vec3 look = from.w > 0.5 ? normalize(p - from.xyz) : from.xyz;
    float flat_ = 1.0 - clamp(-dot(look, n), 0.0, 1.0);
    flat_ *= flat_;
    // the flatter one looks into it, the more glass is on the way
    vec4 k = vec4(0.0);
    over(k, tint, 0.30 + 0.25 * flat_);
    over(k, tint * 0.8, 0.22 * (1.0 - abs(n.z)));
    // the shine: a wide and a narrow band
    float s = dot(p.xy, vec2(0.8, 0.6)) + 0.9 * p.z + 90.0 * dot(look.xy, vec2(0.8, -0.6)), px = fwidth(s);
    float band = fract(s / 96.0) * 96.0;
    float shine = smoothstep(px, -px, abs(band - 30.0) - 9.0) + smoothstep(px, -px, abs(band - 47.0) - 2.5);
    over(k, light, shine * 0.42 * max(0.0, n.z) * min(1.0, 12.0 / px));
    // where the edges are cut: they slant. Panes lie or stand upright, whichever way they are turned
    over(k, light, 0.75 * smoothstep(0.02, 0.2, 1.0 - max(abs(n.z), length(n.xy))));
    if (skies > 0.0) over(k, mirrored(reflect(look, n)), 0.05 + 0.45 * flat_ * flat_);
    k.rgb = max(k.rgb - by * k.a, vec3(0.0));
    REST
  }
]]
local ENDS = {
  translucent = "return k;",
  -- What is seen through it lies somewhat behind it, and light of each colour is bent a little differently
  refractions = [[
    vec3 bend = refract(look, normalize(n + 0.05 * vec3(sin(p.y / 7.0 + p.x / 19.0), sin(p.x / 6.0 - p.z / 9.0), 0.0)), 0.72) - look;
    vec2 off = vec2(bend.x * side.x + bend.y * side.y, (bend.y * side.x - bend.x * side.y) * side.z - bend.z * side.w) * 15.0 * near;
    vec3 b;
    b.r = Texel(picture, (dot_ + off * 0.93) * room).r;
    b.g = Texel(picture, (dot_ + off) * room).g;
    b.b = Texel(picture, (dot_ + off * 1.07) * room).b;
    return vec4(b * (1.0 - k.a) + k.rgb, 1.0);]],
}

local FACING = "facing = (VertexColor.rgb * 2.0 - 1.0) * vec3(1.0, -1.0, 1.0);"
local function make(kind, s)
  if kind == "simple" then
    return love.graphics.newShader(
      s.head
        .. "varying vec3 facing;\n#ifdef VERTEX\n"
        .. s.stand:gsub("REST", s.colour .. FACING)
        .. "\n#endif\n#ifdef PIXEL\n"
        .. SIMPLE
        .. "\n#endif"
    )
  end
  local bent = kind == "refractions"
  local pixel = CLEAR:gsub("REST", ENDS[kind])
  return Fluids.build(
    s.head,
    s.stand,
    s.colour,
    "at = v.xyz;" .. FACING .. (bent and "near = page.z / w;" or ""),
    Fluids.MIRROR .. (bent and "uniform Image picture;\nuniform vec2 room;\nuniform vec4 side;\n" or "") .. pixel,
    "varying vec3 facing;\n" .. (bent and "varying FAR float near;\n" or "")
  )
end

local function shader(kind, scene)
  if kind ~= "simple" and not Fluids.strong() then kind = "simple" end
  if shaders[kind] == nil then
    local ok, made = pcall(make, kind, scene)
    if not ok then Log.warn("mod", "no glass %s: %s", kind, tostring(made)) end
    shaders[kind] = ok and made or false
  end
  if shaders[kind] or kind == "simple" then return shaders[kind], kind end
  return shader("simple", scene)
end

local function copy(scene)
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

function Glass.leave()
  if behind then behind:release() end
  behind = nil
end

-- The colour of an area is the one of the surface, with all the light on it. Within the glass it is the same one, but fuller; one
-- that is full already stays. The palest gets as full as the slabs of Digi-Central
local FULL, MOST = math.log(0.223), 5.03
local function within(c)
  local top = math.max(c[1], c[2], c[3], 0.001)
  local least = math.max(math.min(c[1], c[2], c[3]) / top, 0.001)
  local by = least < 1 and math.max(1, math.min(MOST, FULL / math.log(least))) or 1
  return { top * (c[1] / top) ^ by, top * (c[2] / top) ^ by, top * (c[3] / top) ^ by }
end

function Glass.draw(all, scene)
  local lg, use, kind = love.graphics, nil, nil
  local eye, area = scene.eye, all.area
  for i, p in ipairs(area.fluids or {}) do
    if p.kind == "glass" and scene.seen(p) then
      if not use then
        use, kind = shader(Settings.glass, scene)
        if not use then return end
        if kind == "refractions" then
          local picture, room = copy(scene)
          use:send("picture", picture)
          use:send("room", room)
        end
        scene.send(use)
        lg.setShader(use)
        use:send("by", scene.dark)
        lg.setMeshCullMode("back")
        if kind == "simple" then
          lg.setDepthMode("less", true)
          lg.setBlendMode("replace", "premultiplied")
        else
          lg.setDepthMode("lequal", false)
          lg.setBlendMode("alpha", "premultiplied")
          use:send("from", Fluids.from(eye))
          local sky = eye.far and Sky.picture(area)
          if not blank then blank = lg.newImage(love.image.newImageData(1, 1)) end
          use:send("heaven", sky or blank)
          use:send("skies", sky and 1 or 0)
        end
      end
      if kind ~= "simple" then
        use:send("light", p.bright or { 1, 1, 1 })
        use:send("tint", within(p.colour))
      end
      lg.setColor(p.colour[1], p.colour[2], p.colour[3], 1)
      lg.draw(all.fluids[i])
    end
  end
  lg.setMeshCullMode("none")
  lg.setBlendMode("alpha")
end

return Glass
