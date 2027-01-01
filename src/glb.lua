-- Reads a 3D model of a resource pack: glTF 2.0 in one file (.glb) with a skeleton and animations, as Blender and other
-- programs write it. Plain numbers in Lua tables, so that it works without FFI; src/model.lua draws it.
--   M.read(bytes, names) -> model; names = { [name of an animation] = true }: only those are read; nil: all
--   M.pose(model, name, time, more) -> bones: { { 4 numbers }, ... }, three rows for each bone. more = { bones = the table for
--     them, from, at, share = another animation, its time, and how much of it is left }, all optional
local hasFFI, ffi = pcall(require, "ffi")
local M = { BONES = 80, VERTICES = 60000 } -- the most a model may have; shaders of phones have room for no more bones
local floor, min, max, sqrt = math.floor, math.min, math.max, math.sqrt

-- JSON ------------------------------------------------------------------------------------------------------------------

local ESC = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
local WORDS = { ["true"] = true, ["false"] = false }
local function json(s)
  local at, value = 1, nil
  local function sign()
    at = s:match("^[ \t\r\n]*()", at)
    return s:sub(at, at)
  end
  local function text()
    local to = at + 1
    while true do
      to = s:find('["\\]', to) or error("a text without an end", 0)
      if s:sub(to, to) == '"' then break end
      to = to + 2
    end
    local out = s:sub(at + 1, to - 1)
    at = to + 1
    return (out:gsub("\\u%x%x%x%x", "?"):gsub("\\(.)", function(c) return ESC[c] or c end))
  end
  local function list(close, depth)
    local out, n = {}, 0
    at = at + 1
    if sign() == close then
      at = at + 1
      return out
    end
    while true do
      local key
      if close == "}" then
        if sign() ~= '"' then error("a name expected", 0) end
        key = text()
        if sign() ~= ":" then error(": expected", 0) end
        at = at + 1
      else
        n = n + 1
        key = n
      end
      out[key] = value(depth + 1)
      local c = sign()
      at = at + 1
      if c == close then return out end
      if c ~= "," then error("a comma expected", 0) end
    end
  end
  function value(depth)
    if depth > 60 then error("too deep", 0) end
    local c = sign()
    if c == "{" then return list("}", depth) end
    if c == "[" then return list("]", depth) end
    if c == '"' then return text() end
    local word = s:match("^[%w%.%+%-]+", at) or error("a value expected", 0)
    at = at + #word
    if word == "null" then return nil end
    if WORDS[word] ~= nil then return WORDS[word] end
    local n = tonumber(word)
    if not n or n ~= n or n < -1e30 or n > 1e30 then error("a number expected", 0) end
    return n
  end
  return value(0)
end

-- Numbers of the file ---------------------------------------------------------------------------------------------------

local TYPES = { [5120] = "b", [5121] = "B", [5122] = "h", [5123] = "H", [5125] = "I4", [5126] = "f" }
local BYTES = { b = 1, B = 1, h = 2, H = 2, I4 = 4, f = 4 }
local CTYPE = { b = "int8_t", B = "uint8_t", h = "int16_t", H = "uint16_t", I4 = "uint32_t", f = "float" }
local WIDTH = { SCALAR = 1, VEC2 = 2, VEC3 = 3, VEC4 = 4, MAT4 = 16 }
local MOST = { b = 127, B = 255, h = 32767, H = 65535 }

-- n numbers of a type from place `from` (0: the first byte) on, behind those that are in out already
local function numbers(s, from, kind, n, out)
  local have = #out
  if hasFFI then
    -- all at once: where LuaJIT does not compile, as on the Vita during play, each call would take long
    local v = ffi.new(CTYPE[kind] .. "[?]", n)
    ffi.copy(v, ffi.cast("const uint8_t*", s) + from, n * BYTES[kind])
    for i = 0, n - 1 do
      out[have + i + 1] = tonumber(v[i])
    end
    return
  end
  local i = 0
  while i < n do
    local k = min(100, n - i)
    local got = { love.data.unpack("<" .. kind:rep(k), s, from + i * BYTES[kind] + 1) }
    for j = 1, k do
      out[have + i + j] = got[j]
    end
    i = i + k
  end
end

-- Reading a large model takes up to a tenth of a second. Who does it in a coroutine sets M.pause, which is called often then
-- and may yield.
local function pause()
  if M.pause then M.pause() end
end

local function whole(n) return type(n) == "number" and n >= 0 and n % 1 == 0 end

-- Accessor i of the file: its numbers in one list, how many entries, and how many numbers each has
local function accessor(f, i)
  local a = f.j.accessors[i + 1] or error("an accessor is missing", 0)
  local kind, width = TYPES[a.componentType], WIDTH[a.type]
  if not kind or not width or a.sparse then error("an accessor of an unknown kind", 0) end
  local size, out = BYTES[kind] * width, {}
  if not whole(a.count) or a.count < 1 or a.count > 6 * M.VERTICES then
    error("an accessor of an impossible size", 0)
  end
  local v = f.j.bufferViews[(a.bufferView or -1) + 1] or error("an accessor without numbers", 0)
  local from, step = f.base + (v.byteOffset or 0) + (a.byteOffset or 0), v.byteStride or size
  if
    not whole(from)
    or not whole(step)
    or from < f.base
    or step < size
    or from + step * (a.count - 1) + size > #f.bytes
  then
    error("an accessor ends behind the file", 0)
  end
  if step == size then
    for n = 0, a.count - 1, 500 do
      numbers(f.bytes, from + n * size, kind, min(500, a.count - n) * width, out)
      pause()
    end
  else
    for n = 0, a.count - 1 do
      numbers(f.bytes, from + n * step, kind, width, out)
    end
  end
  if a.normalized then
    for n = 1, #out do
      out[n] = max(-1, out[n] / MOST[kind])
    end
  end
  return out, a.count, width
end

-- Reading ---------------------------------------------------------------------------------------------------------------

local PATHS = { translation = { 0, 3 }, rotation = { 3, 4 }, scale = { 7, 3 } } -- the place among ten numbers, how many

local function skeleton(f)
  local nodes = f.j.nodes or error("no nodes", 0)
  local m = { parent = {}, order = {}, rest = {}, joints = {}, bind = {}, nodes = #nodes }
  if #nodes > 1000 then error("more than 1000 nodes", 0) end
  for i, d in ipairs(nodes) do
    if d.matrix then error("a node with a matrix; position, rotation and scale are needed", 0) end
    for _, c in ipairs(d.children or {}) do
      m.parent[c] = i - 1
    end
    local at = (i - 1) * 10
    local t, r, s = d.translation or { 0, 0, 0 }, d.rotation or { 0, 0, 0, 1 }, d.scale or { 1, 1, 1 }
    for k = 1, 3 do
      m.rest[at + k], m.rest[at + 7 + k] = t[k], s[k]
    end
    for k = 1, 4 do
      m.rest[at + 3 + k] = r[k]
    end
  end
  local seen = {}
  local function visit(i)
    if seen[i] or not nodes[i + 1] then error("the nodes are no tree", 0) end
    seen[i], m.order[#m.order + 1] = true, i
    for _, c in ipairs(nodes[i + 1].children or {}) do
      visit(c)
    end
  end
  for i = 0, #nodes - 1 do
    if not m.parent[i] then visit(i) end
  end
  if #m.order < #nodes then error("the nodes are no tree", 0) end
  return m
end

-- The picture of a material: its bytes, and its number in the file
local function picture(f, look)
  local j, plain = f.j, look and look.pbrMetallicRoughness or {}
  local colour = plain.baseColorFactor or { 1, 1, 1, 1 }
  if not plain.baseColorTexture then return colour end
  local t = j.textures[plain.baseColorTexture.index + 1]
  local image = t and t.source and j.images[t.source + 1]
  local v = image and image.bufferView and j.bufferViews[image.bufferView + 1]
  if not v then error("a picture that is not in the file", 0) end
  local from = f.base + (v.byteOffset or 0)
  return colour, f.bytes:sub(from + 1, from + v.byteLength), t.source
end

-- One mesh into m.parts: { vertices = { { x, y, z, normal, u, v, 4 bones, 4 weights }, ... }, map, colour, picture, key }
local function mesh(f, m, node)
  local j = f.j
  for _, p in ipairs(j.meshes[node.mesh + 1].primitives) do
    if (p.mode or 4) ~= 4 then error("only triangles", 0) end
    local at = p.attributes
    if not at.POSITION or not at.NORMAL then error("a mesh without positions or normals", 0) end
    local pos, count = accessor(f, at.POSITION)
    m.count = m.count + count
    if m.count > M.VERTICES then error(("more than %d vertices"):format(M.VERTICES), 0) end
    local normal, uv = accessor(f, at.NORMAL), at.TEXCOORD_0 and accessor(f, at.TEXCOORD_0) or {}
    local joints, weights = {}, {}
    if at.JOINTS_0 and at.WEIGHTS_0 then
      joints, weights = accessor(f, at.JOINTS_0), accessor(f, at.WEIGHTS_0)
    end
    local list, map = {}, {}
    for i = 0, count - 1 do
      local a, b, c, d = i * 3, i * 2, i * 4, {}
      for k = 1, 3 do
        d[k], d[3 + k] = pos[a + k], normal[a + k] or 0
      end
      d[7], d[8] = uv[b + 1] or 0, uv[b + 2] or 0
      for k = 1, 4 do
        d[8 + k], d[12 + k] = joints[c + k] or 0, weights[c + k] or (k == 1 and 1 or 0)
        if not whole(d[8 + k]) or d[8 + k] >= #m.joints then error("a vertex at a bone that does not exist", 0) end
      end
      list[i + 1] = d
      if i % 300 == 299 then pause() end
    end
    if p.indices then
      for i, n in ipairs((accessor(f, p.indices))) do
        if not whole(n) or n >= count then error("a triangle with a vertex that does not exist", 0) end
        map[i] = n + 1
      end
    else
      for i = 1, count do
        map[i] = i
      end
    end
    local part = { vertices = list, map = map }
    local material = p.material and j.materials[p.material + 1]
    part.colour, part.picture, part.key = picture(f, material)
    -- what shines by itself, and what one sees through; only the things of the map care (src/ui/figures.lua)
    local shines = material and material.emissiveFactor
    part.kind = shines and math.max(shines[1], shines[2], shines[3]) > 0 and "light" or material and material.alphaMode == "BLEND" and "glass" or nil
    m.parts[#m.parts + 1], m.triangles = part, m.triangles + floor(#map / 3)
  end
end

-- The numbers of an animation stay as long as the model. As floats, which they are in the file, they take half the room of
-- numbers in a table; the first place is 1 in both. Not on the Vita: during play nothing is compiled there, and then a
-- table is read faster
local floats = hasFFI and not (love and love._os == "Vita")
local function stays(list, n)
  if not floats then return list end
  local out = ffi.new("float[?]", n + 1)
  for i = 1, n do
    out[i] = list[i]
  end
  return out
end

-- How many of the keys are needed: one, where a bone stands still all the time, as most do in size and place
local function needed(v, count, width)
  for i = width + 1, count * width do
    if v[i] ~= v[i - width] then return count end
  end
  return 1
end

-- The times of a track; most tracks of an animation share theirs, and then there is one list of them
local function timesOf(f, i)
  f.times = f.times or {}
  local had = f.times[i]
  if not had then
    local list, count = accessor(f, i)
    had = { stays(list, count), count }
    f.times[i] = had
  end
  return had[1], had[2]
end

local function animation(f, m, a)
  local out = { length = 0, tracks = {} }
  for _, c in ipairs(a.channels) do
    local path, node = PATHS[c.target.path], c.target.node
    if path and whole(node) and node < m.nodes then
      local s = a.samplers[c.sampler + 1]
      local times, count = timesOf(f, s.input)
      local v, _, width = accessor(f, s.output)
      if width ~= path[2] then error("an animation of another form", 0) end
      if s.interpolation == "CUBICSPLINE" and #v >= 3 * count * width then -- without the curves between the values
        local plain = {}
        for i = 0, count - 1 do
          for k = 1, width do
            plain[i * width + k] = v[(3 * i + 1) * width + k]
          end
        end
        v = plain
      end
      if #v < count * width then error("an animation without all of its values", 0) end
      out.length = max(out.length, times[count])
      local n = needed(v, count, width)
      out.tracks[#out.tracks + 1] =
        { times = times, n = n, v = stays(v, n * width), width = width, at = node * 10 + path[1], jumps = s.interpolation == "STEP" }
    end
  end
  return out
end

function M.bones(m) -- an empty table for M.pose
  local out = {}
  for i = 1, #m.joints * 3 do
    out[i] = { 0, 0, 0, 0 }
  end
  return out
end

function M.read(bytes, names)
  if bytes:sub(1, 4) ~= "glTF" or #bytes < 28 then error("this is no .glb file", 0) end
  local head = {}
  numbers(bytes, 4, "I4", 3, head)
  if head[1] ~= 2 or head[3] > #bytes - 28 then error("glTF 2.0 in one file is needed", 0) end
  local f = { bytes = bytes, base = 28 + head[3] } -- behind the text and the head of the numbers
  f.j = json(bytes:sub(21, 20 + head[3]))
  if type(f.j) ~= "table" or not f.j.meshes then error("no mesh in the file", 0) end
  local m = skeleton(f)
  local skin = f.j.skins and f.j.skins[1]
  if skin then
    m.joints = skin.joints
    if #m.joints > M.BONES then error(("%d bones, at most %d are possible"):format(#m.joints, M.BONES), 0) end
    for _, n in ipairs(m.joints) do
      if not whole(n) or n >= m.nodes then error("a bone that does not exist", 0) end
    end
    if skin.inverseBindMatrices then m.bind = accessor(f, skin.inverseBindMatrices) end
    if m.bind[1] and #m.bind < 16 * #m.joints then error("bones without their places", 0) end
  end
  m.parts, m.count, m.triangles, m.anims, m.names = {}, 0, 0, {}, {}
  for i, d in ipairs(f.j.nodes) do
    if d.mesh and (skin or #m.parts == 0) then
      if not skin then m.joints = { i - 1 } end -- all of it hangs at one
      mesh(f, m, d)
    end
  end
  if #m.parts == 0 then error("no mesh in the file", 0) end
  if #m.bind == 0 then
    for i = 0, #m.joints - 1 do
      for k = 0, 15 do
        m.bind[i * 16 + k + 1] = k % 5 == 0 and 1 or 0
      end
    end
  end
  for i, a in ipairs(f.j.animations or {}) do
    local name = a.name or tostring(i)
    m.names[name] = true
    if not names or names[name] then m.anims[name] = animation(f, m, a) end
  end
  m.now, m.world, m.bones = {}, {}, M.bones(m)
  return m
end

-- Moving ----------------------------------------------------------------------------------------------------------------

local function sample(r, time, now)
  local t, v, lo, hi = r.times, r.v, 1, r.n
  while hi - lo > 1 do
    local mid = floor((lo + hi) / 2)
    if t[mid] <= time then
      lo = mid
    else
      hi = mid
    end
  end
  local k = hi > lo and max(0, min(1, (time - t[lo]) / max(1e-6, t[hi] - t[lo]))) or 0
  if r.jumps then k = k < 1 and 0 or 1 end
  local width, at = r.width, r.at
  local a, b = (lo - 1) * width, (hi - 1) * width
  if width == 3 then
    for i = 1, 3 do
      now[at + i] = v[a + i] * (1 - k) + v[b + i] * k
    end
    return
  end
  local dot, size = 0, 0
  for i = 1, 4 do
    dot = dot + v[a + i] * v[b + i]
  end
  local s = dot < 0 and -k or k
  for i = 1, 4 do
    local x = v[a + i] * (1 - k) + v[b + i] * s
    now[at + i], size = x, size + x * x
  end
  size = 1 / sqrt(max(size, 1e-12))
  for i = 1, 4 do
    now[at + i] = now[at + i] * size
  end
end

local function moved(m, name, time, now)
  local a = name and m.anims[name]
  for i = 1, m.nodes * 10 do
    now[i] = m.rest[i]
  end
  for _, r in ipairs(a and a.tracks or {}) do
    sample(r, time, now)
  end
  return now
end

-- Between two poses, share: of the second one
local function mix(m, now, other, share)
  for p = 0, m.nodes * 10 - 10, 10 do
    local dot, size = 0, 0
    for i = p + 4, p + 7 do
      dot = dot + now[i] * other[i]
    end
    local s = dot < 0 and -share or share
    for i = p + 1, p + 10 do
      local turned = i > p + 3 and i < p + 8
      now[i] = now[i] * (1 - share) + other[i] * (turned and s or share)
      if turned then size = size + now[i] * now[i] end
    end
    size = 1 / sqrt(max(size, 1e-12))
    for i = p + 4, p + 7 do
      now[i] = now[i] * size
    end
  end
end

-- The bones as they are `time` seconds into an animation; without one as the model was built. The same table each time,
-- if none is given.
function M.pose(m, name, time, more)
  local now, world = moved(m, name, time, m.now), m.world
  if more and more.from and more.share > 0 then
    m.other = m.other or {}
    mix(m, now, moved(m, more.from, more.at, m.other), more.share)
  end
  for _, i in ipairs(m.order) do
    local p, o, q = i * 10, i * 12, m.parent[i]
    local x, y, z, w = now[p + 4], now[p + 5], now[p + 6], now[p + 7]
    local sx, sy, sz = now[p + 8], now[p + 9], now[p + 10]
    local a11, a12, a13 = (1 - 2 * (y * y + z * z)) * sx, 2 * (x * y - z * w) * sy, 2 * (x * z + y * w) * sz
    local a21, a22, a23 = 2 * (x * y + z * w) * sx, (1 - 2 * (x * x + z * z)) * sy, 2 * (y * z - x * w) * sz
    local a31, a32, a33 = 2 * (x * z - y * w) * sx, 2 * (y * z + x * w) * sy, (1 - 2 * (x * x + y * y)) * sz
    local a14, a24, a34 = now[p + 1], now[p + 2], now[p + 3]
    if q then
      q = q * 12
      for r = 1, 9, 4 do
        local b1, b2, b3 = world[q + r], world[q + r + 1], world[q + r + 2]
        world[o + r] = b1 * a11 + b2 * a21 + b3 * a31
        world[o + r + 1] = b1 * a12 + b2 * a22 + b3 * a32
        world[o + r + 2] = b1 * a13 + b2 * a23 + b3 * a33
        world[o + r + 3] = b1 * a14 + b2 * a24 + b3 * a34 + world[q + r + 3]
      end
    else
      world[o + 1], world[o + 2], world[o + 3], world[o + 4] = a11, a12, a13, a14
      world[o + 5], world[o + 6], world[o + 7], world[o + 8] = a21, a22, a23, a24
      world[o + 9], world[o + 10], world[o + 11], world[o + 12] = a31, a32, a33, a34
    end
  end
  local bind, bones = m.bind, more and more.bones or m.bones
  for n, i in ipairs(m.joints) do
    local g = (n - 1) * 16
    for r = 0, 2 do
      local at, row = i * 12 + r * 4, bones[(n - 1) * 3 + r + 1]
      local b1, b2, b3 = world[at + 1], world[at + 2], world[at + 3]
      for c = 0, 3 do
        row[c + 1] = b1 * bind[g + c * 4 + 1] + b2 * bind[g + c * 4 + 2] + b3 * bind[g + c * 4 + 3]
      end
      row[4] = row[4] + world[at + 4]
    end
  end
  return bones
end

return M
