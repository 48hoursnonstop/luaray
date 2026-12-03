#ifndef LUARAY_LUA_RAW_FILE_H
#define LUARAY_LUA_RAW_FILE_H
#include "lua_compat.h"
#include <stdio.h>
FILE *ln_lua_test_file(lua_State *L, int index);
int ln_lua_fromfile(lua_State *L);
int ln_lua_array_tofile(lua_State *L);
#endif
