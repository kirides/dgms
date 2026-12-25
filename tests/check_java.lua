-- src/android.lua against a real Java machine with small stand-ins for the classes of Android, which note what they are
-- asked for. Needs a JDK: luajit tests/check_java.lua [libjvm.so] [android.jar]
-- With an android.jar of the SDK it also looks whether Android has every function with exactly these types.
package.path = "./?.lua;" .. package.path
local ffi = require("ffi")
local function sh(command)
  local p = io.popen(command .. " 2>/dev/null")
  local s = p:read("*a")
  p:close()
  return s
end
local jvm = arg[1] or sh('find -L /usr/lib/jvm "$JAVA_HOME" -name libjvm.so | head -1'):match("%S+")
if not jvm then
  print("skipped: no Java here")
  return
end
local dir = sh("mktemp -d"):match("%S+")

local SOURCES = {
  ["android/net/Uri"] = "public class Uri implements android.os.Parcelable { public String s; public Uri(String s){this.s=s;} public String toString(){return s;} }",
  ["android/os/Parcelable"] = "public interface Parcelable {}",
  ["android/content/ContentValues"] = "public class ContentValues { public java.util.TreeMap<String,String> m=new java.util.TreeMap<>(); public void put(String a,String b){m.put(a,b);} }",
  ["android/content/ClipData"] = 'public class ClipData { public String s; public static ClipData newRawUri(CharSequence l, android.net.Uri u){ClipData c=new ClipData(); c.s="clip:"+l+":"+u; return c;} }',
  ["android/provider/MediaStore"] = 'public class MediaStore { public static class Downloads { public static final android.net.Uri EXTERNAL_CONTENT_URI=new android.net.Uri("downloads"); } }',
  ["android/content/ContentResolver"] = [[public class ContentResolver {
    public android.net.Uri insert(android.net.Uri f, ContentValues v){
      if (v.m.get("_display_name").startsWith("full")) throw new IllegalStateException("the disk is full");
      if (v.m.get("_display_name").startsWith("null")) return null;
      Context.log.append("insert "+f+" "+v.m+"\n"); return new android.net.Uri("content://7"); }
    public java.io.OutputStream openOutputStream(android.net.Uri u) throws java.io.FileNotFoundException {
      return new java.io.ByteArrayOutputStream(){ public void close(){ int sum=0; for(byte b:toByteArray()) sum+=b&255;
        Context.log.append("wrote "+u+" "+size()+" "+sum+"\n"); } }; } }]],
  ["android/content/Context"] = [[public class Context { public static StringBuilder log=new StringBuilder();
    public ContentResolver getContentResolver(){return new ContentResolver();}
    public void startActivity(Intent i){ log.append("start "+i+"\n"); }
    public String told(){ String s=log.toString(); log.setLength(0); return s; } }]],
  ["android/content/Intent"] = [[public class Intent { String s; public Intent(String a){s=a;}
    public Intent setType(String t){s+=" type="+t;return this;}
    public Intent putExtra(String k, android.os.Parcelable p){s+=" "+k+"=P"+p;return this;}
    public Intent putExtra(String k, String p){s+=" "+k+"="+p;return this;}
    public void setClipData(ClipData c){s+=" "+c.s;} public Intent addFlags(int f){s+=" flags="+f;return this;}
    public static Intent createChooser(Intent i, CharSequence t){return new Intent("choose["+i.s+"]"+t);}
    public String toString(){return s;} }]],
}
local files = {}
for name, text in pairs(SOURCES) do
  os.execute(("mkdir -p '%s/%s'"):format(dir, name:match("^(.*)/")))
  local file = ("%s/%s.java"):format(dir, name)
  local f = assert(io.open(file, "w"))
  f:write("package " .. name:match("^(.*)/"):gsub("/", ".") .. ";\n" .. text)
  f:close()
  files[#files + 1] = "'" .. file .. "'"
end
assert(
  os.execute(
    ("javac -d '%s' %s 2>&1 | grep -v 'Picked up'; test -f '%s/android/content/Intent.class'"):format(
      dir,
      table.concat(files, " "),
      dir
    )
  ) == 0,
  "javac failed"
)

local A = require("src.android")
ffi.cdef([[
  typedef struct { char *text; void *extra; } check_option;
  typedef struct { int32_t version, count; check_option *options; uint8_t ignore; } check_args;
  int JNI_CreateJavaVM(void **vm, void **env, check_args *args);
]])
local opened = ffi.load(jvm)
local option = ffi.new("check_option[1]")
local path = "-Djava.class.path=" .. dir
option[0].text = ffi.cast("char *", path)
local args = ffi.new("check_args", { 0x00010008, 1, option, 0 })
local vm, env = ffi.new("void *[1]"), ffi.new("void *[1]")
assert(opened.JNI_CreateJavaVM(vm, env, args) == 0, "no Java machine")

A.use({ env = function() return env[0] end, activity = function() return A.activity end })
local J = ffi.cast("const dw_jni **", env[0])
local class = ffi.cast("dw_name", J[0].f[6])(J, "android/content/Context")
local make = ffi.cast("dw_find", J[0].f[33])(J, class, "<init>", "()V")
A.activity = ffi.cast("dw_call", J[0].f[30])(J, class, make, nil)
local tell = ffi.cast("dw_find", J[0].f[33])(J, class, "told", "()Ljava/lang/String;")
local function told()
  local s = ffi.cast("dw_call", J[0].f[36])(J, A.activity, tell, nil)
  return ffi.string(ffi.cast("dw_chars", J[0].f[169])(J, s, nil))
end

local data = {}
for i = 0, 99999 do
  data[#data + 1] = string.char(i % 256)
end
data = table.concat(data)
local sum = 0
for i = 1, #data do
  sum = sum + data:byte(i)
end
local wrote = ("insert downloads {_display_name=a.zip, mime_type=application/zip}\nwrote content://7 100000 %d\n"):format(
  sum
)
assert(A.download("a.zip", "application/zip", data))
assert(told() == wrote)
assert(A.share("a.zip", "application/zip", data))
local text = told()
assert(
  text
    == wrote
      .. "start choose[android.intent.action.SEND type=application/zip android.intent.extra.STREAM=Pcontent://7"
      .. " android.intent.extra.SUBJECT=a.zip clip:a.zip:content://7 flags=1]a.zip\n",
  text
)
-- what Java throws is told, and the next call works
local ok, why = A.download("full.zip", "application/zip", "x")
assert(not ok and why:find("the disk is full"), why)
ok, why = A.share("null.zip", "application/zip", "x")
assert(not ok and why == "Android gave no file", why)
for _ = 1, 3000 do -- nothing is kept: Android ends an app with more than some thousand references
  assert(A.share("a.zip", "application/zip", "x"))
end

if arg[2] then
  local asked = 0
  for _, w in ipairs({
    { "android.content.Context", "getContentResolver", "()Landroid/content/ContentResolver;" },
    { "android.content.Context", "startActivity", "(Landroid/content/Intent;)V" },
    { "android.content.ContentValues", '"<init>"', "()V" },
    { "android.content.ContentValues", "put", "(Ljava/lang/String;Ljava/lang/String;)V" },
    { "android.provider.MediaStore$Downloads", "EXTERNAL_CONTENT_URI", "Landroid/net/Uri;" },
    {
      "android.content.ContentResolver",
      "insert",
      "(Landroid/net/Uri;Landroid/content/ContentValues;)Landroid/net/Uri;",
    },
    { "android.content.ContentResolver", "openOutputStream", "(Landroid/net/Uri;)Ljava/io/OutputStream;" },
    { "android.content.Intent", "android.content.Intent", "(Ljava/lang/String;)V" },
    { "android.content.Intent", "setType", "(Ljava/lang/String;)Landroid/content/Intent;" },
    { "android.content.Intent", "putExtra", "(Ljava/lang/String;Landroid/os/Parcelable;)Landroid/content/Intent;" },
    { "android.content.Intent", "putExtra", "(Ljava/lang/String;Ljava/lang/String;)Landroid/content/Intent;" },
    { "android.content.Intent", "setClipData", "(Landroid/content/ClipData;)V" },
    { "android.content.Intent", "addFlags", "(I)Landroid/content/Intent;" },
    {
      "android.content.Intent",
      "createChooser",
      "(Landroid/content/Intent;Ljava/lang/CharSequence;)Landroid/content/Intent;",
    },
    {
      "android.content.ClipData",
      "newRawUri",
      "(Ljava/lang/CharSequence;Landroid/net/Uri;)Landroid/content/ClipData;",
    },
  }) do
    local list = sh(("javap -s -cp '%s' '%s'"):format(arg[2], w[1]))
    local name, found = w[2]:gsub('"<init>"', w[1]), false
    for head, form in list:gmatch("\n([^\n]*)\n%s*descriptor: (%S+)") do
      if form == w[3] and head:find(name, 1, true) then found = true end
    end
    assert(found, ("Android has no %s %s%s"):format(w[1], w[2], w[3]))
    asked = asked + 1
  end
  print(asked .. " functions are in Android as they are called")
end
os.execute(("rm -r '%s'"):format(dir))
print("ok")
