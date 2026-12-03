#include "lua_float_format.h"
#include "lua_array_api.h"
#include "ln_dtype_transfer.h"
#include "ln_float_format.h"
#include <string.h>

static int option_integer(lua_State *L, const char *key)
{
    if (!lua_isinteger(L, -1))
        luaL_error(L, "%s must be an integer", key);
    lua_Integer value = lua_tointegerx(L, -1, NULL);
    if (value < 0 || value > LN_FLOAT_FORMAT_MAX_OPTION)
        luaL_error(L, "%s must be between 0 and %d", key, LN_FLOAT_FORMAT_MAX_OPTION);
    return (int)value;
}

static int option_boolean(lua_State *L, const char *key)
{
    if (lua_type(L, -1) != LUA_TBOOLEAN)
        luaL_error(L, "%s must be a boolean", key);
    return lua_toboolean(L, -1);
}

static void read_options(lua_State *L, ln_float_format_options *options)
{
    luaL_checktype(L, 2, LUA_TTABLE);
    lua_pushnil(L);
    while (lua_next(L, 2)) {
        size_t length;
        const char *key = lua_type(L, -2) == LUA_TSTRING
                          ? lua_tolstring(L, -2, &length) : NULL;
        if (!key || strlen(key) != length)
            luaL_error(L, "float format option names must be strings");
        if (!strcmp(key, "precision")) options->precision = option_integer(L, key);
        else if (!strcmp(key, "min_digits")) options->min_digits = option_integer(L, key);
        else if (!strcmp(key, "pad_left")) options->pad_left = option_integer(L, key);
        else if (!strcmp(key, "unique")) options->unique = option_boolean(L, key);
        else if (!strcmp(key, "sign")) options->sign = option_boolean(L, key);
        else if (!strcmp(key, "trim")) {
            const char *trim = lua_type(L, -1) == LUA_TSTRING
                               ? lua_tolstring(L, -1, &length) : NULL;
            if (!trim || length != 1 || !*trim || !strchr("k.0-", *trim))
                luaL_error(L, "trim must be 'k', '.', '0', or '-'");
            options->trim = *trim;
        }
        else if (!options->scientific && !strcmp(key, "fractional"))
            options->fractional = option_boolean(L, key);
        else if (!options->scientific && !strcmp(key, "pad_right"))
            options->pad_right = option_integer(L, key);
        else if (options->scientific && !strcmp(key, "exp_digits"))
            options->exp_digits = option_integer(L, key);
        else luaL_error(L, "unsupported float format option '%s'", key);
        lua_pop(L, 1);
    }
}

static int format_float(lua_State *L, int scientific)
{
    if (lua_gettop(L) > 2)
        return luaL_error(L, "float formatting accepts a number and optional options table");
    ln_float_format_options options = {
        .scientific = scientific, .unique = 1, .fractional = !scientific,
        .precision = -1, .min_digits = -1, .pad_left = -1, .pad_right = -1,
        .exp_digits = -1, .trim = 'k',
    };
    if (lua_type(L, 2) > LUA_TNIL) read_options(L, &options);
    if (!options.unique && options.precision < 0)
        return luaL_error(L, "precision is required when unique is false");
    if (!scientific && !options.fractional && options.precision == 0)
        return luaL_error(L, "precision must be greater than zero when fractional is false");
    if (options.precision > 0 && options.min_digits > options.precision)
        return luaL_error(L, "min_digits must be less than or equal to precision");

    const ln_array *array = ln_lua_test_array(L, 1);
    double value;
    const char *source = (const char *)&value;
    int type = LN_DOUBLE;
    if (array && array->nd == 0) {
        const ln_dtype *dtype = array->descr;
        switch (dtype->kind) {
        case 'f':
            source = array->data;
            type = dtype->type_num;
            break;
        case 'b': case 'i': case 'u': {
            ln_error err = {0};
            if (ln_cast_strided_numeric(array->data, 0, dtype, (char *)&value,
                                        0, ln_dtype_by_num(LN_DOUBLE), 1, &err) < 0)
                return ln_lua_fail(L, &err);
            break;
        }
        default:
            return luaL_error(L, "float formatting requires a real scalar");
        }
    }
    else if (lua_type(L, 1) == LUA_TNUMBER)
        value = lua_tonumberx(L, 1, NULL);
    else if (lua_type(L, 1) == LUA_TBOOLEAN)
        value = lua_toboolean(L, 1);
    else
        return luaL_error(L, "float formatting requires a real scalar");

    char result[LN_FLOAT_FORMAT_CAPACITY];
    int length = ln_float_format_explicit(source, type, &options, result, sizeof result);
    if (length < 0)
        return luaL_error(L, "float format exceeds native capacity");
    lua_pushlstring(L, result, (size_t)length);
    return 1;
}

int ln_lua_format_float_positional(lua_State *L)
{
    return format_float(L, 0);
}

int ln_lua_format_float_scientific(lua_State *L)
{
    return format_float(L, 1);
}
