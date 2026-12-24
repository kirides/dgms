-- Reads JSON. decode(text) returns the value, or nil and why not. null becomes nil.
local J = {}
local ESCAPE = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }

local function utf8(n)
  if n < 0x80 then return string.char(n) end
  if n < 0x800 then return string.char(0xC0 + math.floor(n / 64), 0x80 + n % 64) end
  if n < 0x10000 then return string.char(0xE0 + math.floor(n / 4096), 0x80 + math.floor(n / 64) % 64, 0x80 + n % 64) end
  return string.char(
    0xF0 + math.floor(n / 262144),
    0x80 + math.floor(n / 4096) % 64,
    0x80 + math.floor(n / 64) % 64,
    0x80 + n % 64
  )
end

local value
local function skip(s, at) return s:find("[^ \t\r\n]", at) or #s + 1 end

local function text(s, at) -- at: behind the opening quote
  local out = {}
  while true do
    local stop = s:find('["\\]', at) or error("a text without an end", 0)
    out[#out + 1] = s:sub(at, stop - 1)
    if s:sub(stop, stop) == '"' then return table.concat(out), stop + 1 end
    local c = s:sub(stop + 1, stop + 1)
    at = stop + 2
    if c == "u" then
      local n = tonumber(s:sub(at, at + 3), 16) or error("a wrong \\u", 0)
      at = at + 4
      local low = n >= 0xD800 and n < 0xDC00 and tonumber(s:match("^\\u(%x%x%x%x)", at) or "", 16)
      if low then
        n, at = 0x10000 + (n - 0xD800) * 1024 + low - 0xDC00, at + 6
      end
      out[#out + 1] = utf8(n)
    else
      out[#out + 1] = ESCAPE[c] or error("a wrong \\" .. c, 0)
    end
  end
end

local function several(s, at, close, one)
  at = skip(s, at)
  if s:sub(at, at) == close then return at + 1 end
  while true do
    at = skip(s, one(at))
    local c = s:sub(at, at)
    if c == close then return at + 1 end
    if c ~= "," then error("',' or '" .. close .. "' expected at " .. at, 0) end
    at = skip(s, at + 1)
  end
end

function value(s, at)
  at = skip(s, at)
  local c, out = s:sub(at, at), nil
  if c == "{" then
    out = {}
    return out,
      several(s, at + 1, "}", function(p)
        if s:sub(p, p) ~= '"' then error("a name expected at " .. p, 0) end
        local key
        key, p = text(s, p + 1)
        p = skip(s, p)
        if s:sub(p, p) ~= ":" then error("':' expected at " .. p, 0) end
        out[key], p = value(s, p + 1)
        return p
      end)
  elseif c == "[" then
    out = {}
    local n = 0
    return out,
      several(s, at + 1, "]", function(p)
        n = n + 1
        out[n], p = value(s, p)
        return p
      end)
  elseif c == '"' then
    return text(s, at + 1)
  end
  local number = s:match("^-?%d[%d%.eE+-]*", at)
  if number then return tonumber(number) or error("a wrong number at " .. at, 0), at + #number end
  for word, v in pairs({ ["true"] = true, ["false"] = false }) do
    if s:sub(at, at + #word - 1) == word then return v, at + #word end
  end
  if s:sub(at, at + 3) == "null" then return nil, at + 4 end
  error("something unknown at " .. at, 0)
end

function J.decode(s)
  local ok, out, at = pcall(value, s, 1)
  if not ok then return nil, out end
  if skip(s, at) <= #s then return nil, "more behind the end" end
  return out
end

return J
