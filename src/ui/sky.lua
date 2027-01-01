-- The sky around an area in 3D (src/ui/landview.lua): one picture on the inside of a ball that is endlessly far away. Across it
-- goes once around, with the north in the middle and the east to the right; down from straight up to straight down, finest
-- around the horizon: s from 1 to -1 is 90 (0.45 s + 0.55 s^3) degrees above it.
--   S.ready(area, detail, place)   loads the picture for that level of detail, where the area has one: area.sky = "name" is
--                           for the files name_high.jpg, name_medium.jpg, name_low.jpg and name_lowest.jpg beside its meshes,
--                           area.skies = { [place] = "name" } for places with another one, like those where it is night
--   S.draw(area, eye, mx, my, fine, dark)   after the land, wherever nothing is
--   S.picture(area)   the picture itself, nil: there is none. For what mirrors it
--   S.leave()
local Log = require("src.log")
local S = {}

local RINGS, SIDES = 28, 48
local LEVELS = {
  high = { "high", "medium", "low", "lowest" },
  medium = { "medium", "low", "lowest", "high" },
  low = { "low", "lowest", "medium", "high" },
  lowest = { "lowest", "low", "medium", "high" },
  plain = { "lowest", "low", "medium", "high" },
}
-- The picture for "high" has 16 MB. The Vita needed five seconds for it, each time, until there was no room for it any more
local LARGEST = ({ Vita = "low", Android = "medium", iOS = "medium" })[love and love._os or ""]
if LARGEST then
  LEVELS.high = LEVELS[LARGEST]
  if LARGEST == "low" then LEVELS.medium = LEVELS.low end
end
local new = love and love.getVersion and love.getVersion() >= 12
-- With a white: see COLOUR in src/ui/landview.lua
local FORMAT = new and { { location = 0, format = "floatvec3" }, { location = 1, format = "floatvec2" }, { location = 2, format = "unorm8vec4" } }
  or { { "VertexPosition", "float", 3 }, { "VertexTexCoord", "float", 2 } }
local mesh, shader, image, of, level, kind

function S.leave()
  if image then image:release() end
  image, of, level, kind = nil, nil, nil, nil
end

function S.ready(area, detail, place)
  local own = area.skies and area.skies[place] or area.sky
  if of == area and level == detail and kind == own then return end
  S.leave()
  of, level, kind = area, detail, own
  if not own then return end
  local why, most = nil, math.huge
  for _, name in ipairs(LEVELS[detail] or LEVELS.high) do
    name = own .. "_" .. name .. ".jpg"
    local bytes = area.read(name)
    if bytes and #bytes < most then -- after one that failed only smaller ones
      local ok, made = pcall(function()
        local data = love.image.newImageData(love.filesystem.newFileData(bytes, name))
        local made, err = pcall(love.graphics.newImage, data) -- it is always seen larger than it is: without mipmaps
        data:release()
        return made and err or error(err, 0)
      end)
      if ok then
        image = made
        image:setFilter("linear", "linear")
        image:setWrap("repeat", "clamp")
        return
      end
      why, most = made, #bytes
    end
  end
  -- an area without its sky is better than none
  if why then Log.warn("mod", "3D area %s, sky: %s", tostring(area.name), tostring(why)) end
end

local function ball()
  local list, map = {}, {}
  for r = 0, RINGS do
    local s = 1 - 2 * r / RINGS
    local up = math.rad(90 * (0.45 * s + 0.55 * s ^ 3))
    for i = 0, SIDES do
      local a, n = (i / SIDES - 0.5) * 2 * math.pi, r * (SIDES + 1) + i + 1
      list[n] = { math.sin(a) * math.cos(up), -math.cos(a) * math.cos(up), math.sin(up), i / SIDES, r / RINGS, 1, 1, 1, 1 }
      if r < RINGS and i < SIDES then
        for _, k in ipairs({ n, n + 1, n + SIDES + 1, n + 1, n + SIDES + 2, n + SIDES + 1 }) do
          map[#map + 1] = k
        end
      end
    end
  end
  mesh = love.graphics.newMesh(FORMAT, list, "triangles", "static")
  mesh:setVertexMap(map)
  shader = love.graphics.newShader((new and "#pragma language glsl3\n" or "") .. [[
    #ifdef VERTEX
    uniform vec4 page, side; // as in src/ui/landview.lua, page.z for the distance of the eye
    vec4 position(mat4 all, vec4 v) {
      vec2 r = vec2(v.x * side.x + v.y * side.y, v.y * side.x - v.x * side.y);
      float into = -(r.y * side.w + v.z * side.z);
      vec4 s = all * vec4(page.x * into + r.x * page.z, page.y * into + (r.y * side.z - v.z * side.w) * page.z, 0.0, into);
      s.z = 0.99999 * s.w;
      return s;
    }
    #endif
    #ifdef PIXEL
    uniform float by;
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return vec4(max(Texel(t, uv).rgb - by, vec3(0.0)), 1.0); }
    #endif]])
end

function S.picture(area) return of == area and image or nil end

function S.draw(area, eye, mx, my, fine, dark)
  if not image or of ~= area or not eye.far then return end
  if not mesh then ball() end
  local lg = love.graphics
  mesh:setTexture(image)
  shader:send("page", { mx, my, fine * eye.far, 0 })
  shader:send("side", { eye.cos, eye.sin, eye.down, eye.flat })
  shader:send("by", dark)
  lg.setShader(shader)
  lg.setDepthMode("lequal", false)
  lg.setColor(1, 1, 1)
  lg.draw(mesh)
  lg.setDepthMode("less", true)
end

return S
