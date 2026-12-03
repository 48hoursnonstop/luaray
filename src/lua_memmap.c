#define _POSIX_C_SOURCE 200809L
#include "lua_memmap.h"
#include "lua_raw_file.h"
#include "ln_memmap.h"

#include <ctype.h>
#include <errno.h>
#include <string.h>

static const char *const mode_names[] = {"r", "r+", "w+", "c"};
static const char *const long_names[] = {"readonly", "readwrite", "write", "copyonwrite"};

static const char *checked_text(lua_State *L, int index)
{
    size_t length;
    luaL_checktype(L, index, LUA_TSTRING);
    const char *text = luaL_checklstring(L, index, &length);
    if (strlen(text) != length) luaL_error(L, "memory mapping strings cannot contain a NUL byte");
    return text;
}

static int memmap(lua_State *L, int payload)
{
    int top = lua_gettop(L);
    if (top > (payload ? 4 : 2))
        return luaL_error(L,"memmap accepts a file and an options table");
    const char *path = !payload && lua_type(L,1) == LUA_TSTRING ? checked_text(L,1) : NULL;
    const char *label = payload && lua_type(L,3) == LUA_TSTRING ? checked_text(L,3) : NULL;
    int extend = !payload || lua_toboolean(L,4);
    FILE *file = path ? NULL : ln_lua_test_file(L,1);
    if (!path && !file) return luaL_error(L,"memmap requires an open file handle or a path");
    const ln_dtype *dtype = ln_dtype_by_num(LN_UBYTE);
    ln_mapping_mode mode = LN_MAP_SHARED;
    ln_intp offset = 0, dims[LN_MAXDIMS];
    int ndim = -1, fortran = 0;
    if (top >= 2 && lua_type(L, 2) != LUA_TNIL) {
        luaL_checktype(L, 2, LUA_TTABLE);
        lua_pushnil(L);
        while (lua_next(L, 2)) {
            const char *key = checked_text(L, -2);
            if (!strcmp(key, "dtype")) dtype = ln_lua_check_dtype(L, -1);
            else if (!strcmp(key, "mode")) {
                const char *name = checked_text(L, -1);
                size_t i;
                for (i = 0; i < sizeof(mode_names)/sizeof(*mode_names); i++)
                    if (!strcmp(name, mode_names[i]) || !strcmp(name, long_names[i])) break;
                if (i == sizeof(mode_names)/sizeof(*mode_names))
                    return luaL_error(L, "memmap mode must be r, r+, w+ or c");
                mode = (ln_mapping_mode)i;
            }
            else if (!strcmp(key, "shape")) ln_lua_shape(L, -1, dims, &ndim);
            else if (!strcmp(key, "offset")) {
                lua_Integer value = luaL_checkinteger(L, -1);
                if (value < 0 || (uintmax_t)value > INTPTR_MAX)
                    return luaL_error(L, "memmap offset exceeds the platform range");
                offset = (ln_intp)value;
            }
            else if (!strcmp(key, "order")) {
                const char *order = checked_text(L, -1);
                int code = toupper((unsigned char)order[0]);
                if (strlen(order) != 1 || (code != 'C' && code != 'F'))
                    return luaL_error(L, "memmap order must be C or F");
                fortran = code == 'F';
            }
            else return luaL_error(L, "unknown memmap option");
            lua_pop(L, 1);
        }
    }
    ln_error err = {0};
    ln_array *array;
    if (file) {
        if (fflush(file) == EOF)
            return luaL_error(L,"synchronize stream before mapping: %s",strerror(errno));
        array = ln_memmap_from_fd(fileno(file),label,dtype,mode,offset,ndim,dims,fortran,extend,&err);
    }
    else array = ln_memmap_open(path,dtype,mode,offset,ndim,dims,fortran,&err);
    if (!array) return ln_lua_fail(L, &err);
    return ln_lua_push_array(L, array);
}

int ln_lua_memmap(lua_State *L)
{
    return memmap(L,0);
}

int ln_lua_memmap_payload(lua_State *L)
{
    return memmap(L,1);
}

static int flush(lua_State *L)
{
    ln_error err = {0};
    if (ln_memmap_flush(ln_lua_test_array(L, 1), &err) < 0) return ln_lua_fail(L, &err);
    return 0;
}

int ln_lua_memmap_index(lua_State *L, const ln_array *array, const char *key)
{
    const ln_memmap_info *info = ln_memmap_get_info(array);
    if (!info) return 0;
    if (!strcmp(key, "filename")) lua_pushstring(L, info->filename);
    else if (!strcmp(key, "mode")) lua_pushstring(L, mode_names[info->mode]);
    else if (!strcmp(key, "offset")) lua_pushinteger(L, info->offset);
    else if (!strcmp(key, "flush")) lua_pushcfunction(L, flush);
    else return 0;
    return 1;
}
