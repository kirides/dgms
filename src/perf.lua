-- Numbers about speed and memory over the picture, for finding out what makes the game slow. Setting "perf": "off",
-- "fps" (one line) or "all"; the action "perf" goes from one to the next. main.lua calls, for each picture:
--   Perf.begin()   Perf.lap("update")   Perf.lap("draw")   Perf.draw()   Perf.lap("overlay")   and Perf.pause() when the game was out of sight
-- LÖVE knows how much memory its textures take, but not how much of the graphics card all in all is in use, nor how
-- long the card works on a picture: a card that is too slow shows as waiting.
-- While they are shown, they are also written to perf.txt in the save folder, to compare runs: a row for every 2 seconds.
local Settings = require("src.settings")
local Sound = require("src.sound")
local P = { KEEP = 120, FILE = "perf.txt", LARGEST = 512 * 1024 }
local EVERY = 0.5 -- s between two readings of the numbers: they can be read, and reading them costs next to nothing
local GOOD, FAIR = 1 / 55, 1 / 28 -- s of a picture: up to these it is green, yellow; above red
local TOP = 0.05 -- s, the height of the graph

-- The numbers must not make slow what they measure. They stay the same for EVERY s, so the panel is painted once for that
-- time, and the graph is a mesh in which each picture only changes its own bar. Not on the Vita, where nobody has
-- measured it: there all is drawn anew, and tools/vita/times.cpp leaves it out.
local kept = love ~= nil and love._os ~= "Vita"
local sheet, bars, added, barred = nil, nil, 0, 0 -- the panel; the mesh; pictures so far, and those the mesh knows

local ring, last = {}, 0 -- of the last KEEP pictures: { all, update, draw, synth, overlay }, reused; last: place of the newest
local begun, mark -- when this picture and its current part began
local now = { update = 0, draw = 0, overlay = 0 }
local waste, before = 0, nil -- KB of Lua objects made since the last reading; what was in use a picture ago
local shown, since = nil, 0 -- the lines on the screen, and when they were read

local ROW, WRITE = 2, 10 -- s of pictures in a row of the file; s between writing, which itself takes time
local sum, rows, headed, written = nil, {}, false, 0 -- of the pictures since the last row; rows not written yet

local function clock() return love.timer.getTime() end

-- Where the time goes, on the Vita: tools/vita/times.cpp measures one picture in EACH, since measuring takes time itself
local EACH, LONG = 7, 0.2 -- a picture that took longer (s) loaded something, and would hide what the others are like
local PARTS = { "lua", "love", "game", "gl", "scenes", "wait", "loveCalls", "glCalls" }
local Times = nil -- false where there is none
local measuring, count = false, 0

local function measure()
  if Times == nil then
    local ok, found = pcall(require, "vita.times")
    Times = love._os == "Vita" and ok and found or false
  end
  if not Times then return end
  count = count % EACH + 1
  local all, lv, game, gl, scenes, wait, loveCalls, glCalls = Times.frame(count == EACH)
  if measuring and sum and all and all < LONG then
    local t = sum.parts or { n = 0 }
    sum.parts, t.n = t, t.n + 1
    local got = { all - lv - game - gl - scenes - wait, lv, game, gl, scenes, wait, loveCalls, glCalls }
    for i, name in ipairs(PARTS) do
      t[name] = (t[name] or 0) + got[i]
    end
  end
  measuring = count == EACH
end

-- What is not to be measured: the numbers on the screen, the writing of the file
local function hold(on)
  if Times and measuring then Times.hold(on) end
end

-- Writes the rows. The picture in which that happens is not counted.
local function save()
  if #rows == 0 then return end
  local fs, text = love.filesystem, table.concat(rows, "\n") .. "\n"
  rows, written, begun, mark = {}, clock(), nil, nil
  if not headed then
    headed = true
    local info = fs.getInfo(P.FILE)
    if info and info.size > P.LARGEST then fs.remove(P.FILE) end
    local about = require("src.report").about():gsub("%s+$", ""):gsub("\n", "\n# ")
    text = ("\n# %s\n# %s\n%s\n"):format(os.date("%Y-%m-%d %H:%M"), about, P.COLUMNS) .. text
  end
  pcall(fs.append, P.FILE, text) -- without room the game goes on
end

function P.pause()
  save()
  begun, mark, sum = nil, nil, nil
end

local function reset()
  P.pause()
  if Times then Times.frame(false) end
  measuring = false
  ring, last, shown, waste, before = {}, 0, nil, 0, nil
  sheet, bars, added, barred = nil, nil, 0, 0
end

-- A picture took so many seconds in all, for the rules of the game, for drawing, for making sound, and for these numbers
function P.add(all, update, draw, synth, overlay)
  last, added = last % P.KEEP + 1, added + 1
  local r = ring[last] or {}
  r[1], r[2], r[3], r[4], r[5] = all, update, draw, synth, overlay
  ring[last] = r
  sum = sum or { n = 0, all = 0, update = 0, draw = 0, synth = 0, overlay = 0, waste = 0, worst = {} }
  sum.n, sum.all, sum.overlay = sum.n + 1, sum.all + all, sum.overlay + overlay
  if all > (sum.worst[1] or 0) then sum.worst = { all, update, draw, synth, overlay } end
  sum.update, sum.draw, sum.synth = sum.update + update, sum.draw + draw, sum.synth + synth
end

function P.begin()
  if Settings.perf == "off" then
    if begun or shown then reset() end
    return
  end
  local t = clock()
  if begun then P.add(t - begun, now.update, now.draw, Sound.spent, now.overlay) end
  begun, mark = t, t
  now.update, now.draw, now.overlay, Sound.spent = 0, 0, 0, 0
  measure()
  local used = collectgarbage("count")
  if before and used > before then
    waste = waste + used - before
    if sum then sum.waste = sum.waste + used - before end
  end
  before = used
end

-- What part of the drawing took how long, for the file: "camera", "land" and "people" of areas in 3D (src/ui/landview.lua), and
-- how many triangles. P.on(): is anybody asking?
function P.on() return sum ~= nil end
function P.also(what, n)
  if not sum then return end
  sum.also = sum.also or {}
  sum.also[what] = (sum.also[what] or 0) + n
end

-- What was done since the last call counts as `part`
function P.lap(part)
  if not mark then return end
  local t = clock()
  now[part], mark = now[part] + t - mark, t
end

-- i = 1: the newest picture
local function sample(i) return ring[(last - i) % P.KEEP + 1] end

-- Seconds of a picture in the last second (or in the last one, when that took longer): in the mean
-- { all, update, draw, synth, overlay }, and the most of each among all that are kept. nil without any.
function P.summary()
  local mean, most, n = { 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 0 }, 0
  for i = 1, P.KEEP do
    local r = sample(i)
    if not r then break end
    local recent = mean[1] < 1
    if recent then n = n + 1 end
    for k = 1, 5 do
      if recent then mean[k] = mean[k] + r[k] end
      most[k] = math.max(most[k], r[k])
    end
  end
  if n == 0 or mean[1] <= 0 then return nil end
  for k = 1, 5 do
    mean[k] = mean[k] / n
  end
  return mean, most
end

local function MB(bytes) return ("%.1f MB"):format(bytes / 2 ^ 20) end

-- Bytes on the Vita: what the program has taken of its memory, and what is free for pictures and what there is of that
local function vita()
  if love._os ~= "Vita" then return nil end
  local m = { require("vita.memory")() } -- see tools/vita/vita.cpp
  return m[1], m[6] + m[8], m[7] + m[9]
end

-- KB of the whole program: only Linux and Android tell. Elsewhere it does not even look for the file, twice a second.
local function resident()
  if love._os ~= "Linux" and love._os ~= "Android" then return nil end
  local f = io.open("/proc/self/status")
  if not f then return nil end
  local text = f:read("*a")
  f:close()
  return text and tonumber(text:match("VmRSS:%s*(%d+)"))
end

-- ms are the mean of a picture, but for the worst one; free: for pictures, only on the Vita; empty: not known
P.COLUMNS = table.concat({
  "time",
  "fps",
  "ms",
  "worst ms",
  "game ms",
  "sound ms",
  "drawing ms",
  "overlay ms",
  "waiting ms",
  "Lua MB",
  "new MB/s",
  "program MB",
  "free MB",
  "textures MB",
  "draw calls",
  "screen",
  "place",
  "worst: game",
  "sound",
  "drawing",
  "overlay",
  "waiting",
  "compiler",
  -- only on the Vita, the mean of the pictures that were measured; "waits": for the graphics chip, the screen or the limit
  "measured",
  "Lua ms",
  "LÖVE ms",
  "C++ ms",
  "vitaGL ms",
  "scenes ms",
  "waits ms",
  "LÖVE calls",
  "vitaGL calls",
  "battery %",
  "battery mAh",
  "charging",
  "processor MHz",
  "graphics MHz",
  "saving",
  "speed",
  "C++ drawing",
  "combined",
  "3D camera ms", -- the parts of "drawing ms" in areas in 3D
  "3D land ms",
  "3D people ms",
  "3D triangles",
}, "\t")

local function parts(t)
  local out = { t and t.n or 0 }
  for i, name in ipairs(PARTS) do
    out[i + 1] = t and (i <= 6 and "%.2f" or "%.0f"):format(t[name] / t.n * (i <= 6 and 1000 or 1)) or ""
  end
  return table.concat(out, "\t")
end

-- The battery tells its charge in steps, so only rows some minutes apart say how much was used
local function battery()
  local percent, left, charging, cpu, gpu = require("src.power").battery()
  if not percent then return "\t\t\t\t\t\t" end
  return table.concat(
    { percent, left, charging and "yes" or "no", cpu, gpu, Settings.saving and "on" or "off", require("src.speed").now },
    "\t"
  )
end

local function note()
  local App, scene, s = require("src.app"), require("src.core.scenes").top(), love.graphics.getStats()
  local taken, free = vita()
  local program = taken or (resident() or 0) * 1024
  local function ms(v) return ("%.1f"):format(v / sum.n * 1000) end
  local w = sum.worst
  local function also(what) return sum.also and sum.also[what] and ("%.2f"):format(sum.also[what] / sum.n * 1000) or "" end
  local function of(v) return ("%.1f"):format(v * 1000) end
  local function mb(bytes) return bytes and bytes > 0 and ("%.1f"):format(bytes / 2 ^ 20) or "" end
  rows[#rows + 1] = table.concat({
    os.date("%H:%M:%S"),
    ("%.1f"):format(sum.n / sum.all),
    ms(sum.all),
    of(w[1]),
    ms(sum.update),
    ms(sum.synth),
    ms(sum.draw),
    ms(sum.overlay),
    ms(math.max(0, sum.all - sum.update - sum.draw - sum.overlay)),
    mb(collectgarbage("count") * 1024),
    ("%.1f"):format(sum.waste / 1024 / sum.all),
    mb(program),
    mb(free),
    mb(s.texturememory),
    s.drawcalls,
    scene and require("src.report").sceneName(scene) or "",
    App.state and App.state.map or "",
    of(w[2]),
    of(w[4]),
    of(w[3]),
    of(w[5]),
    of(math.max(0, w[1] - w[2] - w[3] - w[5])),
    require("src.compiler").on() and "on" or "off",
    parts(sum.parts),
    battery(),
    require("src.core.cdraw").names(),
    Settings.started.grouped and "on" or "off",
    also("camera"),
    also("land"),
    also("people"),
    sum.also and sum.also.triangles and ("%.0f"):format(sum.also.triangles / sum.n) or "",
  }, "\t")
  sum = nil
  if clock() - written >= WRITE then save() end
end

-- The lines below the graph, { label, value }; an empty one is a gap
local function read(mean, most, passed)
  local T = require("src.lang").text
  local lines = {}
  local function add(id, value) lines[#lines + 1] = { T(id), tostring(value) } end
  local function gap() lines[#lines + 1] = {} end
  local function time(id, k) add(id, T("perf.time", mean[k] * 1000, most[k] * 1000)) end

  time("perf.update", 2)
  time("perf.synth", 4)
  time("perf.draw", 3)
  time("perf.overlay", 5)
  add("perf.rest", ("%.1f ms"):format(math.max(0, mean[1] - mean[2] - mean[3] - mean[5]) * 1000))
  gap()

  add("perf.lua", T("perf.new", MB(collectgarbage("count") * 1024), MB(waste * 1024 / passed)))
  local program = resident()
  if program then add("perf.program", MB(program * 1024)) end
  local taken, free, all = vita()
  if taken then
    add("perf.program", MB(taken))
    add("perf.free", T("perf.of", MB(free), MB(all)))
  end
  local s = love.graphics.getStats()
  local places, old, count = require("src.places").held()
  local pictures, number = require("src.cache").total()
  add("perf.textures", ("%s (%d)"):format(MB(s.texturememory), s.textures or s.images + s.canvases))
  add("perf.place", MB(places - old))
  add("perf.past", ("%s / %d MB (%d)"):format(MB(old), Settings.places, count))
  add("perf.pictures", ("%s (%d)"):format(MB(pictures), number))
  if s.buffermemory then add("perf.buffers", ("%s (%d)"):format(MB(s.buffermemory), s.buffers)) end
  add("perf.fonts", s.fonts)
  add("perf.calls", T("perf.batched", s.drawcalls, s.drawcallsbatched or 0))
  add("perf.switches", ("%d / %d"):format(s.canvasswitches, s.shaderswitches))
  gap()

  local sound = Sound.stats()
  if sound.tune then
    add("perf.music", T("perf.tune", sound.tune, math.floor(sound.time / 60), math.floor(sound.time) % 60))
    add("perf.ahead", T("perf.voices", sound.ahead * 1000, sound.voices))
  else
    add("perf.music", "-")
  end
  add("perf.effects", ("%s (%d)"):format(MB(sound.bytes), sound.effects))
  add("perf.playing", sound.playing)
  gap()

  local App, scene = require("src.app"), require("src.core.scenes").top()
  local name = scene and require("src.report").sceneName(scene) or "-"
  local p = scene and scene.field and scene.field.p or scene and scene.p -- where the player stands, for authors of mods
  local spot = type(p) == "table" and p.x and p.y and (", x %d, y %d"):format(p.x, p.y) or ""
  add("perf.scene", (App.state and App.state.map and T("perf.at", name, App.state.map) or name) .. spot)
  local w, h = love.graphics.getPixelDimensions()
  add("perf.window", ("%d x %d"):format(w, h))
  return lines
end

-- The lines between two gaps as one text for each column: { labels, values, count = lines }
local function blocks(lines)
  local out, left, right = {}, {}, {}
  local function done()
    if #left == 0 then return end
    out[#out + 1] = { table.concat(left, "\n"), table.concat(right, "\n"), count = #left }
    left, right = {}, {}
  end
  for _, l in ipairs(lines) do
    if l[1] then
      left[#left + 1], right[#right + 1] = l[1], l[2]
    else
      done()
    end
  end
  done()
  return out
end

local function tint(seconds)
  if seconds <= GOOD then return 0.35, 0.9, 0.5 end
  if seconds <= FAIR then return 1, 0.8, 0.3 end
  return 1, 0.4, 0.35
end

local function shade(seconds, alpha)
  local r, g, b = tint(seconds)
  love.graphics.setColor(r, g, b, alpha)
end

local function high(seconds) return math.min(1, seconds / TOP) end

-- A bar for each picture, the newest at the right: the bright part is work, the dark one waiting
local function graph(x, y, w, h)
  local lg, step = love.graphics, w / P.KEEP
  for i = 1, P.KEEP do
    local r = sample(i)
    if not r then break end
    for k = 1, 2 do
      local v = k == 1 and r[1] or r[2] + r[3]
      shade(r[1], k == 1 and 0.4 or 1)
      lg.rectangle("fill", x + w - i * step, y + h - high(v) * h, step, high(v) * h)
    end
  end
end

-- The same with the mesh: place i of `ring` has the bars from i - 1 to i, as high as 1. Drawn in two parts, the older
-- pictures at the left.
local function meshed(x, y, w, h)
  local lg, step = love.graphics, w / P.KEEP
  if not bars then
    bars, barred = lg.newMesh(P.KEEP * 8, "triangles", "stream"), added - P.KEEP
    local map = {}
    for i = 0, P.KEEP * 2 - 1 do
      for _, corner in ipairs({ 1, 2, 3, 1, 3, 4 }) do
        map[#map + 1] = i * 4 + corner
      end
    end
    bars:setVertexMap(map)
  end
  for back = math.min(P.KEEP, added - barred), 1, -1 do
    local i = (last - back) % P.KEEP + 1
    local s = ring[i]
    for k = 0, s and 1 or -1 do
      local r, g, b = tint(s[1])
      local at, a, top = (i - 1) * 8 + k * 4, k == 0 and 0.4 or 1, -high(k == 0 and s[1] or s[2] + s[3])
      bars:setVertex(at + 1, i - 1, top, 0, 0, r, g, b, a)
      bars:setVertex(at + 2, i, top, 0, 0, r, g, b, a)
      bars:setVertex(at + 3, i, 0, 0, 0, r, g, b, a)
      bars:setVertex(at + 4, i - 1, 0, 0, 0, r, g, b, a)
    end
  end
  barred = added
  lg.setColor(1, 1, 1)
  local left = x + w - last * step
  if last < P.KEEP then
    bars:setDrawRange(last * 12 + 1, (P.KEEP - last) * 12)
    lg.draw(bars, left - w, y + h, 0, step, h)
  end
  bars:setDrawRange(1, last * 12)
  lg.draw(bars, left, y + h, 0, step, h)
end

local LEFT, TALL = 4, 26 -- where the panel begins, the height of the graph

-- How large the panel is with the fonts that are set
local function measured()
  local App, all = require("src.app"), Settings.perf == "all"
  local font, bold = App.fonts.tiny, App.fonts.small
  local w, h = bold:getWidth(shown.fps) + font:getWidth(shown.frame) + 18, bold:getHeight() + 4
  if all then
    for _, l in ipairs(shown.lines) do
      h = h + (l[1] and font:getHeight() or 4)
      if l[1] then w = math.max(w, font:getWidth(l[1]) + font:getWidth(l[2]) + 22) end
    end
    h = h + 32
  end
  shown.w, shown.h = w, h
end

-- All but the graph
local function panel()
  local lg, App = love.graphics, require("src.app")
  local font, bold = App.fonts.tiny, App.fonts.small
  local x, y, w = LEFT, LEFT, shown.w
  lg.setColor(0.03, 0.05, 0.1, 0.8)
  lg.rectangle("fill", x, y, w, shown.h, 3, 3)
  x, y, w = x + 6, y + 2, w - 12
  shade(shown.mean, 1)
  lg.setFont(bold)
  lg.print(shown.fps, x, y)
  lg.setFont(font)
  lg.setColor(1, 1, 1)
  lg.print(shown.frame, x + w - font:getWidth(shown.frame), y + bold:getBaseline() - font:getBaseline())
  if not shown.blocks then return end
  y = y + bold:getHeight() + TALL + 4
  for _, block in ipairs(shown.blocks) do -- a line at a time took longer than the whole game
    lg.setColor(0.7, 0.8, 0.95)
    lg.print(block[1], x, y)
    lg.setColor(1, 1, 1)
    lg.printf(block[2], x, y, w, "right")
    y = y + block.count * font:getHeight() + 4
  end
end

local function pictures()
  local lg = love.graphics
  local x, y, w = LEFT + 6, LEFT + 2 + require("src.app").fonts.small:getHeight(), shown.w - 12
  if kept then
    meshed(x, y, w, TALL)
  else
    graph(x, y, w, TALL)
  end
  lg.setColor(1, 1, 1, 0.35)
  for _, rate in ipairs({ 60, 30 }) do
    lg.rectangle("fill", x, y + TALL - TALL / (rate * TOP), w, 0.5)
  end
end

-- k: px of the screen for one of the panel
local function paint(scaled, k)
  local lg = love.graphics
  local w, h = math.ceil((LEFT + shown.w) * k) + 1, math.ceil((LEFT + shown.h) * k) + 1
  if not sheet or sheet:getWidth() < w or sheet:getHeight() < h then
    if sheet then w, h = math.max(w, sheet:getWidth()), math.max(h, sheet:getHeight()) end
    sheet = lg.newCanvas(w, h, { dpiscale = 1 })
    sheet:setFilter("nearest", "nearest")
  end
  lg.push("all")
  lg.reset()
  lg.setCanvas(sheet)
  lg.clear(0, 0, 0, 0)
  scaled(panel)
  lg.pop()
  shown.painted = true
end

local function draw()
  if sum and sum.all >= ROW then note() end
  local t = clock()
  if not shown or t - since >= EVERY or shown.kind ~= Settings.perf then
    local mean, most = P.summary()
    if not mean then return end
    local T = require("src.lang").text
    shown = {
      kind = Settings.perf,
      mean = mean[1],
      fps = T("perf.fps", math.floor(1 / mean[1] + 0.5)),
      frame = T("perf.frame", mean[1] * 1000, most[1] * 1000),
      lines = Settings.perf == "all" and read(mean, most, math.max(t - since, EVERY)) or nil,
    }
    shown.blocks = shown.lines and blocks(shown.lines)
    since, waste = t, 0
  end
  local lg, View, Fonts = love.graphics, require("src.core.view"), require("src.fonts")
  local less, d = math.min(1, View.h / 300), lg.getDPIScale()
  local function scaled(f, scale)
    lg.scale(scale or View.scale * d)
    Fonts.scaled(less, f)
  end
  if not shown.w then
    lg.push()
    scaled(measured)
    lg.pop()
  end
  if kept and not shown.painted then paint(scaled, View.scale * d * less) end
  lg.push("all")
  lg.origin()
  lg.translate(View.ox, View.oy)
  if kept then
    lg.setColor(1, 1, 1)
    lg.setBlendMode("alpha", "premultiplied")
    lg.draw(sheet, 0, 0, 0, 1 / d)
    lg.setBlendMode("alpha")
    if shown.blocks then scaled(pictures, View.scale) end
  else
    scaled(function()
      panel()
      if shown.blocks then pictures() end
    end, View.scale)
  end
  lg.pop()
end

-- Over everything else, at the top left; in px of the view, but smaller where a view is too low for all lines
function P.draw()
  if Settings.perf == "off" then return end
  hold(true)
  draw()
  hold(false)
end

return P
