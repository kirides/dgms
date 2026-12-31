// dgms                              the game in the folder one is in
// dgms --game-folder=FOLDER ...     another one; everything after it goes to the game
// dgms script.lua ...               only a script of Lua, without a window: the tests
//   --save-folder=FOLDER   where it writes. Else a folder of its own, never that of LÖVE
//   --gles                 OpenGL ES instead of OpenGL
//   --hidden               no window on the screen
//   --no-graphics          nothing is drawn, and no driver is needed: what the processor has to do for a picture
//   --no-libraries         without the parts in C++ that LÖVE can have, too: then the game loads everything at once
//   --mute                 sound is made and played, but nobody hears it
//   --counts=FILE          of a script: which functions in C++ it called, and how often
// On Android there is no command. The game is in the app (android/apk.py), or for tests in game/ of the app's own folder on the storage. There are
// also save/, further words and NAME=VALUE for the environment in args.txt, one in a line, and what it says, in log.txt.
// On the PS Vita neither (vita/): the game is in game/ of the app, and args.txt, log.txt and save/ are in ux0:data/dgms-native.
//   --lua-rules            the rules in Lua instead of those in C++, to compare both
#include "love/api.h"
#include "lua/store.h"
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#include <filesystem>
#ifdef __ANDROID__
#include <jni.h>
#include <unistd.h>
#endif
#ifdef __vita__
#include "vita/vita.h"
#endif

namespace dgms::love {
extern bool libraries, mute;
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
#ifdef __vita__
	vita::openModules(L);
#endif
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

#ifdef __ANDROID__
// The game out of the app into its own folder, once for each version: files are read faster there than out of the APK. game.pack: for each file its
// name, a line; its size, a line; its bytes. The first line of it all says which version it is.
static std::string unpackGame()
{
	namespace fs = std::filesystem;
	const char *own = SDL_GetAndroidInternalStoragePath();
	SDL_IOStream *in = own ? SDL_IOFromFile("game.pack", "rb") : nullptr;
	if (!in) {
		fprintf(stderr, "no game in the app: %s\n", SDL_GetError());
		return "";
	}
	auto line = [&] {
		std::string s;
		for (char c; SDL_ReadIO(in, &c, 1) == 1 && c != '\n';) s += c;
		return s;
	};
	auto bytes = [](const std::string &name) {
		std::string s;
		size_t n = 0;
		if (void *p = SDL_LoadFile(name.c_str(), &n)) s.assign(static_cast<char *>(p), n), SDL_free(p);
		return s;
	};
	std::error_code e;
	std::string version = line(), to = std::string(own) + "/game", fresh = to + ".new", mark = std::string(own) + "/game.version";
	if (version.empty()) to.clear();
	else if (bytes(mark) != version || !fs::exists(to + "/main.lua", e)) {
		fs::remove(mark, e); // written last: a start that was cut off unpacks again
		fs::remove_all(fresh, e);
		bool ok = true;
		for (std::string name = line(); ok && !name.empty(); name = line()) {
			std::string data(size_t(strtoul(line().c_str(), nullptr, 10)), 0);
			fs::path at = fs::path(fresh) / name;
			fs::create_directories(at.parent_path(), e);
			ok = SDL_ReadIO(in, data.data(), data.size()) == data.size() && SDL_SaveFile(at.c_str(), data.data(), data.size());
		}
		if (ok) {
			fs::remove_all(to, e);
			fs::rename(fresh, to, e);
			ok = !e && SDL_SaveFile(mark.c_str(), version.data(), version.size());
		}
		if (!ok) {
			fprintf(stderr, "the game was not unpacked: %s\n", e ? e.message().c_str() : SDL_GetError());
			fs::remove_all(fresh, e);
		}
	}
	SDL_CloseIO(in);
	return to;
}
static std::vector<char *> androidWords()
{
	const char *p = SDL_GetAndroidExternalStoragePath();
	static std::vector<std::string> kept;
	if (!p) p = SDL_GetAndroidInternalStoragePath();
	std::string home = p ? p : ".";
	freopen((home + "/log.txt").c_str(), "w", stderr);
	dup2(fileno(stderr), fileno(stdout));
	std::error_code e;
	std::string game = home + "/game";
	if (!std::filesystem::exists(game + "/main.lua", e)) game = unpackGame();
	kept = {"dgms", "--gles", "--game-folder=" + game, "--save-folder=" + home + "/save"};
	if (FILE *f = fopen((home + "/args.txt").c_str(), "r")) {
		char line[1024];
		while (fgets(line, sizeof line, f)) {
			line[strcspn(line, "\r\n")] = 0;
			char *value = *line == '-' ? nullptr : strchr(line, '=');
			if (value) { // NAME=VALUE for the environment
				*value++ = 0;
				setenv(line, value, 1);
				SDL_SetHint(line, value);
			} else if (*line) kept.push_back(line);
		}
		fclose(f);
	}
	std::vector<char *> words;
	for (auto &s : kept) words.push_back(s.data());
	return words;
}
// The system opens the app once more, and gives it a new process as this one ends
static bool openAnew()
{
	JNIEnv *j = static_cast<JNIEnv *>(SDL_GetAndroidJNIEnv());
	jobject app = static_cast<jobject>(SDL_GetAndroidActivity());
	if (!j || !app) return false;
	jclass c = j->GetObjectClass(app);
	auto call = [&](jobject of, const char *name, const char *as, auto... with) -> jobject {
		return of ? j->CallObjectMethod(of, j->GetMethodID(j->GetObjectClass(of), name, as), with...) : nullptr;
	};
	jobject packages = call(app, "getPackageManager", "()Landroid/content/pm/PackageManager;");
	jobject intent = call(packages, "getLaunchIntentForPackage", "(Ljava/lang/String;)Landroid/content/Intent;", call(app, "getPackageName", "()Ljava/lang/String;"));
	call(intent, "addFlags", "(I)Landroid/content/Intent;", jint(0x10008000)); // NEW_TASK, CLEAR_TASK
	if (intent) j->CallVoidMethod(app, j->GetMethodID(c, "startActivity", "(Landroid/content/Intent;)V"), intent);
	bool failed = !intent || j->ExceptionCheck();
	j->ExceptionClear();
	return !failed;
}
#endif

int main(int argc, char **argv)
{
#ifdef __ANDROID__
	auto words = androidWords();
	argc = int(words.size());
	argv = words.data();
#elif defined(__vita__)
	auto words = vita::words();
	argc = int(words.size());
	argv = words.data();
#endif
	bool rules = true;
	int i = 1;
	std::string v;
	for (; i < argc; i++) {
		if (option(argv[i], "--game-folder=", love::gameFolder) || option(argv[i], "--save-folder=", love::saveFolder) || option(argv[i], "--counts=", countFile)) continue;
		if (!strcmp(argv[i], "--gles")) love::screen.es = true;
		else if (!strcmp(argv[i], "--no-graphics")) love::screen.none = love::screen.hidden = true;
		else if (!strcmp(argv[i], "--hidden")) love::screen.hidden = true;
		else if (!strcmp(argv[i], "--no-libraries")) love::libraries = false;
		else if (!strcmp(argv[i], "--mute")) love::mute = true;
		else if (!strcmp(argv[i], "--lua-rules")) rules = false;
		else break;
	}
	if (i < argc && option(argv[i], "--", v) == false && strlen(argv[i]) > 4 && !strcmp(argv[i] + strlen(argv[i]) - 4, ".lua")) return script(argc, argv, i, rules);
	std::error_code e;
	auto whole = [&](std::string s) {
#ifdef __vita__
		return s; // ux0:data/... is whole, which std::filesystem does not know
#endif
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
#ifdef __ANDROID__
	if (love::restart) openAnew();
	std::_Exit(code);
#elif defined(__vita__)
	vita::end(love::restart);
#endif
	if (love::restart) { // a fresh program: threads and the state begin anew
		SDL_Quit();
		std::vector<const char *> again(argv, argv + argc);
		again.push_back(nullptr);
		return SDL_CreateProcess(again.data(), false) ? 0 : 1;
	}
	std::_Exit(code); // threads that never end do not hold it back
}
