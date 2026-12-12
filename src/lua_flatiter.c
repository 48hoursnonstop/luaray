#include "lua_flatiter.h"
#include "ln_condition.h"
#include "ln_layout.h"
#include "ln_take.h"
#include <string.h>

#define FLAT_MT "luaray.flatiter"

/* Keep the original userdata alive, including the storage behind a view.
 * Never cache a data pointer across Lua calls. */
typedef struct {
    ln_intp offset, size;
} flat_cursor;

static flat_cursor *cursor(lua_State *L, ln_array **a)
{
    flat_cursor *f = luaL_checkudata(L, 1, FLAT_MT);
    lua_getiuservalue(L, 1, 1);
    *a = ln_lua_test_array(L, -1);
    if (!*a || ln_array_size(*a) != f->size)
        luaL_error(L, "flat iterator base was resized");
    lua_pop(L, 1);
    return f;
}

static void coordinates(const ln_array *a, ln_intp pos, ln_intp *coord)
{
    for (int d = a->nd-1; d > 0; --d) {
        ln_intp n = a->dimensions[d];
        coord[d] = n ? pos % n : 0;
        pos = n ? pos / n : 0;
    }
    if (a->nd) coord[0] = pos;
}

static char *cell(const ln_array *a, ln_intp pos)
{
    if (a->flags & LN_ARRAY_C_CONTIGUOUS)
        return a->data + (size_t)pos * a->descr->elsize;
    ln_intp coord[LN_MAXDIMS];
    coordinates(a,pos,coord);
    char *p = a->data;
    for (int d=0; d<a->nd; ++d) p += coord[d]*a->strides[d];
    return p;
}

static int value(lua_State *L, const ln_array *a, ln_intp pos)
{
    ln_intp coord[LN_MAXDIMS];
    coordinates(a,pos,coord);
    return ln_lua_flat_scalar(L,a,coord);
}

static int advance(lua_State *L)
{
    ln_array *a;
    flat_cursor *f = cursor(L,&a);
    if (f->offset >= f->size) return 0;
    return value(L,a,f->offset++);
}

static int reset(lua_State *L)
{
    ln_array *a;
    cursor(L,&a)->offset = 0;
    return 0;
}

static int length(lua_State *L)
{
    ln_array *a;
    lua_pushinteger(L,cursor(L,&a)->size);
    return 1;
}

static int copy(lua_State *L)
{
    ln_array *a;
    cursor(L,&a);
    ln_error err = {0};
    ln_array *r = ln_layout_flatten(a,'C',&err);
    return r ? ln_lua_push_array(L,r) : ln_lua_fail(L,&err);
}

static int read_range(lua_State *L, ln_array *a, const ln_index *range)
{
    ln_error err = {0};
    ln_array *dst = ln_array_new(1,&range->length,a->descr,0,0,&err);
    if (!dst) return ln_lua_fail(L,&err);
    size_t width = a->descr->elsize;
    for (ln_intp i = 0; i < range->length; ++i)
        memcpy(dst->data+(size_t)i*width,cell(a,range->start+i*range->step),width);
    return ln_lua_push_array(L,dst);
}

static ln_array *values(lua_State *L, ln_array *a)
{
    int arg = 3;
    if (luaL_testudata(L,3,FLAT_MT)) {
        lua_getiuservalue(L,3,1);
        arg = lua_gettop(L);
        if (!ln_lua_test_array(L,arg)) luaL_error(L,"invalid flat source");
    }
    ln_array *v = ln_lua_test_array(L,arg);
    if (v && v->descr == a->descr) return v;
    return ln_lua_flat_operand(L,arg,a->descr,LN_UNSAFE_CASTING);
}

static int write_range(lua_State *L, ln_array *a, const ln_index *range)
{
    ln_array *v = values(L,a);
    ln_intp n = ln_array_size(v);
    if (!n || !range->length) return 0;
    /* Like NumPy iter_ass_subscript, read one value per write. An aliased
     * value operand may observe earlier writes through the same storage. */
    size_t width = a->descr->elsize;
    for (ln_intp i=0; i<range->length; ++i)
        memmove(cell(a,range->start+i*range->step),cell(v,i%n),width);
    return 0;
}

static int selection(lua_State *L, ln_array *a, flat_cursor *f, int writing)
{
    ln_intp size = f->size;
    if (writing && !(a->flags & LN_ARRAY_WRITEABLE))
        return luaL_error(L,"flat iterator base is read-only");
    ln_index range = {0};
    if (lua_isinteger(L,2)) {
        lua_Integer raw = lua_tointegerx(L,2,NULL);
        if (!raw || raw > size || raw < -size) return luaL_error(L,"flat index out of bounds");
        range.start = raw < 0 ? size+raw : raw-1;
        range.length = 1;
        if (!writing) return value(L,a,range.start);
        ln_array *rhs = ln_lua_test_array(L,3);
        if (lua_type(L,3)==LUA_TTABLE || (rhs && rhs->nd))
            return luaL_error(L,"single flat index requires a scalar");
        return write_range(L,a,&range);
    }
    if (ln_lua_flat_slice(L,size,&range))
        return writing ? write_range(L,a,&range) : read_range(L,a,&range);

    ln_array *selector = ln_lua_test_array(L,2);
    if (!selector && lua_type(L,2)==LUA_TTABLE && lua_rawlen(L,2))
        selector = ln_lua_legacy_array(L,2,NULL);
    if (!selector && lua_type(L,2)!=LUA_TTABLE)
        return luaL_error(L,"expected a flat index, slice, integer array or boolean mask");
    ln_error err = {0};
    ln_array *indices;
    int mask = selector && selector->descr->kind == 'b';
    if (mask) {
        if (selector->nd != 1 || selector->dimensions[0] > size ||
                (!writing && selector->dimensions[0] != size))
            return luaL_error(L,"invalid flat mask shape");
        int count = 0;
        if (ln_array_condition_nonzero(selector,1,&indices,&count,&err)<0)
            return ln_lua_fail(L,&err);
        ln_lua_push_array(L,indices);
    } else {
        if (selector && selector->descr->kind!='i' && selector->descr->kind!='u')
            return luaL_error(L,"flat indices must have integer dtype");
        indices = ln_lua_flat_operand(L,2,ln_dtype_by_name("intp"),LN_SAME_KIND_CASTING);
    }
    if (writing) {
        ln_array *v = values(L,a);
        ln_intp n = ln_array_size(v), count = ln_array_size(indices);
        if (!n) return 0;
        for (ln_intp i=0; i<count; ++i) {
            ln_intp raw;
            memcpy(&raw,indices->data+(size_t)i*sizeof(raw),sizeof(raw));
            if (!raw || raw > size || raw < -size)
                return luaL_error(L,"flat index out of bounds");
            ln_intp pos = raw < 0 ? size+raw : raw-1;
            memmove(cell(a,pos),cell(v,i%n),a->descr->elsize);
            if (!mask) f->offset = pos;
        }
        return 0;
    }
    ln_array *r = ln_array_take(a,indices,-1,LN_TAKE_RAISE,NULL,&err);
    return r ? ln_lua_push_scalar_or_array(L,r) : ln_lua_fail(L,&err);
}

static int lookup(lua_State *L)
{
    ln_array *a;
    flat_cursor *f = cursor(L,&a);
    if (lua_type(L,2)!=LUA_TSTRING) {
        f->offset = 0;
        return selection(L,a,f,0);
    }
    const char *key = lua_tostring(L,2);
    if (!strcmp(key,"base")) { lua_getiuservalue(L,1,1); return 1; }
    if (!strcmp(key,"index")) lua_pushinteger(L,f->offset+1);
    else if (!strcmp(key,"coords")) {
        ln_intp coord[LN_MAXDIMS];
        /* PyArray_ITER_NEXT wraps all coordinates in its general strided
         * loop. Contiguous and rank-1/2 fast paths retain one past the end. */
        int wrapped = f->offset==f->size && a->nd>2 && !(a->flags & LN_ARRAY_C_CONTIGUOUS);
        coordinates(a,wrapped ? 0 : f->offset,coord);
        lua_createtable(L,a->nd,0);
        for (int d=0; d<a->nd; ++d) {
            lua_pushinteger(L,coord[d]+1);
            lua_seti(L,-2,d+1);
        }
    } else if (!strcmp(key,"copy")) lua_pushcfunction(L,copy);
    else if (!strcmp(key,"next")) lua_pushcfunction(L,advance);
    else if (!strcmp(key,"reset")) lua_pushcfunction(L,reset);
    else return 0;
    return 1;
}

static int assign(lua_State *L)
{
    ln_array *a;
    flat_cursor *f = cursor(L,&a);
    f->offset = 0;
    return selection(L,a,f,1);
}

int ln_lua_flat_assign(lua_State *L)
{
    ln_array *a = ln_lua_test_array(L,1);
    if (!a || !(a->flags & LN_ARRAY_WRITEABLE))
        return luaL_error(L,"flat assignment needs a writable array");
    ln_intp size = ln_array_size(a);
    /* The property setter consumes the full RHS in C order first. */
    ln_array *v = values(L,a);
    if (ln_arrays_may_overlap(a,v)) {
        ln_error err = {0};
        v = ln_layout_flatten(v,'C',&err);
        if (!v) return ln_lua_fail(L,&err);
        ln_lua_push_array(L,v);
    }
    ln_intp n = ln_array_size(v);
    if (n) for (ln_intp i=0; i<size; ++i)
        memcpy(cell(a,i),cell(v,i%n),a->descr->elsize);
    return 0;
}

int ln_lua_flat_property(lua_State *L)
{
    ln_array *a = ln_lua_test_array(L,1);
    if (!a) return luaL_error(L,"flatiter expects an ndarray");
    if (ln_array_size(a)<0 || ln_array_size(a)==INTPTR_MAX)
        return luaL_error(L,"flat iterator size is out of range");
    flat_cursor *f = lua_newuserdatauv(L,sizeof(*f),1);
    f->offset = 0;
    f->size = ln_array_size(a);
    lua_pushvalue(L,1);
    lua_setiuservalue(L,-2,1);
    if (luaL_newmetatable(L,FLAT_MT)) {
        static const luaL_Reg methods[] = {
            {"__index",lookup},{"__newindex",assign},{"__len",length},
            {"__call",advance},{NULL,NULL}
        };
        luaL_setfuncs(L,methods,0);
    }
    lua_setmetatable(L,-2);
    return 1;
}

int ln_lua_flatiter(lua_State *L)
{
    if (lua_gettop(L)!=1) return luaL_error(L,"flatiter expects one ndarray");
    return ln_lua_flat_property(L);
}

int ln_lua_iterable(lua_State *L)
{
    if (lua_gettop(L)!=1) return luaL_error(L,"iterable expects one argument");
    ln_array *a = ln_lua_test_array(L,1);
    int t = lua_type(L,1);
    lua_pushboolean(L,a ? a->nd>0 : t==LUA_TTABLE || t==LUA_TSTRING ||
                    t==LUA_TFUNCTION || luaL_testudata(L,1,FLAT_MT)!=NULL);
    return 1;
}
