-- Meshes of triangles that never change. LÖVE keeps what love.graphics.newMesh gets a second time in its own memory, to read and
-- change single corners. Buffers, which LÖVE 12 has, are only there once: 4 to 6 MB less on a phone for one area in 3D.
--   FixedMesh.mesh(format, vertices, count, corners) -> mesh
--     format: of newMesh, in LÖVE 12 with a location for each attribute; vertices: a table or Data of so many
--     corners: a table of numbers from 1, or Data of 16 bits from 0, as setVertexMap has them
local FixedMesh = {}
local new = love and love.getVersion and love.getVersion() >= 12

local function buffered(format, vertices, corners)
  local lg, parts = love.graphics, {}
  if type(corners) == "table" then
    local from0 = {}
    for i, n in ipairs(corners) do
      from0[i] = n - 1
    end
    corners = from0
  end
  local all = lg.newBuffer(format, vertices, { vertex = true, usage = "static" })
  for i, a in ipairs(format) do
    parts[i] = { location = a.location, buffer = all }
  end
  local mesh, map = lg.newMesh(parts, "triangles"), lg.newBuffer("uint16", corners, { index = true, usage = "static" })
  mesh:setIndexBuffer(map)
  all:release() -- the mesh has them now, and they go with it
  map:release()
  return mesh
end

function FixedMesh.mesh(format, vertices, count, corners)
  if new and love.graphics.newBuffer and count <= 65535 then return buffered(format, vertices, corners) end
  if type(vertices) == "table" then
    local mesh = love.graphics.newMesh(format, vertices, "triangles", "static")
    mesh:setVertexMap(corners)
    return mesh
  end
  local mesh = love.graphics.newMesh(format, count, "triangles", "static")
  mesh:setVertices(vertices)
  mesh:setVertexMap(corners, "uint16")
  return mesh
end

return FixedMesh
