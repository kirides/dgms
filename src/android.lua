-- What LÖVE has no function for on Android: a file in the Downloads folder, and the "Share" sheet of the system. It
-- calls Java the way C does (JNI), with the FFI of LuaJIT, so the app needs no change for it. Everywhere else, on an
-- Android older than 10 and where the FFI is missing, A.available() is false and the usual dialogs are used.
local A = {}

-- Places in the table of functions of JNI; they are part of its specification.
local FIND_CLASS, OCCURRED, CLEAR, PUSH, POP = 6, 15, 17, 19, 20
local NEW_OBJECT, METHOD, CALL_OBJECT, CALL_VOID = 30, 33, 36, 63
local STATIC_METHOD, CALL_STATIC_OBJECT, STATIC_FIELD, GET_STATIC_OBJECT = 113, 116, 144, 145
local STRING, CHARS, RELEASE_CHARS, ITEM, BYTES, SET_BYTES = 167, 169, 170, 173, 176, 208

local OLDEST = 29 -- Android 10: Downloads without asking for a permission
local READ = 1 -- Intent.FLAG_GRANT_READ_URI_PERMISSION

local ffi, sdl

local TYPES = [[
typedef union { uint8_t z; int32_t i; int64_t j; double d; void *l; } dw_jvalue;
typedef struct { void *f[240]; } dw_jni;
typedef void *(*dw_name)(const dw_jni **, const char *);
typedef void *(*dw_get)(const dw_jni **);
typedef void (*dw_do)(const dw_jni **);
typedef int32_t (*dw_push)(const dw_jni **, int32_t);
typedef void *(*dw_pop)(const dw_jni **, void *);
typedef void *(*dw_find)(const dw_jni **, void *, const char *, const char *);
typedef void *(*dw_call)(const dw_jni **, void *, void *, const dw_jvalue *);
typedef void (*dw_void)(const dw_jni **, void *, void *, const dw_jvalue *);
typedef void *(*dw_field)(const dw_jni **, void *, void *);
typedef const char *(*dw_chars)(const dw_jni **, void *, uint8_t *);
typedef void (*dw_release)(const dw_jni **, void *, const char *);
typedef void *(*dw_item)(const dw_jni **, void *, int32_t);
typedef void *(*dw_bytes)(const dw_jni **, int32_t);
typedef void (*dw_set)(const dw_jni **, void *, int32_t, int32_t, const char *);
]]

local function load()
  if sdl ~= nil then return sdl end
  sdl = false
  if love == nil or love._os ~= "Android" then return false end
  local ok, why = pcall(function()
    ffi = require("ffi")
    ffi.cdef(TYPES)
    ffi.cdef([[
      void *SDL_GetAndroidJNIEnv(void);
      void *SDL_GetAndroidActivity(void);
      int SDL_GetAndroidSDKVersion(void);
    ]])
    local lib = ffi.load("SDL3")
    if lib.SDL_GetAndroidSDKVersion() < OLDEST then return end
    sdl = {
      env = function() return lib.SDL_GetAndroidJNIEnv() end,
      activity = function() return lib.SDL_GetAndroidActivity() end,
    }
  end)
  if not ok then require("src.log").warn("android", "no way to Java: %s", tostring(why)) end
  return sdl
end

-- For tests: another way to a Java machine and an activity
function A.use(other)
  ffi, sdl = require("ffi"), other
  ffi.cdef(TYPES)
end

function A.available() return load() and true or false end

-- Java ------------------------------------------------------------------------

local Java = {}
Java.__index = Java

function Java:f(place, kind) return ffi.cast(kind, self.env[0].f[place]) end

-- After every call: what Java throws becomes an error here. No other call may be made before it is cleared.
function Java:check(result)
  local thrown = self:f(OCCURRED, "dw_get")(self.env)
  if thrown == nil then return result end
  self:f(CLEAR, "dw_do")(self.env)
  local text = "Java error"
  local class = self:f(FIND_CLASS, "dw_name")(self.env, "java/lang/Object")
  local method = self:f(METHOD, "dw_find")(self.env, class, "toString", "()Ljava/lang/String;")
  local s = self:f(CALL_OBJECT, "dw_call")(self.env, thrown, method, nil)
  local again = self:f(OCCURRED, "dw_get")(self.env)
  if again ~= nil then
    self:f(CLEAR, "dw_do")(self.env)
  elseif s ~= nil then
    local chars = self:f(CHARS, "dw_chars")(self.env, s, nil)
    if chars ~= nil then
      text = ffi.string(chars)
      self:f(RELEASE_CHARS, "dw_release")(self.env, s, chars)
    end
  end
  error(text, 0)
end

function Java:class(name) return self:check(self:f(FIND_CLASS, "dw_name")(self.env, name)) end
-- Only for texts of letters, numbers and the like: Java wants a form of UTF-8 of its own for the rest of Unicode
function Java:string(text) return self:check(self:f(STRING, "dw_name")(self.env, text)) end

-- Objects and whole numbers
local function values(...)
  local n = select("#", ...)
  local out = ffi.new("dw_jvalue[?]", math.max(1, n))
  for i = 1, n do
    local v = select(i, ...)
    if type(v) == "number" then
      out[i - 1].i = v
    else
      out[i - 1].l = v
    end
  end
  return out
end

-- form: how Java writes the types, "(I)V"
function Java:call(object, class, name, form, ...)
  local method = self:check(self:f(METHOD, "dw_find")(self.env, self:class(class), name, form))
  local args = values(...)
  if name == "<init>" then
    return self:check(self:f(NEW_OBJECT, "dw_call")(self.env, self:class(class), method, args))
  end
  if form:match("%)V$") then
    self:f(CALL_VOID, "dw_void")(self.env, object, method, args)
    return self:check()
  end
  return self:check(self:f(CALL_OBJECT, "dw_call")(self.env, object, method, args))
end

function Java:new(class, form, ...) return self:call(nil, class, "<init>", form, ...) end

function Java:static(class, name, form, ...)
  local c = self:class(class)
  local method = self:check(self:f(STATIC_METHOD, "dw_find")(self.env, c, name, form))
  return self:check(self:f(CALL_STATIC_OBJECT, "dw_call")(self.env, c, method, values(...)))
end

function Java:constant(class, name, form)
  local c = self:class(class)
  local field = self:check(self:f(STATIC_FIELD, "dw_find")(self.env, c, name, form))
  return self:check(self:f(GET_STATIC_OBJECT, "dw_field")(self.env, c, field))
end

function Java:bytes(data)
  local array = self:check(self:f(BYTES, "dw_bytes")(self.env, #data))
  self:f(SET_BYTES, "dw_set")(self.env, array, 0, #data, data)
  return self:check(array)
end

-- Runs act(java, activity). Everything Java gave out meanwhile is let go of at the end. Returns true, or nil and why
-- not.
local function with(act)
  if not load() then return nil, "not on this device" end
  local env = ffi.cast("const dw_jni **", sdl.env())
  if env == nil then return nil, "no Java" end
  local java = setmetatable({ env = env }, Java)
  if java:f(PUSH, "dw_push")(env, 64) ~= 0 then
    java:f(CLEAR, "dw_do")(env)
    return nil, "no memory"
  end
  local ok, why = pcall(act, java, sdl.activity())
  java:f(POP, "dw_pop")(env, nil)
  if ok then return true end
  return nil, tostring(why)
end

-- What it does -----------------------------------------------------------------

-- A new file in Downloads; Android finds another name when there is one already. Returns its address.
local function download(java, activity, name, kind, data)
  local resolver =
    java:call(activity, "android/content/Context", "getContentResolver", "()Landroid/content/ContentResolver;")
  local about = java:new("android/content/ContentValues", "()V")
  local put = "(Ljava/lang/String;Ljava/lang/String;)V"
  java:call(about, "android/content/ContentValues", "put", put, java:string("_display_name"), java:string(name))
  java:call(about, "android/content/ContentValues", "put", put, java:string("mime_type"), java:string(kind))
  local folder = java:constant("android/provider/MediaStore$Downloads", "EXTERNAL_CONTENT_URI", "Landroid/net/Uri;")
  local insert = "(Landroid/net/Uri;Landroid/content/ContentValues;)Landroid/net/Uri;"
  local uri = java:call(resolver, "android/content/ContentResolver", "insert", insert, folder, about)
  if uri == nil then error("Android gave no file", 0) end
  local open = "(Landroid/net/Uri;)Ljava/io/OutputStream;"
  local out = java:call(resolver, "android/content/ContentResolver", "openOutputStream", open, uri)
  if out == nil then error("Android did not open the file", 0) end
  java:call(out, "java/io/OutputStream", "write", "([B)V", java:bytes(data))
  java:call(out, "java/io/OutputStream", "close", "()V")
  return uri
end

-- kind: as in "application/zip"
function A.download(name, kind, data)
  return with(function(java, activity) download(java, activity, name, kind, data) end)
end

-- The file goes to Downloads, and Android asks which app gets it.
function A.share(name, kind, data)
  return with(function(java, activity)
    local uri = download(java, activity, name, kind, data)
    local Intent, String = "android/content/Intent", "Ljava/lang/String;"
    local intent = java:new(Intent, "(" .. String .. ")V", java:string("android.intent.action.SEND"))
    local back = ")Landroid/content/Intent;"
    java:call(intent, Intent, "setType", "(" .. String .. back, java:string(kind))
    local stream, subject = java:string("android.intent.extra.STREAM"), java:string("android.intent.extra.SUBJECT")
    java:call(intent, Intent, "putExtra", "(" .. String .. "Landroid/os/Parcelable;" .. back, stream, uri)
    java:call(intent, Intent, "putExtra", "(" .. String .. String .. back, subject, java:string(name))
    -- without this the app that is chosen may not read the file
    local clip = java:static(
      "android/content/ClipData",
      "newRawUri",
      "(Ljava/lang/CharSequence;Landroid/net/Uri;)Landroid/content/ClipData;",
      java:string(name),
      uri
    )
    java:call(intent, Intent, "setClipData", "(Landroid/content/ClipData;)V", clip)
    java:call(intent, Intent, "addFlags", "(I" .. back, READ)
    local form = "(Landroid/content/Intent;Ljava/lang/CharSequence;" .. back
    local chooser = java:static(Intent, "createChooser", form, intent, java:string(name))
    java:call(activity, "android/content/Context", "startActivity", "(Landroid/content/Intent;)V", chooser)
  end)
end

-- The folder in Android/media that belongs to this app and that others may use as well, such as Syncthing. Android makes
-- it. Returns its path, or nil and why not.
function A.mediaFolder()
  local path
  local ok, why = with(function(java, activity)
    local all = java:call(activity, "android/content/Context", "getExternalMediaDirs", "()[Ljava/io/File;")
    local first = all ~= nil and java:check(java:f(ITEM, "dw_item")(java.env, all, 0)) or nil
    if first == nil then error("Android gave no folder", 0) end
    local s = java:call(first, "java/io/File", "getAbsolutePath", "()Ljava/lang/String;")
    local chars = java:f(CHARS, "dw_chars")(java.env, s, nil)
    if chars == nil then error("no memory", 0) end
    path = ffi.string(chars)
    java:f(RELEASE_CHARS, "dw_release")(java.env, s, chars)
  end)
  if not ok then return nil, why end
  return path
end

return A
