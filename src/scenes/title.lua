-- The launcher: the supported games, what is imported of each (src/library.lua), and the way into a game.
-- Its look follows the Digital World Patcher: dark blue with a grid, hexagons, orange and cyan.
local Log = require("src.log")
local Lang = require("src.lang")
local T = Lang.text
local Settings = require("src.settings")
local View = require("src.core.view")
local Input = require("src.core.input")
local Layout = require("src.ui.layout")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local App = require("src.app")
local St = require("src.state")
local Rest = require("src.rest")
local Report = require("src.report")
local Disk = require("src.diskcache")
local Engine = require("src.engine")
local Library = require("src.library")
local Opening = require("src.opening")
local Code = require("src.code")
local Compiler = require("src.compiler")
local Step = require("src.step")
local Mods = require("src.mods")
local Packs = require("src.modding.packs")
local Kept = require("src.modding.kept")
local Archive = require("src.archive")
local Saves = require("src.saves")
local Slots = require("src.ui.slots")
local History = require("src.ui.history")
local Version = require("src.version")
local Web = require("src.web")
local List = require("src.ui.list")
local Pick = require("src.ui.filepick")
local Keys = require("src.ui.vitakeys")
local SyncBox = require("src.ui.syncbox")
local lg = love.graphics

local Title = {}
Title.__index = Title
-- Seconds of a frame for reading a game: for the page that is shown, and before there is one
local OPENING, AHEAD = 0.008, 0.007

local D = require("src.ui.launch")
local C, color, mix, vivid, hexagon, dashed, button = D.C, D.color, D.mix, D.vivid, D.hexagon, D.dashed, D.button

function Title.new(opts)
  local self = setmetatable({ opts = opts or {}, t = 0, row = 1, col = 1, head = 2, games = {}, spots = {} }, Title)
  for _, path in ipairs(require("data.games.init")) do
    self.games[#self.games + 1] = { game = require(path) }
  end
  self.buttons = {
    { label = "launch.importrom", act = function() self:askRom() end },
    { label = "launch.importsave", act = function() self:askSave() end },
    { label = "launch.demo", act = function() self:demo() end },
    { label = "system.report", act = function() self:askReport() end },
  }
  if not Web.on then -- a page cannot open a folder of the player
    table.insert(self.buttons, 3, { label = "sync.title", act = function() SyncBox.open(self) end })
  end
  local version = Version.now()
  self.heads = { -- the buttons at the top right; narrow, wide: their width in such a view
    {
      label = function(wide)
        return not version and T("history.open") or wide and T("history.version", version) or version
      end,
      act = function() self:openHistory() end,
      narrow = 92,
      wide = 146,
    },
    {
      label = function() return T("language.name") end,
      act = function() self:askLanguage() end,
      narrow = 62,
      wide = 90,
    },
  }
  return self
end

function Title:refresh()
  for _, g in ipairs(self.games) do
    g.state, g.saves, g.save = Library.state(g.game), Saves.list(g.game.id), Saves.newest(g.game.id)
  end
  if self.slots then self.slots:refresh() end
end

local function clock(seconds) return ("%d:%02d"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60) end
local function fileName(path) return path:match("[^/\\]+$") or path end

local function byId(self, id)
  for _, g in ipairs(self.games) do
    if g.game.id == id then return g end
  end
end

-- Into a game -----------------------------------------------------------------

-- slot: the one to load, and to save in; nil: the newest, or the first free one for a new game
function Title:start(content, fresh, slot)
  Opening.drop()
  App.content = content
  Step("game opened")
  Compiler.play(true)
  Step("compiler set")
  require("src.slow").game(content)
  if not content.demo then
    local newest = Saves.newest(content.game.id)
    content.slot = slot or not fresh and newest and newest.slot or Saves.free(content.game.id)
  end
  local o = self.opts
  local quick = o.quick or o.map or o.battle or o.fight
  local saved
  if not o.fresh and not fresh and not content.demo then
    local ok, state = Log.try("load", St.load, content)
    if not ok then
      App.content = nil
      if content.close then content.close() end
      return self:say(T("launch.unreadable", tostring(state)), true)
    end
    saved = state
  end
  content.trial = o.fresh and (o.fight or o.battle) and true or nil
  App.state = saved or St.new(content, quick, o.level)
  Step("save read")
  local function begin()
    Step("to the field")
    Scenes.switch(require("src.scenes.field").new())
    Step("field there")
  end
  local missing = saved and Kept.missing(saved, content) or {}
  if #missing > 0 then return self:askMissing(missing, begin) end
  local maps = content.game.maps
  if saved or quick or not (maps and maps.story and maps.hero and content.maps.script) then return begin() end
  if maps.story.named then return begin() end -- the one who is played has a name of his own
  local function team()
    if not content.packs then return begin() end
    Scenes.switch(require("src.scenes.packs").new(begin))
  end
  Scenes.switch(require("src.scenes.newgame").new(team))
end

-- Some of what is in the save belongs to mods that are not there: what, and of which. Nothing is written yet, so one can
-- still turn back.
function Title:askMissing(missing, begin)
  local content, lines, LINES, THINGS = App.content, {}, 4, 5
  for i, mod in ipairs(missing) do
    if i > LINES then
      lines[#lines + 1] = T("mods.more", #missing - LINES)
      break
    end
    local names = {}
    for k, thing in ipairs(mod.things) do
      if k > THINGS then
        names[k] = T("mods.more", #mod.things - THINGS)
        break
      end
      local name = thing.name
      if thing.nick and thing.nick ~= name then name = thing.nick .. " (" .. name .. ")" end
      if thing.level then name = T("mods.level", name, thing.level) end
      if thing.form then name = T("mods.form", name) end
      if (thing.n or 1) > 1 then name = name .. " x" .. thing.n end
      names[k] = name
    end
    lines[#lines + 1] = T("mods.from", mod.title, T(("mods.why.%s"):format(mod.state)))
      .. " "
      .. table.concat(names, ", ")
  end
  local function leave()
    App.content, App.state = nil, nil
    if content.close then content.close() end
  end
  self:ask(T("mods.missing"), table.concat(lines, "\n") .. "\n\n" .. T("mods.missingabout"), {
    { label = T("mods.play"), act = begin },
    {
      label = T("mods.manage"),
      act = function()
        leave()
        self:open(byId(self, content.game.id), content.slot)
        self.slots:showMods()
      end,
    },
  })
  self.box.back = leave
end

function Title:demo() self:start(require("src.demo").load(require("data.games.dwds.game"))) end

-- Shows a line first and does the work in the next frame, since the work may take a moment.
function Title:soon(label, act) self.work = { label = label, act = act, wait = 2 } end

function Title:play(game, fresh, slot)
  Step("play")
  if self.slots then
    self.slots:close()
    self.slots = nil
  end
  self:soon(T("launch.starting", game.title), function()
    Step("opening")
    local ok, content = Log.try("library", Opening.take, game)
    if not ok then
      self:say(tostring(content), true)
      return
    end
    self:start(content, fresh, slot)
  end)
end

-- Into the game that was open when the system ended the app. Returns false when there was none.
function Title:goBack()
  local rest = Rest.take()
  for _, g in ipairs(rest and self.games or {}) do
    if g.game.id == rest.game and g.state == "ready" then
      self:soon(T("launch.starting", g.game.title), function()
        local ok, why = Log.try("rest", function()
          App.content = Opening.take(g.game)
          Compiler.play(true)
          App.content.slot = rest.slot
          App.state = St.restore(rest.state, App.content)
          Scenes.switch(require("src.scenes.field").new())
        end)
        if ok then return end
        if App.content and App.content.close then App.content.close() end
        App.content, App.state = nil, nil
        Compiler.play(false)
        Rest.drop()
        self:say(T("launch.unreadable", tostring(why)), true)
      end)
      return true
    end
  end
  return false
end

function Title:say(text, bad)
  self.note, self.bad = text, bad
  if bad then Log.warn("launcher", "%s", tostring(text)) end
end

function Title:enter()
  self.slots = nil
  require("src.sound").reset()
  require("src.ui.cast").reset()
  -- what remembers the game would keep all of it in memory
  require("src.ahead").stop()
  require("src.seamless").leave()
  require("src.ui.landview").leave()
  require("src.places").clear()
  require("src.ui.battle.scan").reset()
  require("src.ui.battle.classic").reset()
  require("src.ui.parts").reset()
  G.cache:clear()
  if App.content and App.content.close then App.content.close() end
  App.content, App.state, App.farmReport, App.canDigivolve = nil, nil, nil, nil
  Compiler.play(false)
  if jit then jit.flush() end -- compiled code keeps the tables it was made for, up to 25 MB of the game that was left
  collectgarbage()
  self:refresh()
  local o = self.opts
  if o ~= App.opts then -- not at the start: the player has left a game
    Rest.drop()
  elseif self:goBack() then
    return
  end
  if o.demo then return self:demo() end
  if o.rom then -- straight from a ROM, for tests
    local ok, content = pcall(Library.openRom, o.rom)
    if ok then return self:start(content) end
    self:say(T("launch.notopened", o.rom, tostring(content)), true)
  end
  for _, g in ipairs(self.games) do
    if o.game == g.game.id then
      if g.state == "ready" then return self:play(g.game) end
      self:say(T("launch.notimported", g.game.title), true)
    end
  end
  self.look = {} -- games to import by themselves, if their ROM is still where it was
  for _, g in ipairs(self.games) do
    if g.state ~= "ready" then self.look[#self.look + 1] = g end
  end
end

-- Import a ROM ----------------------------------------------------------------

-- What the launcher has open of a game is of no use any more
function Title:letGo()
  Opening.drop()
  if self.slots then self.slots.content = nil end
end

function Title:importRom(bytes, source, all)
  local job, why = Library.import(bytes, source, all)
  if not job then
    self:say(why, true)
    return
  end
  self:letGo()
  self.box, self.job = nil, job
  for i, g in ipairs(self.games) do
    if g.game.id == job.game.id then
      self.row, self.col = 1, i
    end
  end
  self:say(nil)
end

-- A packed file: every ROM in it is imported, one after the other (Title:update goes on with it). only: just that of
-- this game. done(found) is called at the end, and then nothing is said when there was none.
function Title:unpack(bytes, source, name, done, only)
  local pack = { label = T("launch.unpacking", name), progress = 0, titles = {} }
  pack.co = coroutine.create(function()
    local function step(share)
      pack.progress = share
      coroutine.yield()
    end
    local why
    coroutine.yield()
    for _, read in ipairs(Library.roms(bytes, step)) do
      local rom = read()
      local good = Library.isRom(rom, only)
      pack.found = pack.found or good
      if good then
        coroutine.yield(rom)
      elseif not only then
        why = select(2, Library.import(rom))
      end
      rom = nil -- no longer needed while the next one is unpacked
      if only and good then break end
      collectgarbage()
    end
    if not pack.found then error(why or T("archive.none"), 0) end
  end)
  pack.source, pack.done = source, done
  self.box, self.pack = nil, pack
end

function Title:goOn(budget)
  local pack, start = self.pack, love.timer.getTime()
  repeat
    local ok, rom = coroutine.resume(pack.co)
    if not ok then
      self.pack = nil
      if pack.done then
        pack.done(pack.found, tostring(rom))
      else
        self:say(T("launch.notread", tostring(rom)), true)
      end
      return
    elseif rom then
      pack.progress = 0
      return self:gotRom(rom, pack.source)
    elseif coroutine.status(pack.co) == "dead" then
      self.pack = nil
      if pack.done then pack.done(pack.found) end
      if #pack.titles > 1 then self:say(T("launch.importedall", table.concat(pack.titles, ", "))) end
      return
    end
  until love.timer.getTime() - start >= budget
end

-- bytes: of the file, or a reader of Library.romFile()
function Title:gotRom(bytes, source)
  local close = type(bytes) == "table" and bytes.close or function() end
  if type(bytes) == "string" and Archive.kind(bytes) == "zip" then -- it may hold a save instead
    local save = not Packs.isMod(bytes) and Saves.unpack(bytes, true)
    if save then return self:gotSave(save) end
  end
  if type(bytes) == "string" and Packs.isMod(bytes) then return self:gotMod(bytes) end
  if type(bytes) == "string" and Archive.kind(bytes) then return self:unpack(bytes, source, fileName(source or "")) end
  local again = self.again
  self.again = nil
  if Library.isRom(bytes) then
    local game = require("src.games").find(bytes)
    if Library.state(game) == "ready" and again ~= game.id then
      close()
      self:say(T("launch.already", game.title))
      return
    end
    return self:importRom(bytes, source, again == game.id)
  end
  local _, why = Library.import(bytes, source)
  close()
  self:say(why, true)
end

local function reading(self, path, why, act, isRom)
  if not path then return self:say(why, true) end
  self:soon(T("launch.reading", fileName(path)), function()
    local bytes, wrong = isRom and Library.romFile(path)
    if not bytes then
      bytes, wrong = Library.readFile(path)
    end
    if bytes then
      act(bytes)
    else
      self:say(T("launch.notread", tostring(wrong)), true)
    end
  end)
end

-- Lets the player choose a file. Returns false when there is no way to, and the folder to copy it to where there is one.
function Title:choose(title, kind, pattern, done)
  local files, folder = Pick.inbox(pattern)
  if not files then return Pick.open(title, kind, pattern, done) end
  local rows = {}
  for i, f in ipairs(files) do
    rows[i] = { label = f.name, act = function() done(f.path) end }
  end
  if #rows == 0 then return false, folder end
  self:ask(title, T("launch.infolder", folder), rows)
  return true
end

-- Where a file has to be copied to on devices without a file dialog. act: looks again
function Title:explain(title, text, act)
  self:ask(title, text, { { label = T("launch.lookagain"), act = act } })
  self.box.large = true
end

-- again: read this game anew even if it is imported; looked: there was no file a moment ago
function Title:askRom(again, looked)
  self.box, self.again = nil, again and again.id
  local ok, folder = self:choose(
    T("launch.chooserom"),
    T("launch.romtype"),
    "nds;zip;7z;gz;tgz;tar",
    function(path, why)
      reading(self, path, why, function(bytes) self:gotRom(bytes, path) end, true)
    end
  )
  if ok then return end
  if not folder then return self:say(T("launch.droprom")) end
  local text = T("launch.copyrom", folder)
  if looked then text = T("launch.stillnone") .. "\n\n" .. text end
  self:explain(T("launch.importrom"), text, function() self:askRom(again, true) end)
end

function Title:readAgain(game)
  self.box = nil
  self:soon(T("launch.looking"), function()
    local rom, source, packed = Library.findRom(game, true)
    if rom then
      self:importRom(rom, source, true)
    elseif packed then
      self.again = game.id
      self:unpack(packed, source, fileName(source), function(found, why)
        if why then
          self:say(T("launch.notread", why), true)
        elseif not found then
          self:askRom(game)
        end
      end, game)
    else
      self:askRom(game)
    end
  end)
end

-- Import a save of the original -----------------------------------------------

function Title:askSave(looked)
  self.box = nil
  local ok, folder = self:choose(
    T("launch.choosesave"),
    T("launch.savetypes"),
    "sav;dsv;zip;" .. Saves.ENDING,
    function(path, why)
      reading(self, path, why, function(bytes) self:gotSave(bytes) end)
    end
  )
  if ok then return end
  if not folder then return self:say(T("launch.dropsave", Saves.ENDING)) end
  local text = T("launch.copysave", Saves.ENDING, folder)
  if looked then text = T("launch.stillnone") .. "\n\n" .. text end
  self:explain(T("launch.importsave"), text, function() self:askSave(true) end)
end

-- A save this engine has exported
function Title:gotExport(bytes)
  local id, data = Saves.parse(bytes)
  if not id then return self:say(data, true) end
  local g = byId(self, id)
  if not g then return self:say(T("launch.unknowngame"), true) end
  if g.state ~= "ready" then return self:say(T("launch.romfirst", g.game.title), true) end
  self:soon(T("launch.importing"), function()
    local ok, slot, why = Log.try("import", function()
      local content = Library.open(g.game)
      local a, b = Saves.import(data, content)
      if content.close then content.close() end
      return a, b
    end)
    if not ok or not slot then return self:say(tostring(ok and why or slot), true) end
    self:refresh()
    self:open(g, slot)
    self:say(T("launch.inslot", slot))
  end)
end

function Title:gotSave(bytes)
  if Archive.kind(bytes) then
    bytes = Saves.unpack(bytes)
    if not bytes then return self:say(T("launch.nogame"), true) end
  end
  if Saves.isExport(bytes) then return self:gotExport(bytes) end
  local Sav = require("src.sav")
  local id, why = Sav.find(bytes)
  if not id then return self:say(tostring(why), true) end
  local g = byId(self, id)
  if g.state ~= "ready" then return self:say(T("launch.romfirst", g.game.title), true) end
  local rows = {}
  for _, s in ipairs(Sav.slots(bytes, id)) do
    if s.ok then
      rows[#rows + 1] = {
        label = T("launch.played", s.name, clock(s.time)),
        right = T("bit", s.money),
        act = function() self:takeSave(bytes, s, g) end,
      }
    end
  end
  if #rows == 0 then return self:say(T("launch.nogame"), true) end
  self:ask(g.game.title, T("launch.importthis"), rows)
end

function Title:takeSave(bytes, slot, g)
  self.box = nil
  self:soon(T("launch.importing"), function()
    local ok, state, left = Log.try("import", function()
      local content = Library.open(g.game)
      local fine, a, b = pcall(require("src.sav").read, bytes, slot.slot, content)
      local at = fine and a and a.map and content.maps and content.maps.info(a.map)
      if at then a.place = at.name end
      if content.close then content.close() end
      if not fine then error(a, 0) end
      return a, b
    end)
    if not ok or not state then return self:say(T("launch.saveimportfailed", tostring(ok and left or state)), true) end
    local free = Saves.free(g.game.id)
    if not St.save(state, { game = g.game, slot = free }) then return self:say(T("launch.notwritten"), true) end
    self:refresh()
    local text = T("launch.saveimported")
    if left and #left > 0 then text = text .. "\n\n" .. T("launch.nottaken") .. "\n- " .. table.concat(left, "\n- ") end
    self:ask(
      g.game.title,
      text,
      { { label = T("launch.continue"), act = function() self:play(g.game, false, free) end } }
    )
  end)
end

-- Import a mod ----------------------------------------------------------------

function Title:askMod(looked)
  self.box = nil
  local ok, folder = self:choose(T("mods.choose"), T("mods.filetype"), "zip", function(path, why)
    reading(self, path, why, function(bytes) self:gotMod(bytes) end)
  end)
  if ok then return end
  if not folder then return self:say(T("mods.drop")) end
  local text = T("mods.copy", folder)
  if looked then text = T("launch.stillnone") .. "\n\n" .. text end
  self:explain(T("mods.import"), text, function() self:askMod(true) end)
end

-- A packed mod: what it says about itself, and only then it is written
function Title:gotMod(bytes)
  local pack, why = Packs.open(bytes, Mods.own)
  if not pack then return self:say(why, true) end
  local mod, old = pack.mod, Mods.find(pack.mod.id)
  local by = T("mods.by", mod.version or "?", mod.author or T("mods.somebody"))
  self:ask(Mods.title(mod), by .. "\n\n" .. Mods.about(mod) .. "\n\n" .. T("mods.trust"), {
    {
      label = old and T("mods.update", old.version or "?") or T("mods.install"),
      act = function()
        local ok, wrong = Packs.install(pack)
        Mods.scan()
        local s = self.slots
        if s and s.showMods then
          s:adjust()
          s:showMods(Mods.find(mod.id))
        end
        self:say(ok and T(old and "mods.updated" or "mods.installed", Mods.title(mod)) or wrong, not ok)
      end,
    },
  })
end

-- Boxes -----------------------------------------------------------------------

-- Closes the box; box.back is what comes then
function Title:shut()
  local back = self.box and self.box.back
  self.box = nil
  if back then back() end
end

function Title:ask(title, text, rows)
  rows[#rows + 1] = { label = T("launch.cancel"), act = function() self:shut() end }
  self.box = { title = title, text = text, list = List.new(rows) }
  self:say(nil)
end

-- The language of the words and the names of Digimon, the same settings as on the system page. at: the row of the
-- cursor
function Title:askLanguage(at)
  local rows = {}
  for _, l in ipairs(Lang.list()) do
    rows[#rows + 1] = {
      label = l[2],
      right = l[1] == Lang.code and T("choice.on") or nil,
      act = function() Settings.set("language", l[1]) end,
    }
  end
  for _, item in ipairs(Settings.list) do
    if item.key == "names" then
      rows[#rows + 1] = {
        label = T(item.label),
        right = Settings.label(item),
        act = function()
          Settings.cycle(item)
          self:askLanguage(#rows - 1)
        end,
      }
    end
  end
  rows[#rows + 1] = { label = T("langrom.row"), act = function() self:askLanguageRom() end }
  self:ask(T("setting.language"), nil, rows)
  if at then self.box.list.sel = at end
end

-- A language out of a ROM somebody has translated (src/langrom.lua): which ROM, which language, then its letters
function Title:askLanguageRom(looked)
  self.box = nil
  local ok, folder = self:choose(T("langrom.choose"), T("launch.romtype"), "nds;zip;7z;gz;tgz;tar", function(path, why)
    reading(self, path, why, function(bytes) self:gotLanguageRom(bytes) end, true)
  end)
  if ok then return end
  if not folder then return self:say(T("langrom.nofile"), true) end
  local text = T("launch.copyrom", folder)
  if looked then text = T("launch.stillnone") .. "\n\n" .. text end
  self:explain(T("langrom.title"), text, function() self:askLanguageRom(true) end)
end

function Title:gotLanguageRom(bytes)
  self:letGo()
  local LangRom = require("src.langrom")
  local ok, job = Log.try("langrom", function()
    if type(bytes) == "table" then return LangRom.open(bytes) end
    return LangRom.open(Library.romIn(bytes))
  end)
  if type(bytes) == "table" and bytes.close then bytes.close() end
  collectgarbage()
  if not ok then return self:say(T("launch.notread", tostring(job)), true) end
  local rows = {}
  for _, l in ipairs(LangRom.languages()) do
    rows[#rows + 1] = {
      label = l[2],
      right = l[1],
      act = function()
        if self.slots then self.slots:close() end
        self.slots = require("src.ui.letterpage").new(self, job, l[1], l[2])
      end,
    }
  end
  self:ask(job.game.title, T("langrom.which"), rows)
end

-- A bug report to save, share or copy
function Title:askReport()
  local rows = Report.rows(function(text, bad) self:say(text, bad) end)
  self:ask(T("report.title"), T("report.about"), rows)
end

-- The saves of a game
function Title:open(g, slot)
  if g.state ~= "ready" then return self:askRom() end
  Step("page of the saves")
  if self.slots then self.slots:close() end
  self.box, self.slots = nil, Slots.new(self, g, slot)
  Step("page of the saves there")
end

function Title:openHistory()
  if self.slots then self.slots:close() end
  self.box, self.slots = nil, History.new(self)
end

-- A line of text to type in the place of the games. what: see src/ui/channelpage.lua; back(): what comes afterwards
function Title:write(what, back)
  if self.slots then self.slots:close() end
  self.box, self.slots =
    nil, require("src.ui.channelpage").new(self, function()
      self.slots = nil
      if back then back() end
    end, what)
end

-- Input -----------------------------------------------------------------------

local function megabytes(game) return ("%.1f"):format(Disk.size(game.id) / 2 ^ 20) end

-- Pictures on the disk, see src/fill.lua
function Title:askFill(game)
  local rows = {
    {
      label = T("fill.start"),
      act = function()
        self.box = nil
        if self.slots then self.slots:close() end
        self.slots = nil
        self:soon(T("fill.working"), function() self:fill(game) end)
      end,
    },
    {
      label = T("fill.clear"),
      act = function()
        self.box = nil
        Disk.clear(game.id)
        self:say(T("fill.cleared"))
      end,
    },
  }
  -- to count them takes a moment on a slow memory card
  self:soon(T("fill.counting"), function() self:ask(T("fill.title"), T("fill.about", megabytes(game)), rows) end)
end

function Title:fill(game)
  Opening.drop()
  local ok, content = pcall(Library.open, game)
  if not ok then return self:say(T("launch.notread", tostring(content)), true) end
  local job = require("src.fill").new(game, content)
  function job.over()
    if content.close then content.close() end
    if job.error then return self:say(job.error, true) end
    self:say(job.stop and T("fill.stopped") or T("fill.done", game.title, megabytes(game)))
  end
  self.job = job
  self:say(T("fill.stop", Input.tell("secondary")))
end

-- Letters, while the update channel is edited (src/ui/channelpage.lua)
function Title:typed(text)
  if not self:busy() and self.slots and self.slots.typed then self.slots:typed(text) end
end

function Title:busy() return self.job or self.work or self.pack end

function Title:filedropped(file)
  if self:busy() then return end
  local path = file:getFilename()
  self:soon(T("launch.reading", fileName(path)), function()
    local rom = Library.romFile(path)
    if rom then return self:gotRom(rom, path) end
    if not file:open("r") then return self:say(T("launch.notread2"), true) end
    local bytes = file:read()
    file:close()
    local ending = path:lower():match("%.(%w+)$")
    if ending == "sav" or ending == "dsv" or ending == Saves.ENDING then
      self:gotSave(bytes)
    else
      self:gotRom(bytes, path)
    end
  end)
end

function Title:pressed(a)
  if Keys.busy() then return end
  if self.job and self.job.over and a == "secondary" then self.job.stop = true end
  if self:busy() then return end
  local b = self.box
  if b then
    if a == "up" or a == "down" then
      b.list:move(a == "up" and -1 or 1)
    elseif a == "secondary" then
      self:shut()
    elseif a == "primary" then
      local r = b.list:current()
      if r then
        self.box = r == b.list.rows[#b.list.rows] and b or nil -- the last one shuts it
        r.act()
      end
    end
    return
  end
  if self.slots then return self.slots:pressed(a) end
  if self.row == 0 and (a == "left" or a == "right") then
    self.head = a == "left" and 1 or 2
  elseif a == "left" or a == "right" then
    self.col = (self.col - 1 + (a == "left" and -1 or 1)) % (self.row == 1 and #self.games or #self.buttons) + 1
  elseif a == "up" then
    self.row = math.max(0, self.row - 1)
  elseif a == "down" then
    self.row = math.min(2, self.row + 1)
    if self.row == 2 then self.col = math.min(self.col, #self.buttons) end
  elseif a == "primary" then
    self:say(nil)
    if self.row == 0 then
      self.heads[self.head].act()
    elseif self.row == 1 then
      self:open(self.games[self.col])
    else
      self.buttons[self.col].act()
    end
  end
end

function Title:pointer(x, y)
  if Keys.busy() then return end
  if self.job and self.job.over then self.job.stop = true end
  if self:busy() then return end
  if self.box then
    if self.box.list:click(x, y) ~= nil then return self:pressed("primary") end
    local o = self.box.at
    if o and (x < o[1] or y < o[2] or x >= o[1] + o[3] or y >= o[2] + o[4]) then self:shut() end
    return
  end
  if self.slots then return self.slots:pointer(x, y) end
  for _, s in ipairs(self.spots) do
    if x >= s[1] and x < s[1] + s[3] and y >= s[2] and y < s[2] + s[4] then
      self.row, self.col, self.head = s.row, s.col or self.col, s.head or self.head
      if s.part then return end -- it comes into view first
      return self:pressed("primary")
    end
  end
end

-- The game that is played most likely, where opening one takes long: the one that was saved last
function Title:ahead()
  if not Opening.sliced or self.slots or self.t < 0.3 then return end
  if not Opening.busy() then
    local last, when
    for _, g in ipairs(self.games) do
      local saved = g.save and g.save.saved or 0
      if g.state == "ready" and (not last or saved > when) then
        last, when = g, saved
      end
    end
    if not last then return end
    Opening.begin(last.game)
  end
  Opening.step(AHEAD)
  if Opening.idle() then Code.warm() end
end

function Title:update(dt)
  self.t = self.t + dt
  Keys.update()
  if LOADER and not self.job then -- the loader of the apps asks for a new version while this is shown already
    local text, bad = LOADER.poll()
    if LOADER.result then -- apps from before 2026-12-28 have none
      Log.info("update", "%s", LOADER.result)
      LOADER.result = nil
    end
    if text then
      self.note, self.bad = text, bad
      if bad then Log.warn("update", "%s", (text:gsub("^[^\n]*\n", ""))) end -- without the address of the server
    end
  end
  if self.t > 3 then Engine.look() end -- by then the loader has mostly had its answer
  local id, wrong = Engine.said()
  if id then self:say(T(id), wrong) end
  local w = self.work
  if w then
    w.wait = w.wait - 1
    if w.wait <= 0 then
      self.work = nil
      w.act()
    end
    return
  end
  local job = self.job
  if job then
    if job:step(job.budget or 1 / 40) then
      self.job = nil
      self:refresh()
      if job.over then
        job.over()
      elseif job.error then
        self:say(T("launch.importfailed", job.game.title, job.error), true)
      else
        self:say(T("launch.imported", job.game.title))
        if self.pack then table.insert(self.pack.titles, job.game.title) end
      end
      collectgarbage()
    end
    return
  end
  if self.pack then return self:goOn(1 / 40) end
  if self.slots and self.slots.step then
    Opening.begin(self.slots.g.game)
    self.slots:step(OPENING)
  end
  local g = self.look and table.remove(self.look, 1)
  if g then
    local rom, source, packed = Library.findRom(g.game)
    if rom then
      self:importRom(rom, source)
    elseif packed then
      self:unpack(packed, source, fileName(source), function() end, g.game)
      rom = true
    end
    if not rom and #self.look == 0 then self.loose = Library.loose() end
    return
  end
  local file = self.loose and table.remove(self.loose, 1)
  if file then
    self:soon(T("launch.reading", file.name), function()
      local bytes = love.filesystem.read(file.name)
      if bytes and Archive.kind(bytes) then self:unpack(bytes, nil, file.name, file.done) end
    end)
    return
  end
  self:ahead()
end

-- Drawing ---------------------------------------------------------------------

local STATUS = {
  none = { "launch.none", "mute", "launch.noneact" },
  ready = { "launch.ready", "green", "launch.play" },
  update = { "launch.update", "gold", "launch.noneact" },
}

function Title:drawCard(i, x, y, w, h)
  local g = self.games[i]
  local on, tint = self.row == 1 and self.col == i, vivid(g.game.tint or C.line)
  if on then
    color(tint, 0.35)
    lg.rectangle("fill", x - 3, y - 3, w + 6, h + 6, 9, 9)
  end
  color(C.card)
  lg.rectangle("fill", x, y, w, h, 7, 7)
  local r, g_, b = tint[1], tint[2], tint[3]
  D.shade(x, y, w, h, 7, { r, g_, b, 0.62 }, { r, g_, b, 0.17 }) -- the tint, fading down
  color(on and mix(tint, { 1, 1, 1 }, 0.5) or tint, on and 1 or 0.6)
  lg.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 7, 7)
  color(tint)
  hexagon("fill", x + 22, y + 24, 12)
  lg.setFont(App.fonts.normal)
  lg.setColor(0.05, 0.06, 0.1)
  lg.printf(i, x + 10, y + 17, 25, "center")
  local s = STATUS[g.state] or STATUS.none
  local _, lines = App.fonts.big:getWrap(g.game.title, w - 20)
  lg.setFont(#lines > 2 and App.fonts.talk or App.fonts.big) -- there is room for two
  lg.setColor(0, 0, 0, 0.5)
  lg.printf(g.game.title, x + 13, y + 43, w - 20)
  color(C.text)
  lg.printf(g.game.title, x + 12, y + 42, w - 20)
  local ty = y + 94
  lg.setFont(App.fonts.small)
  local job = self.job
  if job and job.game.id == g.game.id then
    color(C.cyan)
    lg.print(job.label .. " ...", x + 12, ty)
    lg.setColor(0, 0, 0, 0.5)
    lg.rectangle("fill", x + 12, ty + 18, w - 24, 8, 3, 3)
    color(C.cyan)
    lg.rectangle("fill", x + 12, ty + 18, math.max(4, (w - 24) * job.progress), 8, 3, 3)
    lg.printf(math.floor(job.progress * 100) .. "%", x + 12, ty + 30, w - 24, "right")
    return
  end
  color(C[s[2]])
  lg.printf(T(s[1]), x + 12, ty, w - 20)
  if g.save then
    color(C.text)
    lg.print(g.save.name or T("tamer"), x + 12, ty + 28)
    color(C.mute)
    lg.printf(T("launch.playedfor", clock(g.save.time)), x + 12, ty + 28, w - 24, "right")
    if #g.saves > 1 then lg.print(T("launch.saves", #g.saves), x + 12, ty + 13) end
  elseif g.state == "ready" then
    color(C.mute)
    lg.print(T("launch.nosave"), x + 12, ty + 28)
  end
  button(T(s[3]), x + 10, y + h - 32, w - 20, 22, on, true)
end

function Title:drawBox()
  local b, W, H = self.box, View.w, View.h
  local w, small = math.min(b.large and 520 or 380, W - 40), App.fonts[b.large and "normal" or "small"]
  local lines = 0
  if b.text then
    local _, l = small:getWrap(b.text, w - 28)
    lines = #l
  end
  local text = 44 + lines * small:getHeight() + (lines > 0 and 10 or 0)
  local rows = math.max(1, math.min(#b.list.rows, 7, math.floor((H - 22 - text) / List.row())))
  local h = text + rows * List.row() + 10
  local x, y = math.floor((W - w) / 2), math.max(6, math.floor((H - h) / 2))
  lg.setColor(0, 0.02, 0.06, 0.7)
  lg.rectangle("fill", 0, 0, W, H)
  b.at = { x, y, w, h }
  color(C.card)
  lg.rectangle("fill", x, y, w, h, 7, 7)
  color(C.line)
  lg.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 7, 7)
  D.shade(x + 6, y, w - 12, 2, 0, C.orange, C.cyan, true)
  lg.setFont(App.fonts.big)
  color(C.text)
  lg.print(b.title, x + 14, y + 11)
  lg.setFont(small)
  color(b.large and C.text or C.mute)
  if b.text then lg.printf(b.text, x + 14, y + 40, w - 28) end
  b.list:draw(x + 14, y + h - rows * List.row() - 10, w - 28, rows * List.row())
end

-- What there is to say at the moment, and its colour: the work going on, or how the last one ended
function Title:message()
  local pack = not self.job and self.pack
  local text = self.work and self.work.label .. " ..."
    or pack and pack.label .. (" ... %d%%"):format(pack.progress * 100)
    or self.note
  return text, ((self.work or pack) and C.cyan or self.bad and C.red or C.green)
end

local function drawGround(W, H)
  color(C.bg)
  lg.rectangle("fill", 0, 0, W, H)
  color(C.cyan, 0.05)
  D.grid(W, H)
end

-- The strip above with the sign and the name in letters from gold to cyan
function Title:drawHead(W)
  lg.setColor(0.05, 0.12, 0.23, 0.95)
  lg.rectangle("fill", 0, 0, W, 42)
  color(C.line)
  lg.rectangle("fill", 0, 42, W, 1)
  color(C.orange, 0.25)
  hexagon("fill", 30, 21, 18)
  color(C.orange)
  hexagon("fill", 30, 21, 15)
  color(C.card)
  lg.rectangle("fill", 22, 15, 16, 11, 2, 2)
  color(C.cyan, 0.65 + 0.35 * math.cos(self.t * 2.6))
  lg.setLineWidth(1.5)
  lg.line(24, 23, 27, 19, 30, 21, 32, 18, 36, 23)
  lg.setLineWidth(1)
  lg.setFont(App.fonts.big)
  local name, x = "DIGITAL WORLD", 54
  for i = 1, #name do
    local k, c = (i - 1) / (#name - 1), name:sub(i, i)
    color(k < 0.55 and mix(C.gold, C.orange, k / 0.55) or mix(C.orange, C.cyan, (k - 0.55) / 0.45))
    lg.print(c, x, 4)
    x = x + App.fonts.big:getWidth(c) + 1
  end
end

-- The buttons in the strip, from x on
function Title:drawHeads(x, wide)
  for i, b in ipairs(self.heads) do
    local w = wide and b.wide or b.narrow
    self.spots[#self.spots + 1] = { x, 6, w, 30, row = 0, head = i }
    button(b.label(wide), x, 11, w, 20, self.row == 0 and self.head == i)
    x = x + w + 8
  end
end

-- The games beside each other, below them the buttons for files; both can be tapped. Games that do not fit look in at
-- the edge, the chosen one is always whole. zw: width of all of it
local NARROW = 138 -- a card is never narrower
function Title:drawGames(short, top, left, gap, zw)
  local count = #self.games
  local seen = Layout.clamp(math.floor((zw + gap) / (NARROW + gap)), 1, count)
  local cw = math.floor((zw - (seen - 1) * gap - (seen < count and gap + 14 or 0)) / seen)
  if self.row == 1 then self.first = Layout.clamp(self.first or 1, self.col - seen + 1, self.col) end
  local whole = count * (cw + gap) - gap
  local shift = math.min(((self.first or 1) - 1) * (cw + gap), whole - zw)
  if seen < count then View.scissor(left - 6, top - 6, zw + 12, 188) end
  for i = 1, count do
    local cx = left + (i - 1) * (cw + gap) - shift
    local from, to = math.max(cx, left), math.min(cx + cw, left + zw)
    if to > from then
      self.spots[#self.spots + 1] = { from, top, to - from, 176, row = 1, col = i, part = to - from < cw }
      self:drawCard(i, cx, top, cw, 176)
    end
  end
  View.scissor()
  local n = #self.buttons
  cw = math.floor((zw - (n - 1) * gap) / n)
  if not short then -- a field to drop files on
    lg.setColor(0.03, 0.08, 0.17, 0.7)
    lg.rectangle("fill", left, top + 190, zw, 64)
    color(C.line)
    dashed(left, top + 190, zw, 64)
    color(C.mute)
    lg.setFont(App.fonts.small)
    lg.printf(T(love._os == "Vita" and "launch.put" or "launch.drop"), left + 6, top + 195, zw - 12, "center")
  end
  local by, bh = top + (short and 188 or 224), short and 34 or 22
  for i, b in ipairs(self.buttons) do
    local bx, bw = left + (i - 1) * (cw + gap) + 6, cw - 12
    self.spots[#self.spots + 1] = { bx, by - 2, bw, bh + 2, row = 2, col = i }
    button(T(b.label), bx, by, bw, bh, self.row == 2 and self.col == i)
  end
end

function Title:draw()
  local W, H = View.w, View.h
  drawGround(W, H)
  self:drawHead(W)
  local text, tone = self:message()
  local short = H < 352 -- a phone: messages stand in the head, and there is nothing to drop
  local wide, hx = W >= 600, W - 6 -- where the buttons in the head begin
  for _, b in ipairs(self.heads) do
    hx = hx - 8 - (wide and b.wide or b.narrow)
  end
  local room = (self.slots and W or hx) - 62 -- for the line under the name
  lg.setFont(App.fonts.small)
  color(C.mute)
  if short and text and not self.slots then
    color(tone)
    lg.print((Layout.fit(text, room, App.fonts.small)), 54, 25)
  else
    local about, font = Layout.fit(T("launch.about"), room, App.fonts.small, App.fonts.tiny)
    lg.setFont(font)
    lg.print(about, 54, 25)
  end
  if self.slots then
    self.slots:draw(43, H - 43)
    if self.box then self:drawBox() end
    return lg.setColor(1, 1, 1)
  end
  self.spots = {}
  self:drawHeads(hx, wide)
  local top = short and 48 or 56 + math.floor((H - 360) * 0.4)
  local gap = 12
  local zw = math.min(250 * #self.games + gap * (#self.games - 1), W - 32)
  local left = math.floor((W - zw) / 2)
  self:drawGames(short, top, left, gap, zw)
  lg.setFont(App.fonts.small)
  if short then -- it stands in the head
  elseif text then
    color(tone)
    lg.printf(text, left, top + 262, zw, "center")
  elseif Input.hint("primary") then
    color(C.mute)
    lg.printf(Input.named(Input.hint("primary"), T("key.choose")), left, top + 274, zw, "center")
  end
  if self.box then self:drawBox() end
  lg.setColor(1, 1, 1)
end

return Title
