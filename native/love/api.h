// The functions the game's Lua calls, with the names and the behaviour of LÖVE 12, so that its screens and mods run as they are.
// Everything behind them is the engine's own: drawing goes through rhi/, the window, sound and buttons through SDL.
#pragma once
extern "C" {
#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"
}
#include "rhi/rhi.h"
#include <atomic>
#include <cstdint>
#include <cstring>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <vector>

namespace dgms::love {

struct Error : std::runtime_error {
	using runtime_error::runtime_error;
};
[[noreturn]] void fail(const char *format, ...);

// What Lua holds. The same thing is the same value there, however often it is handed over. Threads may share it
struct Thing {
	std::atomic<int> refs{0};
	virtual ~Thing() = default;
	virtual const char *type() const = 0;
	virtual bool is(const char *t) const { return !strcmp(t, type()) || !strcmp(t, "Object"); }
};
template <class T> struct Ref {
	T *p = nullptr;
	Ref() = default;
	Ref(T *t) : p(t) { if (p) p->refs++; }
	Ref(const Ref &o) : Ref(o.p) {}
	Ref(Ref &&o) noexcept : p(o.p) { o.p = nullptr; }
	Ref &operator=(Ref o) noexcept
	{
		std::swap(p, o.p);
		return *this;
	}
	~Ref() { if (p && --p->refs == 0) delete p; }
	T *operator->() const { return p; }
	T &operator*() const { return *p; }
	explicit operator bool() const { return p != nullptr; }
	T *get() const { return p; }
};

struct Data : Thing {
	virtual uint8_t *bytes() = 0;
	virtual size_t size() const = 0;
	bool is(const char *t) const override { return Thing::is(t) || !strcmp(t, "Data"); }
};
struct ByteData : Data {
	std::vector<uint8_t> b;
	const char *type() const override { return "ByteData"; }
	uint8_t *bytes() override { return b.data(); }
	size_t size() const override { return b.size(); }
};
struct FileData : ByteData {
	std::string name;
	const char *type() const override { return "FileData"; }
};
struct ImageData : ByteData {
	int w = 0, h = 0;
	rhi::Format format = rhi::Format::rgba8;
	const char *type() const override { return "ImageData"; }
};
struct CompressedData : Data {
	Ref<Data> from;
	int w = 0, h = 0, format = 0; // rhi::Format
	struct Level {
		size_t at, bytes;
		int w, h;
	};
	std::vector<Level> levels;
	const char *type() const override { return "CompressedImageData"; }
	uint8_t *bytes() override { return from->bytes(); }
	size_t size() const override { return from->size(); }
};
struct SoundData : ByteData {
	int rate = 44100, bits = 16, channels = 2;
	size_t samples() const { return b.size() / size_t(channels * bits / 8); }
	const char *type() const override { return "SoundData"; }
};

// ---- Lua
void push(lua_State *L, Thing *t); // nil for nullptr
Thing *thing(lua_State *L, int at); // nullptr: it is none
void methods(lua_State *L, const char *type, const luaL_Reg *list, const char *more = nullptr); // more: Lua that gets the table of methods
template <class T> T *to(lua_State *L, int at) { return dynamic_cast<T *>(thing(L, at)); }
template <class T> T *check(lua_State *L, int at, const char *what)
{
	T *t = to<T>(L, at);
	if (!t) luaL_error(L, "bad argument #%d (%s expected, got %s)", at, what, luaL_typename(L, at));
	return t;
}
// Errors of C++ become those of Lua
template <int (*F)(lua_State *)> int safe(lua_State *L)
{
	char text[1024];
	try {
		return F(L);
	} catch (const std::exception &e) {
		snprintf(text, sizeof text, "%s", e.what());
	}
	return luaL_error(L, "%s", text);
}
inline std::string str(lua_State *L, int at)
{
	size_t n;
	const char *s = luaL_checklstring(L, at, &n);
	return {s, n};
}
inline void push(lua_State *L, const std::string &s) { lua_pushlstring(L, s.data(), s.size()); }
inline std::string bytesOf(lua_State *L, int at) // a string or data
{
	if (Data *d = to<Data>(L, at)) return {reinterpret_cast<char *>(d->bytes()), d->size()};
	return str(L, at);
}
inline double number(lua_State *L, int at, double otherwise) { return luaL_optnumber(L, at, otherwise); }
inline int integer(lua_State *L, int at) { return int(luaL_checknumber(L, at)); }
void field(lua_State *L, const char *module, const char *name, lua_CFunction f); // love.<module>.<name> = f
void part(lua_State *L, const char *module, const luaL_Reg *list);

// ---- files
extern std::string gameFolder, saveFolder;
bool readFile(const std::string &name, std::string &out); // of the save folder, else of the game
bool writeFile(const std::string &name, const std::string &bytes, bool append);

// ---- pictures
Ref<ImageData> newPicture(int w, int h, rhi::Format f = rhi::Format::rgba8);
std::string png(ImageData &d);
void saveScreenshot(lua_State *L); // after the picture was drawn, before it is shown

// ---- the window
struct Screen {
	bool es = false, hidden = false, none = false; // none: nothing is drawn
	void *window = nullptr;
	int w = 0, h = 0; // px
	float scale = 1;
};
extern Screen screen;
void present();

void openData(lua_State *L);
void openFiles(lua_State *L);
void openImage(lua_State *L);
void openGraphics(lua_State *L);
void openFont(lua_State *L);
void openSystem(lua_State *L);
void openAudio(lua_State *L);
void openThread(lua_State *L);
void closeThreads();
void closeGraphics();
void openAll(lua_State *L, bool window); // window: that of the game; a thread has only what needs none
extern const char *const BOOT;
extern bool restart;

} // namespace dgms::love
