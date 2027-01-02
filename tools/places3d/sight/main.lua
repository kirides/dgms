-- The part of tools/places3d/sight.py that runs in the game: love sight REPOSITORY ROM PACK OUT PLACE [middles] [count]
-- It loads the place as the game does, lets the camera of the view "behind" go wherever it can, and looks around from the corners
-- of all cells it gets into: six pictures with each piece in a colour of its own, in which the graphics chip counts.
local ffi = require("ffi")
local lg, clock = love.graphics, love.timer.getTime

local CELL, STEP, MARGIN = 32, 16, 260 -- px: a cell, from one point to the next, how far around a place
local SIDE, ACROSS, DOWN = 256, 4, 4 -- px of a side of a cube, cubes in a picture
local FAR, NEAR, END = 100, 0.05, 40 -- px to the point in the middle of a picture; in units of it: from where to where it is drawn
local AWAY, UP = 250, 23 -- px: how far the camera is behind the player at most, how high the point is that it looks at
local GAP = 1500 -- corners that are rather drawn for nothing than in two calls

local App, Land, Walk, View3D, View, Scenes, body, scene, run
local middles, count, out

local function upvalue(fn, name)
  for i = 1, 80 do
    local n, v = debug.getupvalue(fn, i)
    if not n then break end
    if n == name then return v end
  end
  error("landview.lua has no " .. name .. " any more where sight/main.lua looks for it")
end

local function frames(n)
  for _ = 1, n do
    coroutine.yield()
  end
end

local function enter(place)
  App.state.map, App.state.pos = place, nil
  scene = require("src.scenes.field").new()
  Scenes.switch(scene)
  local first
  for k in pairs(App.content.maps.info(place).triggers) do
    if App.content.maps.arrival(place, k) and (not first or k < first) then first = k end
  end
  scene:arrive(place, first)
  scene.encounter, scene.battle = function() end, function() end
  frames(5)
  return upvalue(View3D.paint, "here")
end

local draw, gather, canvas, depth
local function prepare()
  draw = lg.newShader([[#pragma language glsl3
varying float which;
#ifdef VERTEX
uniform vec4 eye; uniform vec4 page; uniform vec2 deep; uniform vec4 side;
vec4 position(mat4 all, vec4 v) {
  which = VertexTexCoord.x;
  vec3 p = v.xyz - eye.xyz;
  float up = 1.1547005 * p.z;
  vec2 r = vec2(p.x * side.x + 2.0 * p.y * side.y, 2.0 * p.y * side.x - p.x * side.y);
  float into = -(r.y * side.w + up * side.z), w = 1.0 + into * eye.w;
  vec4 s = all * vec4(page.x * w + r.x * page.z, page.y * w + (r.y * side.z - up * side.w) * page.z, 0.0, w);
  s.z = deep.x * into + deep.y;
  return s;
}
#endif
#ifdef PIXEL
vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
  float n = floor(which + 1.5); // 0: it only hides what is behind it
  return vec4(mod(n, 256.0) / 255.0, floor(n / 256.0) / 255.0, 0.0, 1.0);
}
#endif]])
  gather = lg.newComputeShader([[#pragma language glsl4
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
uniform sampler2D ids;
uniform int from; uniform int words; uniform ivec3 tiles; // cubes in a row; px of a cube
layout(std430) buffer Seen { uint seen[]; };
int which(ivec2 p) { vec4 c = texelFetch(ids, p, 0); return int(c.r * 255.0 + 0.5) + 256 * int(c.g * 255.0 + 0.5); }
void computemain() {
  ivec2 p = ivec2(gl_GlobalInvocationID.xy);
  int n = which(p);
  if (n == 0 || ((p.x & 7) != 0 && which(p - ivec2(1, 0)) == n) || ((p.y & 7) != 0 && which(p - ivec2(0, 1)) == n)) return;
  int at = from + (p.y / tiles.z * tiles.x + p.x / tiles.y) * words + (n - 1) / 32;
  atomicOr(seen[at], 1u << uint((n - 1) % 32));
}]])
  local w, h = SIDE * 3 * ACROSS, SIDE * 2 * DOWN
  canvas = lg.newCanvas(w, h, { dpiscale = 1 })
  canvas:setFilter("nearest", "nearest")
  depth = lg.newCanvas(w, h, { dpiscale = 1, format = "depth32f", readable = false })
  ffi.cdef("typedef struct { float x, y, z, n; } sight_corner;")
end

-- lods.pieces as a list of balls, each with the corners of its finest level
local function balls(lods)
  local list, width = {}, 4 + #lods.errors
  for k = 0, #lods.pieces / width - 1 do
    local x, y, z, r, c = unpack(lods.pieces, k * width + 1, k * width + 5)
    list[k + 1] = { x = x, y = y, z = z, r = r, corners = c }
  end
  return list
end
local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

-- All pieces that are drawn at the place in one mesh, numbered through over all parts of the area
local function merged(here, place)
  local area, parts, far, first, total = here.area, {}, {}, {}, 0
  local always, touching, list, corners, tops = {}, {}, {}, 0, 0
  local near, away = {}, {}
  for i in ipairs(here.parts) do
    local low = Land.level(area, i, "low")
    near[i], away[i] = balls(low.lods), balls(Land.level(area, i, "far").lods)
    parts[i] = (low.behind or low.sprite) and 0 or #near[i]
    first[i], total = total, total + parts[i]
    local same = #near[i] == #away[i] -- as many may still be others
    for k, a in ipairs(same and near[i] or {}) do
      same = same and apart(a, away[i][k]) <= math.max(a.r, away[i][k].r) / 4
    end
    far[i] = parts[i] > 0 and not same and #away[i] or 0
    for k = 1, math.min(low.things or 0, parts[i]) do -- the game moves or hides these
      always[#always + 1] = first[i] + k - 1
    end
  end
  for i in ipairs(here.parts) do -- cut into others far away: one is seen when it touches one that is seen
    for k = 1, far[i] do
      local close = {}
      for q, a in ipairs(near[i]) do
        if apart(a, away[i][k]) < a.r + away[i][k].r then close[#close + 1] = first[i] + q - 1 end
      end
      touching[#touching + 1] = { total, close }
      total = total + 1
    end
  end
  assert(total < 65535, "too many pieces")
  for pass = 1, 2 do -- those with one side, then those with both
    for i, p in ipairs(here.parts) do
      local s = Land.level(area, i, "low")
      if Land.shown(p.spec, place) and not s.sprite and (pass == 2) == (s.lit and true or false) then
        local at = 0
        for k, a in ipairs(near[i]) do
          if a.corners > 0 and k > (s.things or 0) then
            a.n, a.part, a.at, a.from, a.both = parts[i] > 0 and first[i] + k - 1 or -1, i, at, corners, pass == 2
            list[#list + 1], corners = a, corners + a.corners
          end
          at = at + a.corners
        end
      end
    end
  end
  local result = { list = list, parts = parts, far = far, always = always, touching = touching, total = total }
  result.words = math.ceil(total / 32)
  if corners == 0 then return result end
  local to, map = love.data.newByteData(corners * 16), love.data.newByteData(corners * 4)
  local v, index = ffi.cast("sight_corner*", to:getFFIPointer()), ffi.cast("uint32_t*", map:getFFIPointer())
  local files, known = {}, ffi.new("int32_t[65536]")
  for _, a in ipairs(list) do
    local s = Land.level(area, a.part, "low")
    files[a.part] = files[a.part] or area.read(s.file)
    local from = ffi.cast("const uint8_t*", files[a.part])
    local old = ffi.cast("const uint16_t*", from + s.vertices * 20)
    ffi.fill(known, ffi.sizeof(known), 255)
    for c = 0, a.corners - 1 do
      local q = old[a.at + c]
      if known[q] < 0 then
        local f, t = ffi.cast("const float*", from + q * 20), v[tops]
        t.x, t.y, t.z, t.n = f[0], f[1], f[2], a.n
        known[q], tops = tops, tops + 1
      end
      index[a.from + c] = known[q]
    end
  end
  local format = { { location = 0, format = "floatvec3" }, { location = 1, format = "float" } }
  local all = lg.newBuffer(format, to, { vertex = true, usage = "static" })
  result.mesh = lg.newMesh({ { buffer = all, location = 0 }, { buffer = all, location = 1 } }, "triangles")
  result.mesh:setIndexBuffer(lg.newBuffer("uint32", map, { index = true, usage = "static" }))
  return result
end

local sides = {}
for i, s in ipairs({ { 0, 0 }, { 90, 0 }, { 180, 0 }, { 270, 0 }, { 0, 90 }, { 0, -90 } }) do
  local yaw, tilt = math.rad(s[1]), math.rad(s[2])
  sides[i] = { cos = math.cos(yaw), sin = math.sin(yaw), down = math.sin(tilt), flat = math.cos(tilt) }
end

-- Six pictures from a point in space (x, 2 y, LIFT h) into the tile with that number
local function cube(m, tile, x, y, z)
  local left, top = tile % ACROSS * SIDE * 3, math.floor(tile / ACROSS) * SIDE * 2
  for i, s in ipairs(sides) do
    local cos, sin, down, flat = s.cos, s.sin, s.down, s.flat
    local px, py = left + (i - 1) % 3 * SIDE, top + math.floor((i - 1) / 3) * SIDE
    lg.setScissor(px, py, SIDE, SIDE)
    draw:send("eye", { x + FAR * flat * sin, (y - FAR * flat * cos) / 2, (z - FAR * down) / Land.LIFT, 1 / FAR })
    draw:send("page", { px + SIDE / 2, py + SIDE / 2, SIDE / 2 / FAR, 0 })
    draw:send("side", { cos, sin, down, flat })
    local from, to, both
    local function flush()
      if not from then return end
      lg.setMeshCullMode(both and "none" or "back")
      m.mesh:setDrawRange(from + 1, to - from)
      lg.draw(m.mesh)
      from = nil
    end
    for _, a in ipairs(m.list) do
      local dx, dy, dz, r = a.x - x, a.y - y, a.z - z, a.r * 1.4143
      local right, back = dx * cos + dy * sin, dy * cos - dx * sin
      local into, below = -(back * flat + dz * down), back * down - dz * flat
      if into + r >= 0 and math.abs(right) <= into + r and math.abs(below) <= into + r then
        if from and (both ~= a.both or a.from - to > GAP) then flush() end
        both, from, to = a.both, from or a.from, a.from + a.corners
      end
    end
    flush()
  end
end

-- The cells the camera gets into, from every spot where the player can stand
local function reach(here, place)
  local behind = upvalue(upvalue(upvalue(upvalue(View3D.paint, "picture"), "paint"), "look"), "behind")
  local room, at, map = upvalue(behind, "room"), here.area.places[place], scene.map
  local x0, y0, z0 = math.floor((at[1] - MARGIN) / CELL) * CELL, math.floor((2 * at[2] - MARGIN) / CELL) * CELL, -64
  local nx, ny, nz = math.ceil((map.w + 2 * MARGIN) / CELL), math.ceil((2 * map.h + 2 * MARGIN + 200) / CELL), 16
  local turn, set, cells = { yaw = 0, tilt = 0 }, {}, {}
  here.fresh = true
  for _ = 1, 400 do -- until all walls are there
    room(turn, 0, at[1] + map.w / 2, at[2] + map.h / 2, 0, AWAY, place)
  end
  local function stand(x, y)
    local h = Land.height(here.area, x, y)
    for yaw = 0, 345, 15 do
      for tilt = -8, 60, 8.5 do
        turn.yaw, turn.tilt = yaw, tilt
        local free, a, t = room(turn, 0, x, y - UP, h + UP, AWAY, place), math.rad(yaw), math.rad(tilt)
        for q = 0, free + STEP - 0.1, STEP do
          local e = math.min(q, free)
          local i = math.floor((x - e * math.cos(t) * math.sin(a) - x0) / CELL)
          local j = math.floor((2 * (y + h) + e * math.cos(t) * math.cos(a) - y0) / CELL)
          local k = math.floor((Land.LIFT * (h + UP) + e * math.sin(t) - z0) / CELL)
          if i >= 0 and j >= 0 and k >= 0 and i < nx and j < ny and k < nz then
            local cell = (i * ny + j) * nz + k
            if not set[cell] then
              set[cell] = true
              cells[#cells + 1] = { at = cell, i, j, k }
            end
          end
        end
      end
    end
  end
  for y = 4, map.h - 4, 8 do
    for x = 4, map.w - 4, 8 do
      if Walk.corners(map.blocked, x, y, body) == 0 then stand(at[1] + x, at[2] + y) end
    end
  end
  table.sort(cells, function(a, b) return a.at < b.at end)
  return { at = { x0, y0, z0 }, n = { nx, ny, nz }, cells = cells }
end

-- Where to look from, each point once, in half steps. A cell takes those around it, too: that makes up for what is seen only between two
local function points(r)
  local list, known = {}, {}
  for _, cell in ipairs(r.cells) do
    local x0, y0, z0 = 4 * cell[1], 4 * cell[2], 4 * cell[3]
    for a = -2, 6 do
      for b = -2, 6 do
        for c = -2, 6 do
          if a % 2 == b % 2 and b % 2 == c % 2 and (middles or a % 2 == 0) then
            local x, y, z = x0 + a, y0 + b, z0 + c
            local key = ((x + 2) * 4096 + y + 2) * 4096 + z + 2
            if not known[key] then
              list[#list + 1] = { x, y, z }
              known[key] = #list
            end
            cell[#cell + 1] = known[key]
          end
        end
      end
    end
  end
  return list
end

local function look(m, r, list)
  local words, at, batch = m.words, r.at, ACROSS * DOWN * 32
  local seen = ffi.new("uint32_t[?]", math.max(1, #list * words))
  local buffer = lg.newBuffer("uint32", batch * words, { shaderstorage = true })
  gather:send("words", words)
  gather:send("tiles", { ACROSS, SIDE * 3, SIDE * 2 })
  gather:send("ids", canvas)
  gather:send("Seen", buffer)
  for done = 0, #list - 1, batch do
    buffer:clear()
    local many = math.min(batch, #list - done)
    for from = 0, many - 1, ACROSS * DOWN do
      lg.push("all")
      lg.reset()
      lg.setCanvas({ canvas, depthstencil = depth })
      lg.clear(0, 0, 0, 1, true, 1)
      lg.setShader(draw)
      lg.setDepthMode("less", true)
      lg.setBlendMode("replace", "premultiplied")
      draw:send("deep", { END / (END - NEAR) / FAR, END / (END - NEAR) * (1 - NEAR) })
      for tile = 0, math.min(ACROSS * DOWN, many - from) - 1 do
        local p = list[done + from + tile + 1]
        cube(m, tile, at[1] + p[1] * STEP / 2, at[2] + p[2] * STEP / 2, at[3] + p[3] * STEP / 2)
      end
      lg.pop()
      gather:send("from", from * words)
      lg.dispatchThreadgroups(gather, SIDE * 3 * ACROSS / 8, SIDE * 2 * DOWN / 8, 1)
    end
    local data = lg.readbackBuffer(buffer)
    ffi.copy(seen + done * words, data:getFFIPointer(), many * words * 4)
    data:release()
    frames(1) -- otherwise the memory of the chip runs out
  end
  return seen
end

local function save(name, text)
  local f = assert(io.open(out .. "/" .. name, "wb"))
  f:write(text)
  f:close()
end

-- As Land.open reads it
local function write(place, m, r, seen)
  local n, words, rows, known = r.n, m.words, {}, {}
  local index, row = ffi.new("uint16_t[?]", n[1] * n[2] * n[3]), ffi.new("uint32_t[?]", words)
  local function set(piece)
    local w = math.floor(piece / 32)
    row[w] = bit.bor(row[w], bit.lshift(1, piece % 32))
  end
  for _, cell in ipairs(r.cells) do
    for w = 0, words - 1 do
      local all = 0
      for q = 4, #cell do
        all = bit.bor(all, seen[(cell[q] - 1) * words + w])
      end
      row[w] = all
    end
    for _, piece in ipairs(m.always) do
      set(piece)
    end
    for _, t in ipairs(m.touching) do
      for _, piece in ipairs(t[2]) do
        if bit.band(row[math.floor(piece / 32)], bit.lshift(1, piece % 32)) ~= 0 then
          set(t[1])
          break
        end
      end
    end
    local s = ffi.string(row, words * 4)
    if not known[s] then
      rows[#rows + 1] = s
      known[s] = #rows
    end
    index[cell.at] = known[s]
  end
  assert(#rows < 65536, "too many rows")
  local file, text = "sight_" .. place, "{ file = %q, at = { %s }, cells = { %s }, size = %d, bytes = %d, parts = { %s }, far = { %s } }"
  local function list(t) return table.concat(t, ", ") end
  save(file .. ".bin", ffi.string(index, ffi.sizeof(index)) .. table.concat(rows))
  save(file .. ".lua", text:format(file .. ".bin", list(r.at), list(n), CELL, words * 4, list(m.parts), list(m.far)))
end

local function one(place)
  local start = clock()
  local here = enter(place)
  if not here then return print(("place %d: not in 3D"):format(place)) end
  local r = reach(here, place)
  local list, m = points(r), merged(here, place)
  local said = ("place %d, %s: %d cells, %d points, %d pieces"):format(place, here.area.name, #r.cells, #list, m.total)
  if count or not m.mesh or m.total == 0 then return print(said) end
  local began = clock()
  local seen = look(m, r, list)
  local speed = #list / (clock() - began)
  write(place, m, r, seen)
  print(("%s, %.1f s, %.0f points a second"):format(said, clock() - start, speed))
end

function love.load(args)
  local repository, rom, pack, to, place = unpack(args)
  out = to
  for i = 6, #args do
    middles, count = middles or args[i] == "middles", count or args[i] == "count"
  end
  package.path = repository .. "/?.lua;" .. package.path
  love.audio.setVolume(0)
  love.window.setVSync(0)
  local fs = love.filesystem
  for _, folder in ipairs({ "lang", "assets" }) do
    assert(fs.mountFullPath(repository .. "/" .. folder, folder))
  end
  local id = pack:match("([^/\\]+)[/\\]*$")
  assert(fs.mountFullPath(pack, "mods/" .. id), "cannot read " .. pack)
  lg.setDefaultFilter("nearest", "nearest")
  View, Scenes = require("src.core.view"), require("src.core.scenes")
  App, Land, Walk = require("src.app"), require("src.land"), require("src.walk")
  View3D, body = require("src.ui.landview"), require("data.ui.field").body
  local Settings, State, Mods = require("src.settings"), require("src.state"), require("src.mods")
  Settings.language, View.sharp, App.opts = "en", true, {}
  require("src.core.batch").install()
  View.resize()
  require("src.fonts").refresh()
  State.save = function() return true end
  require("src.core.input").load()
  local f = assert(io.open(rom, "rb"))
  App.content = require("src.games").load(f:read("*a"))
  f:close()
  App.state = State.new(App.content, true)
  Mods.scan()
  Mods.values = { [id] = true }
  Mods.arrange()
  Mods.apply(App.content)
  Settings.lands, Settings.landsOn, Settings.landView = "low", "low", "behind"
  prepare()
  run = coroutine.create(function() one(tonumber(place)) end)
end

function love.update()
  require("src.core.input").update(1 / 60)
  Scenes.update(1 / 60)
  local fine, why = coroutine.resume(run)
  if not fine then error(debug.traceback(run, why), 0) end
  if coroutine.status(run) == "dead" then
    io.stdout:flush()
    os.exit(0)
  end
end

function love.draw()
  if not Scenes.top() then return end
  View.fit(Scenes.view())
  if Scenes.prepare then Scenes.prepare() end
  View.begin()
  Scenes.draw()
  View.leave()
  View.finish()
end

function love.errorhandler(why)
  print("ERROR " .. tostring(why))
  io.stdout:flush()
  os.exit(1)
end
