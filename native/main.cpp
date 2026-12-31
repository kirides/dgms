#include "lua/store.h"
using namespace dgms;
int main(int argc, char **argv)
{
	lua_State *L = luaL_newstate();
	luaL_openlibs(L);
	openStore(L);
	openParts(L);
	lua_newtable(L);
	for (int i = 1; i < argc; i++) {
		lua_pushstring(L, argv[i]);
		lua_rawseti(L, -2, i - 1);
	}
	lua_setglobal(L, "arg");
	lua_getglobal(L, "debug");
	lua_getfield(L, -1, "traceback");
	if (luaL_loadfile(L, argv[1]) || lua_pcall(L, 0, 0, -2)) {
		fprintf(stderr, "%s\n", lua_tostring(L, -1));
		return 1;
	}
	return 0;
}
