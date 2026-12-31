/* Included before everything else by the code that reads tables of Lua itself (love/, and the pictures and sound that LÖVE can use, too): a view
   of the state is an empty table to lua_rawgeti and those like it. With these it is what it stands for. Costs nothing for other tables. */
#pragma once
#ifdef __cplusplus
extern "C" {
#endif
#include "lauxlib.h"
#include "lua.h"
size_t dgms_objlen(lua_State *L, int at);
void dgms_rawgeti(lua_State *L, int at, int i);
int dgms_next(lua_State *L, int at);
#ifdef __cplusplus
}
#endif
#ifndef DGMS_VIEWS_HERE
#define lua_objlen dgms_objlen
#define lua_rawgeti dgms_rawgeti
#define lua_next dgms_next
#endif
