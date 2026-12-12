#ifndef LUARAY_LUA_BUFFERS_H
#define LUARAY_LUA_BUFFERS_H
#include "lua_compat.h"
int ln_lua_frombuffer(lua_State *L);
#include "ln_work_buffer.h"
int ln_lua_getbufsize(lua_State *L);
int ln_lua_setbufsize(lua_State *L);
ln_intp ln_lua_buffer_enter(lua_State *L);

static inline void ln_lua_buffer_leave(ln_intp previous)
{
    ln_work_buffer_size = previous;
}
#endif
