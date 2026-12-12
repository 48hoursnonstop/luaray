#include "lua_buffers.h"
#include "lua_array_api.h"
#include <stdlib.h>
#include <string.h>

/* Lua strings never move and are immutable. Keep a registry reference until
 * the final native view is freed. Use the main state: a creating coroutine may
 * be collected before the escaped array. Native arrays must die by lua_close. */
typedef struct {lua_State *main;int reference;} string_owner;
static void release_string(void *data,void *context)
{
    (void)data;string_owner *owner=context;
    luaL_unref(owner->main,LUA_REGISTRYINDEX,owner->reference);free(owner);
}
static ln_intp integer_option(lua_State *L,int index,ln_intp default_value)
{
    if(lua_type(L,index)==LUA_TNIL||lua_type(L,index)==LUA_TNONE)return default_value;
    if(!lua_isinteger(L,index))luaL_error(L,"buffer count and offset must be Lua integers");
    lua_Integer n=lua_tointegerx(L,index,NULL);
    if(n<INTPTR_MIN||n>INTPTR_MAX)luaL_error(L,"buffer count or offset is outside native index range");
    return (ln_intp)n;
}
static ln_array *from_string(lua_State *L,int index,const ln_dtype *dtype,ln_intp count,ln_intp offset,ln_error *error)
{
    index=lua_absindex(L,index);
    size_t length;const char *data=lua_tolstring(L,index,&length);
    string_owner *owner=malloc(sizeof(*owner));
    if(!owner){luaL_error(L,"out of memory");return NULL;}
    lua_rawgeti(L,LUA_REGISTRYINDEX,LUA_RIDX_MAINTHREAD);
    owner->main=lua_tothread(L,-1);lua_pop(L,1);
    lua_pushvalue(L,index);owner->reference=luaL_ref(L,LUA_REGISTRYINDEX);
    ln_array *result=ln_array_from_buffer((void*)data,length,dtype,count,offset,0,release_string,owner,error);
    if(!result){release_string((void*)data,owner);return NULL;}
    return result;
}
ln_array *ln_lua_buffer_storage(lua_State *L,int index)
{
    ln_array *a=ln_lua_test_array(L,index);if(a)return a;
    if(lua_type(L,index)!=LUA_TSTRING){luaL_error(L,"buffer must be a binary Lua string or ndarray");return NULL;}
    ln_error error={0};a=from_string(L,index,ln_dtype_by_num(LN_UBYTE),-1,0,&error);
    if(!a){ln_lua_fail(L,&error);return NULL;}
    ln_lua_push_array(L,a);return a;
}
int ln_lua_frombuffer(lua_State *L)
{
    int argc=lua_gettop(L);
    if(argc<1||argc>4)return luaL_error(L,"frombuffer expects storage, optional dtype, count and byte offset");
    const ln_dtype *dtype=ln_dtype_by_num(LN_DOUBLE);
    if(argc>=2&&lua_type(L,2)!=LUA_TNIL){
        dtype=ln_lua_check_dtype(L,2);
    }
    ln_intp count=integer_option(L,3,-1),offset=integer_option(L,4,0);ln_error error={0};
    ln_array *source=ln_lua_test_array(L,1),*result;
    if(source){
        result=ln_array_from_array_buffer(source,dtype,count,offset,&error);
        return result?ln_lua_push_array(L,result):ln_lua_fail(L,&error);
    }
    if(lua_type(L,1)!=LUA_TSTRING)return luaL_error(L,"buffer storage must be a binary Lua string or C-contiguous ndarray");
    result=from_string(L,1,dtype,count,offset,&error);
    return result?ln_lua_push_array(L,result):ln_lua_fail(L,&error);
}

/* A weak registry map separates coroutines without retaining dead ones.
 * Read-only operations on a fresh state do not allocate the map. */
static const char buffer_key;

static ln_intp current_size(lua_State *L)
{
    ln_intp size = LN_DEFAULT_BUFFER_SIZE;
    if (lua_rawgetp(L, LUA_REGISTRYINDEX, &buffer_key) == LUA_TTABLE) {
        lua_pushthread(L);
        lua_rawget(L, -2);
        if (lua_isinteger(L, -1)) {
            lua_Integer n = lua_tointegerx(L, -1, NULL);
            if (n >= 16 && n <= LN_MAX_BUFFER_SIZE && n % 16 == 0) size = (ln_intp)n;
        }
        lua_pop(L, 1);
    }
    lua_pop(L, 1);
    return size;
}

ln_intp ln_lua_buffer_enter(lua_State *L)
{
    ln_intp previous = ln_work_buffer_size;
    ln_work_buffer_size = current_size(L);
    return previous;
}

int ln_lua_getbufsize(lua_State *L)
{
    if (lua_gettop(L)) return luaL_error(L, "getbufsize takes no arguments");
    lua_pushinteger(L, current_size(L));
    return 1;
}

int ln_lua_setbufsize(lua_State *L)
{
    if (lua_gettop(L) != 1 || !lua_isinteger(L, 1))
        return luaL_error(L, "setbufsize requires one integer");
    lua_Integer n = lua_tointegerx(L, 1, NULL);
    if (n < 16 || n > LN_MAX_BUFFER_SIZE || n % 16)
        return luaL_error(L, "buffer size must be a multiple of 16 from 16 to 10000000");
    ln_intp previous = current_size(L);
    if (previous != n) {
        if (lua_rawgetp(L, LUA_REGISTRYINDEX, &buffer_key) != LUA_TTABLE) {
            lua_pop(L, 1);
            lua_createtable(L, 0, 1);
            lua_createtable(L, 0, 1);
            lua_pushstring(L, "k");
            lua_setfield(L, -2, "__mode");
            lua_setmetatable(L, -2);
            lua_pushvalue(L, -1);
            lua_rawsetp(L, LUA_REGISTRYINDEX, &buffer_key);
        }
        lua_pushthread(L);
        if (n == LN_DEFAULT_BUFFER_SIZE) lua_pushnil(L);
        else lua_pushinteger(L, n);
        lua_rawset(L, -3);
        lua_pop(L, 1);
    }
    lua_pushinteger(L, previous);
    return 1;
}
