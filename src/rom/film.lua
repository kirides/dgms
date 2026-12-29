-- Films of the games (dat/movie, the same five in all three): <n>p colours, <n>s one screen, <n>_<k>c the tiles of
-- picture k. All pictures share colours and screen. They are shown while a Digimon changes its form; the first ones go
-- round (game.films.round), the rest is a burst that runs once. `ticks` sixtieths of a second per picture (the player
-- at 0x0203DD38 in DS takes four steps for each).
local nitro = require("src.rom.nitro")
local lz = require("src.rom.lz")
local M = {}

-- The reader for a ROM; read(path) returns a file of it as it is
function M.rom(cfg, files, read)
  return M.new(cfg, function(name, test)
    local path = cfg.dir .. "/" .. name
    if test then return files[path] ~= nil end
    return files[path] and lz.decomp(read(path))
  end)
end

-- The films of Lost Evolution are an archive each: the screen, the colours, then the tiles of every picture.
function M.pak(cfg, pak)
  return M.new(cfg, function(name, test)
    local k = name:match("^0_(%d+)c$")
    local i = k and k + 2 or name == "0s" and 0 or name == "0p" and 1
    if not i or i >= pak.count then return nil end
    return test or lz.longer(pak.read(i))
  end)
end

-- file(name) returns the unpacked file dat/movie/<name> or nil. Returns a function film(n): { count, round, ticks, w,
-- h, picture(k) = rgba } or nil.
function M.new(cfg, file)
  local films = {}
  return function(n)
    if films[n] == nil then
      local pal, screen, count = file(n .. "p"), file(n .. "s"), 0
      while file(n .. "_" .. count .. "c", true) do
        count = count + 1
      end
      local paint -- made with the first picture
      films[n] = pal
          and screen
          and count > 0
          and {
            count = count,
            round = math.min(cfg.round, count),
            ticks = cfg.ticks,
            w = 256,
            h = cfg.h,
            picture = function(k)
              paint = paint or nitro.frames(pal, screen, cfg.y / 8, cfg.h / 8)
              return paint(file(n .. "_" .. k .. "c"))
            end,
          }
        or false
    end
    return films[n] or nil
  end
end

-- Which picture a change shows after so many ticks: the round ones until `burst`, then the burst once, then round
-- again. Second result: how long ago the burst ended, negative before that.
function M.at(film, ticks, burst)
  local k, last = math.floor((ticks - burst) / film.ticks), film.count - film.round
  local past = ticks - burst - last * film.ticks
  if ticks < burst then return math.floor(ticks / film.ticks) % film.round, past end
  if k < last then return film.round + k, past end
  return (k - last) % film.round, past
end

return M
