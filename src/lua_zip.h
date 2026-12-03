#ifndef LUARAY_LUA_ZIP_H
#define LUARAY_LUA_ZIP_H
#include "lua_compat.h"
int ln_lua_zip_crc32(lua_State *L);
int ln_lua_zip_deflate(lua_State *L);
int ln_lua_zip_inflate(lua_State *L);
#endif
