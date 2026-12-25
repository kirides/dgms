-- Which places keep their pictures (src/places.lua):  luajit tests/test_past_places.lua
package.path = "./?.lua;" .. package.path
local alive = 0
local function image(w, h)
  alive = alive + 1
  local i = {}
  function i.getDimensions() return w, h end
  function i.release()
    assert(not i.gone, "freed twice")
    i.gone, alive = true, alive - 1
  end
  return i
end
local settings = { places = 3 }
package.loaded["src.settings"] = settings
package.loaded["src.ui.water"] = { prepare = function(map) return map end }
package.loaded["src.ui.layers"] = {
  prepare = function(map) map.layers[1].image = image(512, 512) end, -- 1 MB
}
local Places = require("src.places")
local made = 0
local content = { game = {}, maps = {} }
local infos = {}
for i = 1, 20 do
  infos[i] = { index = i, picture = i == 20 and 1 or i }
end
function content.maps.info(i) return infos[i] end
function content.maps.load(i)
  made = made + 1
  return { layers = { {} }, info = infos[i] }
end

local first = Places.load(content, 1)
for i = 2, 4 do
  Places.load(content, i)
end
assert(made == 4 and alive == 4, "the one we are in and three before")
Places.load(content, 5)
assert(first.layers[1].image.gone and alive == 4, "the oldest has gone")
assert(Places.held() == 4 * 2 ^ 20)

Places.load(content, 2)
assert(made == 5 and alive == 4, "2 was there")
Places.load(content, 6)
Places.load(content, 2)
assert(made == 6 and alive == 4, "still there, it was used last; 3 and 4 were older")
Places.load(content, 3)
assert(made == 7)

-- the same place again, and another place with the same picture
Places.load(content, 1)
local n = made
local map = Places.load(content, 1)
assert(made == n)
map.small = image(512, 512)
local small = map.small
assert(Places.load(content, 20) == map and map.info == infos[20] and made == n)
Places.load(content, 2)
assert(small.gone and not map.layers[1].image.gone, "only the small picture is made anew")
assert(Places.load(content, 1) == map and map.info == infos[1])

-- a large one alone may take more than the setting: the one we are in always stays
settings.places = 0
Places.trim()
assert(alive == 1 and not map.layers[1].image.gone)
Places.load(content, 7)
assert(alive == 1 and map.layers[1].image.gone, "without room nothing waits")
Places.clear()
assert(alive == 0 and Places.held() == 0)
print("ok")
