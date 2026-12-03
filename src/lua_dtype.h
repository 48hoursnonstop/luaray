#ifndef LUARAY_LUA_DTYPE_H
#define LUARAY_LUA_DTYPE_H
#include "lua_compat.h"
int ln_lua_dtype_constructor(lua_State *L);
int ln_lua_datetime_data(lua_State *L);
void ln_lua_register_dtype_aliases(lua_State *L, int module);
#endif
