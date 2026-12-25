-- The update channel: where new versions of the game come from. What the player types becomes the place of an
-- index.json (tools/release.py). Also part of the app that fetches the game, as loader/channel.lua (tools/release.py),
-- so nothing of the game or of LÖVE is needed here.
--   https://github.com/<owner>/<repository>   its releases. The index lies in the repository, on the branch BRANCH,
--                                             where the release workflow writes it (.github/workflows/release.yml)
--   https://github.com/.../blob/<branch>/x.json, .../tree/<branch>/folder     an index elsewhere in a repository
--   https://my.server/game, http://...        any web server: the folder with index.json, or the file itself
--   C:\folder, \\server\share, /folder, ~/folder, file://...     a folder on this device, or the file itself
local C = { DEFAULT = "https://github.com/kirides/dgms", BRANCH = "update-info" }
local RAW = "https://raw.githubusercontent.com/"

function C.trim(text)
  text = text:gsub("%c", ""):match("^%s*(.-)%s*$")
  return text:match('^"(.*)"$') or text -- Windows puts a path that is copied in quotes
end

local function unescape(text)
  return (text:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- The path in what was typed, or nil when it is none
local function path(text)
  local file = text:match("^[Ff][Ii][Ll][Ee]://(.*)$")
  if file then
    file = unescape(file)
    if file:match("^/%a:") then return file:sub(2) end -- file:///C:/folder
    if file:match("^/") then return file end
    return file ~= "" and "\\\\" .. file:gsub("/", "\\") or nil -- file://server/share
  end
  if text:match("^%a:[\\/]") or text:match("^\\\\[^\\]") or text:match("^/") then return text end
  if text:match("^%a%w+:/[^/]") then return text end -- ux0:/data, on the PS Vita
  if text:match("^~[\\/]") then
    local home = os.getenv("HOME") or os.getenv("USERPROFILE")
    return home and home .. text:sub(2)
  end
end

local function inFolder(folder, mark)
  if folder:match("%.[Jj][Ss][Oo][Nn]$") then return folder end
  return folder:gsub("[\\/]+$", "") .. mark .. "index.json"
end

local function github(url)
  local host, rest = url:match("^https?://([^/]+)/(.*)$")
  host = host and host:lower()
  if host ~= "github.com" and host ~= "www.github.com" then return nil end
  local owner, name, more = rest:gsub("[?#].*$", ""):match("^([%w_.-]+)/([%w_.-]+)/?(.*)$")
  if not owner then return nil end
  local repository = RAW .. owner .. "/" .. name:gsub("%.git$", "") .. "/"
  local inside = more:match("^blob/(.+)$") or more:match("^raw/(.+)$") or more:match("^tree/(.+)$")
  return inFolder(repository .. (inside or C.BRANCH), "/")
end

-- Where the index is: a path or an address with http:// or https://; nil when the text is neither.
function C.index(text)
  text = C.trim(text)
  if text == "" then return nil end
  local file = path(text)
  if file then return inFolder(file, file:find("\\", 1, true) and "\\" or "/") end
  if not text:match("^%a[%w+.-]*://") then text = "https://" .. text end
  local scheme, rest = text:match("^([Hh][Tt][Tt][Pp][Ss]?://)([^/%s]+[^%s]*)$")
  if not scheme then return nil end
  text = scheme:lower() .. rest
  return github(text) or inFolder(text, "/")
end

-- Is this place, an answer of C.index, on the device?
function C.isLocal(index) return not index:match("^https?://") end

return C
