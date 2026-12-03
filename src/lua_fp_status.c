#include "lua_fp_status.h"

#include <fenv.h>

#define LUA_MULTRET (-1)

int ln_lua_capture_fp_status(lua_State *L)
{
    luaL_checktype(L, 1, LUA_TFUNCTION);
    int nargs = lua_gettop(L) - 1;
    fenv_t original;
    if (feholdexcept(&original) != 0)
        return luaL_error(L, "cannot save the floating-point environment");

    int status = lua_pcall(L, nargs, LUA_MULTRET, 0);
    int exceptions = fetestexcept(FE_DIVBYZERO | FE_OVERFLOW | FE_UNDERFLOW | FE_INVALID);
    if (fesetenv(&original) != 0)
        return luaL_error(L, "cannot restore the floating-point environment");
    if (status != LUA_OK) return lua_error(L);

    int flags = ((exceptions & FE_DIVBYZERO) ? 1 : 0)
              | ((exceptions & FE_OVERFLOW) ? 2 : 0)
              | ((exceptions & FE_UNDERFLOW) ? 4 : 0)
              | ((exceptions & FE_INVALID) ? 8 : 0);
    lua_pushinteger(L, flags);
    lua_rotate(L, 1, 1);
    return lua_gettop(L);
}
