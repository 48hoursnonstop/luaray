#ifndef LUARAY_LUA_FLATITER_H
#define LUARAY_LUA_FLATITER_H
#include "lua_array_api.h"

int ln_lua_flatiter(lua_State *L);
int ln_lua_flat_property(lua_State *L);
int ln_lua_flat_assign(lua_State *L);
int ln_lua_iterable(lua_State *L);

/* Shared Lua conversion helpers. Any temporary arrays stay on the Lua stack. */
int ln_lua_flat_slice(lua_State *L, ln_intp size, ln_index *range);
int ln_lua_flat_scalar(lua_State *L, const ln_array *a, const ln_intp *coord);
ln_array *ln_lua_flat_operand(lua_State *L, int arg, const ln_dtype *dtype, ln_casting casting);
#endif
