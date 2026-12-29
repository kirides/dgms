-- Cross-save in the launcher (src/sync.lua): choosing the folder, the button that does it, and what came of it.
-- On the Vita the button first lets the engine fetch what Syncthing has, and afterwards hands over what is new here
-- (src/syncvita.lua). Everywhere else Syncthing itself looks after the folder.
local T = require("src.lang").text
local Log = require("src.log")
local Sync = require("src.sync")
local Folder = require("src.syncfolder")
local Vita = require("src.syncvita")
local Pick = require("src.ui.filepick")
local B = {}

local function clock(seconds) return ("%d:%02d"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60) end
local function games(title)
  local ids, names = {}, {}
  for i, g in ipairs(title.games) do
    ids[i], names[g.game.id] = g.game.id, g.game.title
  end
  return ids, names
end

local function set(title, path)
  local ok, why = Sync.set(path)
  B.open(title)
  title:say(ok and T(path and "sync.isset" or "sync.isoff") or T(why), not ok)
end

local function typed(title)
  local proposed = Folder.proposed()
  title:write({
    title = "sync.folder",
    text = Sync.folder() or proposed or "",
    default = proposed or "",
    save = Sync.set,
    saved = function(t) t:say(T("sync.isset")) end,
    asks = function(text) return T(text == "" and "sync.type" or "sync.uses", text) end,
    about = T("sync.about"),
  }, function() B.open(title) end)
end

-- Through the folders of the device, where the system has no dialog for that: the Vita. path: "" shows the drives;
-- from: the folder one comes back from
local function browse(title, path, from)
  local folders, strange = Folder.look(path)
  if not folders then
    browse(title, "")
    return title:say(T("sync.noentry", path), true)
  end
  strange = strange and path ~= Sync.folder()
  local rows, there, at = {}, false, nil
  local function row(label, right, act) rows[#rows + 1] = { label = label, right = right, act = act } end
  if not strange then row(T("sync.useit"), nil, function() set(title, path) end) end
  for _, name in ipairs(folders) do
    there = there or name:lower() == Folder.NAME
  end
  if path ~= "" and not there and path:match("[^/]+$"):lower() ~= Folder.NAME then
    row(T("sync.make", Folder.NAME), nil, function()
      local new = Folder.into(path, Folder.NAME)
      if Folder.make(new) then return set(title, new) end
      browse(title, path)
      title:say(T("sync.notmade"), true)
    end)
  end
  local around = Folder.around(path)
  if around then row(T("sync.up"), around ~= "" and around or nil, function() browse(title, around, path) end) end
  for _, name in ipairs(folders) do
    local into = Folder.into(path, name)
    row(name .. (path == "" and "" or "/"), nil, function() browse(title, into) end)
    if into == from or not at and not from then at = #rows end
  end
  local text = path == "" and T("sync.drives") or path .. (strange and "\n\n" .. T("sync.strange") or "")
  title:ask(T("sync.folder"), text, rows)
  rows[#rows].act = function() B.open(title) end -- cancel; the button for "back" goes up instead
  title.box.back = function()
    if not around then return B.open(title) end
    browse(title, around, path)
  end
  title.box.list.sel = at or 1
end

local function choose(title)
  local proposed = Folder.proposed()
  local rows, text = {}, T("sync.about")
  if proposed then
    text = text .. "\n\n" .. T("sync.proposed", proposed)
    rows[1] = { label = T("sync.useit"), act = function() set(title, proposed) end }
  elseif love.window.showFileDialog then
    rows[1] = {
      label = T("sync.choose"),
      act = function()
        local done = function(path, why)
          if path then return set(title, path) end
          typed(title) -- as on a Linux without the program that shows it
          title:say(tostring(why), true)
        end
        if not Pick.folder(T("sync.folder"), done) then typed(title) end
      end,
    }
  end
  if Folder.browses() then
    rows[#rows + 1] = {
      label = T("sync.choose"),
      act = function()
        local now = Sync.folder() or proposed
        browse(title, now and Folder.around(now) or "", now)
      end,
    }
  end
  rows[#rows + 1] = { label = T("sync.typeit"), act = function() typed(title) end }
  if Sync.folder() then rows[#rows + 1] = { label = T("sync.off"), act = function() set(title, nil) end } end
  title:ask(T("sync.title"), text, rows)
end

-- One question after the other; then the answers go to the others
local function settle(title, out, done)
  local c = table.remove(out.conflicts, 1)
  if not c then return done() end
  local _, names = games(title)
  local function row(data, theirs, from)
    local right, saved = clock(tonumber(data.time) or 0), tonumber(data.saved)
    if saved then right = right .. ", " .. os.date("%Y-%m-%d %H:%M", saved) end
    return {
      label = from,
      right = right,
      act = function()
        local slot = Sync.settle(c, theirs)
        if slot then
          out.settled = out.settled or {}
          table.insert(out.settled, { data = theirs and c.mine or c.theirs, game = c.game, slot = slot })
        else
          out.wrong = T("sync.notsettled")
        end
        settle(title, out, done)
      end,
    }
  end
  local text = T("sync.both", tostring(c.mine.name), names[c.game], c.slot)
  title:ask(T("sync.title"), text, { row(c.mine, false, T("sync.here")), row(c.theirs, true, c.p.from) })
  title.box.back = function() settle(title, out, done) end -- not now: it is asked again the next time
end

-- What has happened, as sentences
local function told(title, out)
  local _, names = games(title)
  local lines = {}
  local function add(id, list, name)
    for _, m in ipairs(list) do
      lines[#lines + 1] = T(id, name(m))
    end
  end
  local function slot(m) return tostring(m.data.name), names[m.game], m.slot end
  local function offer(p) return p.name, names[p.game], p.from end
  local waiting = {}
  for _, p in pairs(out.waiting) do
    waiting[#waiting + 1] = p
  end
  add("sync.taken", out.taken, slot)
  add("sync.added", out.added, slot)
  add("sync.kept", out.settled or {}, slot)
  add("sync.removed", out.removed, slot)
  add("sync.waiting", waiting, offer)
  add("sync.newer", out.newer, offer)
  if #lines == 0 then lines[1] = T(#out.devices > 0 and "sync.same" or "sync.alone") end
  if #out.devices > 0 then lines[#lines + 1] = "\n" .. T("sync.with", table.concat(out.devices, ", ")) end
  return table.concat(lines, "\n")
end

local function report(title, out, note)
  title:refresh()
  local rows = {}
  for _, p in ipairs(out.others) do
    rows[#rows + 1] = {
      label = T("sync.want", p.name),
      right = p.from,
      act = function()
        Sync.want(p.id)
        B.run(title)
      end,
    }
  end
  title:ask(T("sync.title"), told(title, out) .. (note and "\n\n" .. note or ""), rows)
  rows[#rows].label = T("sync.done")
  if out.wrong then title:say(out.wrong, true) end
end

-- The folder and the slots. done(out)
local function exchange(title, done)
  title:soon(T("sync.working"), function()
    title:letGo()
    local out, why = Sync.run((games(title)))
    if not out then return title:say(T(why), true) end
    settle(title, out, function()
      if not out.settled then return done(out) end
      local again, wrong = Sync.run((games(title))) -- the answers
      if not again then return title:say(T(wrong), true) end
      again.taken, again.added, again.removed = out.taken, out.added, out.removed
      again.settled = out.settled
      done(again)
    end)
  end)
end

function B.run(title)
  if not Vita.available() then
    return exchange(title, function(out) report(title, out) end)
  end
  Vita.fetch(title, function(wrong)
    if wrong then
      return title:ask(
        T("sync.title"),
        wrong,
        { { label = T("sync.device"), act = function() Vita.choose(title, B.open) end } }
      )
    end
    exchange(title, function(out)
      Vita.fetch(title, function(late) report(title, out, late) end)
    end)
  end)
end

function B.open(title)
  local folder = Sync.folder()
  if not folder then return choose(title) end
  local rows = {
    {
      label = T("sync.now"),
      act = function()
        Log.info("sync", "asked for")
        B.run(title)
      end,
    },
    { label = T("sync.other"), act = function() choose(title) end },
  }
  local text = T("sync.ready", folder)
  if Vita.available() then
    text = text .. "\n\n" .. Vita.about()
    table.insert(rows, 2, { label = T("sync.device"), act = function() Vita.choose(title, B.open) end })
  end
  title:ask(T("sync.title"), text, rows)
end

return B
