#ifndef LUARAY_LUA_MEMMAP_H
#define LUARAY_LUA_MEMMAP_H

#include "lua_array_api.h"

int ln_lua_memmap(lua_State *L);
int ln_lua_memmap_payload(lua_State *L);
int ln_lua_memmap_index(lua_State *L, const ln_array *array, const char *key);

#endif
