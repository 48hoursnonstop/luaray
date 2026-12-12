#include "lua_scalar_class.h"
#include "lua_array_api.h"
#include <string.h>

#define CLASS_MT "luaray.scalar_class"

/* NumPy numerictypes.issubdtype compares scalar classes. In particular
 * timedelta is a signed integer here, unlike the Array API isdtype test. */
typedef enum {
    GENERIC, NUMBER, INTEGER, SIGNED, UNSIGNED, INEXACT, FLOATING, COMPLEX_FLOATING,
    FLEXIBLE, CHARACTER, BYTES, UNICODE, DATETIME, TIMEDELTA, BOOLEAN, OBJECT, VOID_TYPE,
    CLASS_COUNT
} scalar_class;

static const struct { const char *name; scalar_class parent; } classes[] = {
    [GENERIC] = {"generic", CLASS_COUNT}, [NUMBER] = {"number", GENERIC},
    [INTEGER] = {"integer", NUMBER}, [SIGNED] = {"signedinteger", INTEGER},
    [UNSIGNED] = {"unsignedinteger", INTEGER}, [INEXACT] = {"inexact", NUMBER},
    [FLOATING] = {"floating", INEXACT}, [COMPLEX_FLOATING] = {"complexfloating", INEXACT},
    [FLEXIBLE] = {"flexible", GENERIC}, [CHARACTER] = {"character", FLEXIBLE},
    [BYTES] = {"bytes_", CHARACTER}, [UNICODE] = {"str_", CHARACTER},
    [DATETIME] = {"datetime64", GENERIC}, [TIMEDELTA] = {"timedelta64", SIGNED},
    [BOOLEAN] = {"bool_", GENERIC}, [OBJECT] = {"object_", GENERIC},
    [VOID_TYPE] = {"void", FLEXIBLE}
};

static scalar_class family(const ln_dtype *dt)
{
    switch (dt->kind) {
    case 'b': return BOOLEAN;
    case 'i': return SIGNED;
    case 'u': return UNSIGNED;
    case 'f': return FLOATING;
    case 'c': return COMPLEX_FLOATING;
    case 'm': return TIMEDELTA;
    case 'M': return DATETIME;
    case 'S': return BYTES;
    case 'U': return UNICODE;
    case 'O': return OBJECT;
    case 'V': return VOID_TYPE;
    default: return GENERIC;
    }
}

static scalar_class operand(lua_State *L, int index, const ln_dtype **concrete)
{
    *concrete = NULL;
    const scalar_class *tag = luaL_testudata(L,index,CLASS_MT);
    if (tag) return *tag;
    if (lua_type(L,index)==LUA_TSTRING) {
        size_t length;
        const char *name = lua_tolstring(L,index,&length);
        if (strlen(name)!=length) luaL_error(L,"embedded NUL in scalar class name");
        for (int i=0; i<CLASS_COUNT; ++i)
            if (!strcmp(name,classes[i].name)) return (scalar_class)i;
    }
    *concrete = ln_lua_check_dtype(L,index);
    return family(*concrete);
}

int ln_lua_issubdtype(lua_State *L)
{
    if (lua_gettop(L)!=2) return luaL_error(L,"issubdtype expects two scalar classes or dtypes");
    const ln_dtype *left, *right;
    scalar_class child = operand(L,1,&left);
    scalar_class parent = operand(L,2,&right);
    if (right && parent < BYTES) {
        /* Numeric classes remain distinct even at identical storage widths. */
        lua_pushboolean(L,left && left->type_num==right->type_num && left->kind==right->kind);
    } else {
        while (child!=CLASS_COUNT && child!=parent) child=classes[child].parent;
        lua_pushboolean(L,child==parent);
    }
    return 1;
}

static int accepts(lua_State *L)
{
    luaL_checkudata(L,1,CLASS_MT);
    if (lua_gettop(L)!=2) return luaL_error(L,"accepts expects one scalar class or dtype");
    lua_rotate(L,1,1);
    return ln_lua_issubdtype(L);
}

static int class_name(lua_State *L)
{
    scalar_class *tag = luaL_checkudata(L,1,CLASS_MT);
    lua_pushstring(L,classes[*tag].name);
    return 1;
}

static int lookup(lua_State *L)
{
    const char *key = lua_tostring(L,2);
    if (key && !strcmp(key,"name")) return class_name(L);
    if (!key || strcmp(key,"accepts")) return 0;
    lua_pushcfunction(L,accepts);
    return 1;
}

void ln_lua_register_scalar_classes(lua_State *L, int module)
{
    module = lua_absindex(L,module);
    if (luaL_newmetatable(L,CLASS_MT)) {
        lua_pushcfunction(L,lookup); lua_setfield(L,-2,"__index");
        lua_pushcfunction(L,class_name); lua_setfield(L,-2,"__tostring");
        lua_pushboolean(L,0); lua_setfield(L,-2,"__metatable");
    }
    lua_pop(L,1);
    lua_getfield(L,module,"types");
    for (int i=0; i<BYTES; ++i) {
        scalar_class *tag = lua_newuserdatauv(L,sizeof(*tag),0);
        *tag = (scalar_class)i;
        luaL_setmetatable(L,CLASS_MT);
        lua_pushvalue(L,-1);
        lua_setfield(L,module,classes[i].name);
        lua_setfield(L,-2,classes[i].name);
    }
    lua_pop(L,1);
}

/* The legacy typename lookup deliberately has fewer entries than dtype. */
int ln_lua_typename(lua_State *L)
{
    static const char *const descriptions[256] = {
        ['?']="bool", ['b']="signed char", ['B']="unsigned char",
        ['h']="short", ['H']="unsigned short", ['i']="integer",
        ['I']="unsigned integer", ['l']="long integer", ['L']="unsigned long integer",
        ['q']="long long integer", ['Q']="unsigned long long integer",
        ['f']="single precision", ['d']="double precision", ['g']="long precision",
        ['F']="complex single precision", ['D']="complex double precision",
        ['G']="complex long double precision", ['S']="string", ['U']="unicode",
        ['V']="void", ['O']="object"
    };
    if (lua_gettop(L)!=1 || lua_type(L,1)!=LUA_TSTRING || lua_rawlen(L,1)!=1)
        return luaL_error(L,"typename expects a single type code");
    const char *description = descriptions[(unsigned char)lua_tostring(L,1)[0]];
    if (!description) return luaL_error(L,"unknown typename code");
    lua_pushstring(L,description);
    return 1;
}
