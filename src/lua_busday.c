#include "lua_busday.h"
#include "lua_array_api.h"
#include "ln_busday.h"

int ln_lua_busday_count(lua_State *L)
{
    const ln_array *a=ln_lua_test_array(L,1);
    const ln_array *b=ln_lua_test_array(L,2);
    const ln_array *weekmask=ln_lua_test_array(L,3);
    const ln_array *holidays=ln_lua_test_array(L,4);
    ln_error err={0};
    ln_array *count=ln_busday_count(a,b,weekmask,holidays,&err);
    if(!count)return ln_lua_fail(L,&err);
    return ln_lua_push_array(L,count);
}

int ln_lua_busday_offset(lua_State *L)
{
    const ln_array *dates=ln_lua_test_array(L,1);
    const ln_array *offsets=ln_lua_test_array(L,2);
    const ln_array *weekmask=ln_lua_test_array(L,3);
    const ln_array *holidays=ln_lua_test_array(L,4);
    lua_Integer roll=luaL_checkinteger(L,5);
    if(roll<LN_BUSDAY_RAISE || roll>LN_BUSDAY_MODIFIEDPRECEDING)
        return luaL_error(L,"invalid business day roll rule");
    ln_error err={0};
    ln_array *result=ln_busday_offset(dates,offsets,weekmask,holidays,(ln_busday_roll)roll,&err);
    if(!result)return ln_lua_fail(L,&err);
    return ln_lua_push_array(L,result);
}
