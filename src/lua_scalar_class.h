#ifndef LUARAY_LUA_SCALAR_CLASS_H
#define LUARAY_LUA_SCALAR_CLASS_H
#include "lua_compat.h"
void ln_lua_register_scalar_classes(lua_State *L, int module);
int ln_lua_issubdtype(lua_State *L);
int ln_lua_typename(lua_State *L);
#endif
