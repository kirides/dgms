// dgms                              the game in the folder one is in
// dgms --game-folder=FOLDER ...     another one; everything after it goes to the game
// dgms script.lua ...               only a script of Lua, without a window: the tests
//   --save-folder=FOLDER   where it writes. Else a folder of its own, never that of LÖVE
//   --gles                 OpenGL ES instead of OpenGL
//   --hidden               no window on the screen
//   --no-graphics          nothing is drawn, and no driver is needed: what the processor has to do for a picture
//   --no-libraries         without the parts in C++ that LÖVE can have, too: then the game loads everything at once
//   --counts=FILE          of a script: which functions in C++ it called, and how often
//   --lua-rules            the rules in Lua instead of those in C++, to compare both
#include "love/api.h"
#include "lua/store.h"
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#include <filesystem>

namespace dgms::love {
extern bool libraries;
void useRandom(lua_State *L);
void openLibraries(lua_State *L);
void closeAudio();
void closeWindow();
}
using namespace dgms;

static bool option(const char *a, const char *name, std::string &out)
{
	size_t n = strlen(name);
	if (strncmp(a, name, n)) return false;
	out = a + n;
	return true;
}
static std::string countFile;
static int report(lua_State *L)
{
	fprintf(stderr, "%s\n", lua_tostring(L, -1));
	return 1;
}
static void arguments(lua_State *L, const char *program, const std::vector<const char *> &all)
{
	lua_newtable(L);
	lua_pushstring(L, program);
	lua_rawseti(L, -2, 0);
	for (size_t i = 0; i < all.size(); i++) {
		lua_pushstring(L, all[i]);
		lua_rawseti(L, -2, int(i + 1));
	}
}

static int script(int argc, char **argv, int at, bool rules)
{
	lua_State *L = luaL_newstate();
	luaL_openlibs(L);
	openStore(L);
	if (rules) openParts(L);
	arguments(L, argv[at], std::vector<const char *>(argv + at + 1, argv + argc));
	lua_setglobal(L, "arg");
	lua_getglobal(L, "debug");
	lua_getfield(L, -1, "traceback");
	int code = luaL_loadfile(L, argv[at]) || lua_pcall(L, 0, 0, -2) ? report(L) : 0;
	if (!countFile.empty()) writeCounts(countFile.c_str());
	return code;
}

static int game(const char *program, const std::vector<const char *> &args, bool rules)
{
	lua_State *L = luaL_newstate();
	luaL_openlibs(L);
	openStore(L);
	if (rules) openParts(L);
	love::openLibraries(L);
	love::openAll(L, true);
	love::useRandom(L);
	arguments(L, program, args);
	lua_setglobal(L, "arg");
	lua_getglobal(L, "debug");
	lua_getfield(L, -1, "traceback");
	int trace = lua_gettop(L);
	int code = 1;
	if (luaL_loadbuffer(L, love::BOOT, strlen(love::BOOT), "=boot") || lua_pcall(L, 0, 1, trace)) report(L);
	else {
		lua_pushstring(L, "dgms");
		if (lua_pcall(L, 1, 2, trace)) report(L);
		else if (lua_type(L, -2) == LUA_TSTRING && !strcmp(lua_tostring(L, -2), "restart")) love::restart = true;
		else code = int(lua_tonumber(L, -2));
	}
	love::closeThreads();
	love::closeAudio();
	lua_gc(L, LUA_GCCOLLECT, 0);
	love::closeWindow();
	return code;
}

int main(int argc, char **argv)
{
	bool rules = true;
	int i = 1;
	std::string v;
	for (; i < argc; i++) {
		if (option(argv[i], "--game-folder=", love::gameFolder) || option(argv[i], "--save-folder=", love::saveFolder) || option(argv[i], "--counts=", countFile)) continue;
		if (!strcmp(argv[i], "--gles")) love::screen.es = true;
		else if (!strcmp(argv[i], "--no-graphics")) love::screen.none = love::screen.hidden = true;
		else if (!strcmp(argv[i], "--hidden")) love::screen.hidden = true;
		else if (!strcmp(argv[i], "--no-libraries")) love::libraries = false;
		else if (!strcmp(argv[i], "--lua-rules")) rules = false;
		else break;
	}
	if (i < argc && option(argv[i], "--", v) == false && strlen(argv[i]) > 4 && !strcmp(argv[i] + strlen(argv[i]) - 4, ".lua")) return script(argc, argv, i, rules);
	std::error_code e;
	auto whole = [&](std::string s) {
		auto u = std::filesystem::absolute(std::filesystem::path(std::u8string(s.begin(), s.end())), e).lexically_normal().generic_u8string();
		return std::string(u.begin(), u.end());
	};
	love::gameFolder = whole(love::gameFolder.empty() ? "." : love::gameFolder);
	if (love::saveFolder.empty()) {
		char *p = SDL_GetPrefPath("dgms-native", "dwds-engine");
		love::saveFolder = p ? p : "save";
		SDL_free(p);
	}
	love::saveFolder = whole(love::saveFolder);
	while (love::saveFolder.size() > 1 && love::saveFolder.back() == '/') love::saveFolder.pop_back();
	if (love::screen.none) SDL_SetHint(SDL_HINT_VIDEO_DRIVER, "dummy");
	if (!SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMEPAD)) {
		fprintf(stderr, "SDL: %s\n", SDL_GetError());
		return 1;
	}
	int code = game(argv[0], std::vector<const char *>(argv + i, argv + argc), rules);
	fflush(stdout);
	fflush(stderr);
	if (love::restart) { // a fresh program: threads and the state begin anew
		SDL_Quit();
		std::vector<const char *> again(argv, argv + argc);
		again.push_back(nullptr);
		return SDL_CreateProcess(again.data(), false) ? 0 : 1;
	}
	std::_Exit(code); // threads that never end do not hold it back
}
