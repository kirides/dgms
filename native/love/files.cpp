// love.filesystem: the folder of the game, and the one it may write to. What is in the second counts first.
#include "love/api.h"
#include <SDL3/SDL.h>
#include <algorithm>
#include <cstdio>
#include <filesystem>
#include <set>
#include <sys/stat.h>
#ifdef __ANDROID__
#include <unistd.h>
#endif

namespace fs = std::filesystem;
namespace dgms::love {

std::string gameFolder, saveFolder;

namespace {
fs::path path(const std::string &s) { return fs::path(std::u8string(s.begin(), s.end())); }
std::string text(const fs::path &p)
{
	auto u = p.generic_u8string();
	return {u.begin(), u.end()};
}
// Names of the game stay inside of its folders
bool inside(const std::string &n)
{
	if (!n.empty() && (n[0] == '/' || n[0] == '\\')) return false;
	if (n.size() > 1 && n[1] == ':') return false;
	size_t at = 0;
	while (at <= n.size()) {
		size_t end = std::min(n.find_first_of("/\\", at), n.size());
		if (n.compare(at, end - at, "..") == 0) return false;
		at = end + 1;
	}
	return true;
}
bool find(const std::string &name, fs::path &out)
{
	if (!inside(name)) return false;
	std::error_code e;
	for (const std::string &f : {saveFolder, gameFolder}) {
		out = path(f + "/" + name);
		if (fs::exists(out, e)) return true;
	}
	return false;
}
FILE *open(const fs::path &p, const char *how)
{
#ifdef _WIN32
	std::wstring w(how, how + strlen(how));
	return _wfopen(p.c_str(), w.c_str());
#else
	return fopen(p.c_str(), how);
#endif
}
// What the file dialog of Android gives is no path but an address, content://..., which only SDL can open (through Java)
FILE *openAddress([[maybe_unused]] const std::string &name, [[maybe_unused]] const char *how)
{
#ifdef __ANDROID__
	SDL_IOStream *s = SDL_IOFromFile(name.c_str(), how);
	if (!s) return nullptr;
	SDL_PropertiesID p = SDL_GetIOProperties(s);
	auto *theirs = static_cast<FILE *>(SDL_GetPointerProperty(p, SDL_PROP_IOSTREAM_STDIO_FILE_POINTER, nullptr));
	int fd = theirs ? fileno(theirs) : int(SDL_GetNumberProperty(p, SDL_PROP_IOSTREAM_FILE_DESCRIPTOR_NUMBER, -1));
	fd = fd < 0 ? -1 : dup(fd); // SDL closes its own
	SDL_CloseIO(s);
	if (fd < 0) return nullptr;
	if (*how == 'w' && ftruncate(fd, 0)) {} // Android leaves the old end of a longer file; not every address can be cut
	FILE *f = fdopen(fd, how);
	if (!f) ::close(fd);
	return f;
#else
	return nullptr;
#endif
}
bool load(const fs::path &p, std::string &out)
{
	std::error_code e;
	if (fs::is_directory(p, e)) return false;
	FILE *f = open(p, "rb");
	if (!f) return false;
	auto n = fs::file_size(p, e);
	out.resize(e ? 0 : size_t(n));
	out.resize(fread(out.data(), 1, out.size(), f));
	fclose(f);
	return true;
}

struct File : Thing {
	std::string name;
	fs::path at;
	FILE *f = nullptr;
	bool outside = false;
	std::string mode = "c";
	const char *type() const override { return "File"; }
	~File() override { close(); }
	bool close()
	{
		bool was = f != nullptr;
		if (f) fclose(f);
		f = nullptr;
		mode = "c";
		return was;
	}
	bool open(const std::string &m)
	{
		close();
		if (outside && name.starts_with("content://")) f = openAddress(name, m == "r" ? "rb" : m == "a" ? "ab" : "wb");
		else if (m == "r") {
			if (!outside && !find(name, at)) return false;
			f = love::open(at, "rb");
		} else {
			if (!outside) {
				if (!inside(name)) return false;
				at = path(saveFolder + "/" + name);
				std::error_code e;
				fs::create_directories(path(saveFolder), e);
			}
			f = love::open(at, m == "a" ? "ab" : "wb");
		}
		if (f) mode = m;
		return f != nullptr;
	}
	size_t size()
	{
		if (f && mode != "r") fflush(f);
#ifndef _WIN32
		struct stat s;
		if (f) return fstat(fileno(f), &s) == 0 ? size_t(s.st_size) : 0; // an address has no other
#endif
		std::error_code e;
		fs::path p = at;
		if (!f && !outside && !find(name, p)) return 0;
		auto n = fs::file_size(p, e);
		return e ? 0 : size_t(n);
	}
};

int missing(lua_State *L, const std::string &name)
{
	lua_pushnil(L);
	lua_pushfstring(L, "Could not open file %s. Does not exist.", name.c_str());
	return 2;
}
int read(lua_State *L) // ["string" or "data",] name, bytes
{
	int at = 1;
	bool data = false;
	if (lua_type(L, 1) == LUA_TSTRING && lua_type(L, 2) == LUA_TSTRING) {
		data = str(L, 1) == "data";
		at = 2;
	}
	std::string name = str(L, at), out;
	if (!readFile(name, out)) return missing(L, name);
	if (lua_isnumber(L, at + 1)) out.resize(std::min(out.size(), size_t(lua_tonumber(L, at + 1))));
	double n = double(out.size());
	if (data) {
		Ref<FileData> d(new FileData);
		d->b.assign(out.begin(), out.end());
		d->name = name;
		push(L, d.get());
	} else
		push(L, out);
	lua_pushnumber(L, n);
	return 2;
}
int put(lua_State *L, bool append)
{
	std::string s = bytesOf(L, 2);
	if (!lua_isnoneornil(L, 3)) s.resize(std::min(s.size(), size_t(lua_tonumber(L, 3))));
	if (writeFile(str(L, 1), s, append)) {
		lua_pushboolean(L, 1);
		return 1;
	}
	lua_pushnil(L);
	lua_pushfstring(L, "Could not write to %s", lua_tostring(L, 1));
	return 2;
}
int write(lua_State *L) { return put(L, false); }
int append(lua_State *L) { return put(L, true); }
int getInfo(lua_State *L) // name, [type,] [table]
{
	fs::path p;
	if (!find(str(L, 1), p)) {
		lua_pushnil(L);
		return 1;
	}
	std::error_code e;
	const char *kind = fs::is_directory(p, e) ? "directory" : "file";
	if (lua_type(L, 2) == LUA_TSTRING && str(L, 2) != kind) {
		lua_pushnil(L);
		return 1;
	}
	int t = lua_istable(L, 2) ? 2 : lua_istable(L, 3) ? 3 : 0;
	if (t) lua_pushvalue(L, t);
	else lua_newtable(L);
	lua_pushstring(L, kind);
	lua_setfield(L, -2, "type");
	if (kind[0] == 'f') {
		lua_pushnumber(L, double(fs::file_size(p, e)));
		lua_setfield(L, -2, "size");
	}
#ifdef _WIN32
	struct _stat64 s;
	if (_wstat64(p.c_str(), &s) == 0) {
#else
	struct stat s;
	if (stat(p.c_str(), &s) == 0) {
#endif
		lua_pushnumber(L, double(s.st_mtime));
		lua_setfield(L, -2, "modtime");
	}
	lua_pushboolean(L, 0);
	lua_setfield(L, -2, "readonly");
	return 1;
}
int getDirectoryItems(lua_State *L)
{
	std::string name = str(L, 1);
	std::set<std::string> all;
	if (inside(name))
		for (const std::string &f : {saveFolder, gameFolder}) {
			std::error_code e;
			for (fs::directory_iterator i(path(f + "/" + name), e), end; !e && i != end; i.increment(e)) all.insert(text(i->path().filename()));
		}
	lua_createtable(L, int(all.size()), 0);
	int n = 0;
	for (const std::string &s : all) {
		push(L, s);
		lua_rawseti(L, -2, ++n);
	}
	return 1;
}
int remove(lua_State *L)
{
	std::string name = str(L, 1);
	std::error_code e;
	lua_pushboolean(L, inside(name) && !name.empty() && fs::remove(path(saveFolder + "/" + name), e));
	return 1;
}
int createDirectory(lua_State *L)
{
	std::string name = str(L, 1);
	std::error_code e;
	fs::path p = path(saveFolder + "/" + name);
	if (inside(name)) fs::create_directories(p, e);
	lua_pushboolean(L, inside(name) && fs::is_directory(p, e));
	return 1;
}
int load(lua_State *L)
{
	std::string name = str(L, 1), s;
	if (!readFile(name, s)) return missing(L, name);
	if (luaL_loadbuffer(L, s.data(), s.size(), ("@" + name).c_str())) {
		lua_pushnil(L);
		lua_insert(L, -2);
		return 2;
	}
	return 1;
}
int newFileData(lua_State *L) // name, or bytes and name
{
	Ref<FileData> d(new FileData);
	std::string s;
	if (lua_isnoneornil(L, 2)) {
		d->name = str(L, 1);
		if (!readFile(d->name, s)) return missing(L, d->name);
	} else {
		s = bytesOf(L, 1);
		d->name = str(L, 2);
	}
	d->b.assign(s.begin(), s.end());
	push(L, d.get());
	return 1;
}
int newFile(lua_State *L) // name, mode
{
	Ref<File> f(new File);
	f->name = str(L, 1);
	if (!lua_isnoneornil(L, 2) && !f->open(str(L, 2))) return missing(L, f->name);
	push(L, f.get());
	return 1;
}
int openNativeFile(lua_State *L)
{
	Ref<File> f(new File);
	f->name = str(L, 1);
	f->at = path(f->name);
	f->outside = true;
	if (!f->open(str(L, 2))) return missing(L, f->name);
	push(L, f.get());
	return 1;
}
int saveDirectory(lua_State *L) { return push(L, saveFolder), 1; }
int source(lua_State *L) { return push(L, gameFolder), 1; }
int workingDirectory(lua_State *L)
{
	std::error_code e;
	return push(L, text(fs::current_path(e))), 1;
}
int identity(lua_State *L) { return push(L, text(path(saveFolder).filename())), 1; }
int isFused(lua_State *L) { return lua_pushboolean(L, 0), 1; }
int nothing(lua_State *) { return 0; }
int realDirectory(lua_State *L)
{
	fs::path p;
	std::error_code e;
	std::string n = str(L, 1);
	if (!find(n, p)) lua_pushnil(L);
	else push(L, fs::exists(path(saveFolder + "/" + n), e) ? saveFolder : gameFolder);
	return 1;
}

File *file(lua_State *L) { return check<File>(L, 1, "File"); }
int fOpen(lua_State *L)
{
	if (file(L)->open(str(L, 2))) return lua_pushboolean(L, 1), 1;
	lua_pushboolean(L, 0);
	lua_pushfstring(L, "Could not open file %s", file(L)->name.c_str());
	return 2;
}
int fClose(lua_State *L) { return lua_pushboolean(L, file(L)->close()), 1; }
int fRead(lua_State *L)
{
	File *f = file(L);
	bool own = !f->f;
	if (own && !f->open("r")) return missing(L, f->name);
	std::string s;
	if (lua_type(L, 2) == LUA_TNUMBER) {
		s.resize(size_t(std::max(0.0, lua_tonumber(L, 2))));
		s.resize(fread(s.data(), 1, s.size(), f->f));
	} else { // to the end, also where nobody knows how long it is
		size_t have = 0, size = f->size(), at = size_t(std::max<long>(0, ftell(f->f)));
		s.resize((size > at ? size - at : 0) + 1);
		while (size_t n = fread(s.data() + have, 1, s.size() - have, f->f)) {
			have += n;
			if (have == s.size()) s.resize(have * 2 + 65536);
		}
		s.resize(have);
	}
	if (own) f->close();
	push(L, s);
	lua_pushnumber(L, double(s.size()));
	return 2;
}
int fWrite(lua_State *L)
{
	std::string s = bytesOf(L, 2);
	File *f = file(L);
	lua_pushboolean(L, f->f && fwrite(s.data(), 1, s.size(), f->f) == s.size());
	return 1;
}
int fSeek(lua_State *L)
{
	File *f = file(L);
#ifdef _WIN32
	lua_pushboolean(L, f->f && _fseeki64(f->f, int64_t(luaL_checknumber(L, 2)), SEEK_SET) == 0);
#else
	lua_pushboolean(L, f->f && fseeko(f->f, off_t(luaL_checknumber(L, 2)), SEEK_SET) == 0);
#endif
	return 1;
}
int fTell(lua_State *L) { return lua_pushnumber(L, file(L)->f ? double(ftell(file(L)->f)) : -1), 1; }
int fSize(lua_State *L) { return lua_pushnumber(L, double(file(L)->size())), 1; }
int fFlush(lua_State *L) { return lua_pushboolean(L, file(L)->f && fflush(file(L)->f) == 0), 1; }
int fIsOpen(lua_State *L) { return lua_pushboolean(L, file(L)->f != nullptr), 1; }
int fName(lua_State *L) { return push(L, file(L)->name), 1; }

int searcher(lua_State *L) // require()
{
	std::string name = str(L, 1), s, tried;
	std::replace(name.begin(), name.end(), '.', '/');
	for (const char *end : {".lua", "/init.lua"}) {
		std::string f = name + end;
		if (readFile(f, s)) {
			if (luaL_loadbuffer(L, s.data(), s.size(), ("@" + f).c_str())) fail("error loading module '%s' from file '%s':\n\t%s", lua_tostring(L, 1), f.c_str(), lua_tostring(L, -1));
			return 1;
		}
		tried += "\n\tno '" + f + "' in the folders of the game";
	}
	return push(L, tried), 1;
}
} // namespace

bool readFile(const std::string &name, std::string &out)
{
	fs::path p;
	return find(name, p) && load(p, out);
}
bool writeFile(const std::string &name, const std::string &bytes, bool append)
{
	if (!inside(name) || name.empty()) return false;
	std::error_code e;
	fs::create_directories(path(saveFolder), e);
	FILE *f = open(path(saveFolder + "/" + name), append ? "ab" : "wb");
	if (!f) return false;
	bool ok = fwrite(bytes.data(), 1, bytes.size(), f) == bytes.size();
	return fclose(f) == 0 && ok;
}

void openFiles(lua_State *L)
{
	static const luaL_Reg all[] = {{"read", safe<read>}, {"write", safe<write>}, {"append", safe<append>}, {"getInfo", safe<getInfo>}, {"getDirectoryItems", safe<getDirectoryItems>}, {"remove", safe<remove>}, {"createDirectory", safe<createDirectory>}, {"load", safe<love::load>}, {"newFileData", safe<newFileData>}, {"newFile", safe<newFile>}, {"openFile", safe<newFile>}, {"openNativeFile", safe<openNativeFile>}, {"getSaveDirectory", saveDirectory}, {"getSource", source}, {"getSourceBaseDirectory", source}, {"getWorkingDirectory", workingDirectory}, {"getIdentity", identity}, {"setIdentity", nothing}, {"isFused", isFused}, {"getRealDirectory", safe<realDirectory>}, {nullptr, nullptr}};
	part(L, "filesystem", all);
	static const luaL_Reg of[] = {{"open", safe<fOpen>}, {"close", fClose}, {"read", safe<fRead>}, {"write", safe<fWrite>}, {"seek", fSeek}, {"tell", fTell}, {"getSize", fSize}, {"flush", fFlush}, {"isOpen", fIsOpen}, {"getFilename", fName}, {nullptr, nullptr}};
	methods(L, "File", of);
	lua_getglobal(L, "package");
	lua_getfield(L, -1, "loaders");
	for (int i = int(lua_objlen(L, -1)); i >= 2; i--) {
		lua_rawgeti(L, -1, i);
		lua_rawseti(L, -2, i + 1);
	}
	lua_pushcfunction(L, safe<searcher>);
	lua_rawseti(L, -2, 2);
	lua_pop(L, 2);
}

} // namespace dgms::love
