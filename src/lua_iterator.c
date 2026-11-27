#include "lua_iterator.h"
#include "ln_iterator.h"
#include "ln_write.h"
#include "lua_array_api.h"
#include "lua_iterator_writeback.h"
#include <limits.h>
#include <string.h>

#define ITERATOR_MT "luaray.nditer"

typedef struct lua_iterator {
    ln_iterator plan;
    ln_intp position,range_start,range_stop;
    ln_intp buffer_start,buffer_stop;
    ln_array *buffers[LN_ITER_MAX_OPERANDS];
    uint64_t pending;
    int started,active,nested;
} lua_iterator;

static lua_iterator *iterator(lua_State *L)
{
    return luaL_checkudata(L,1,ITERATOR_MT);
}

static lua_iterator *open_iterator(lua_State *L)
{
    lua_iterator *iter=iterator(L);
    if(!iter->plan.count)luaL_error(L,"iterator is closed");
    return iter;
}

static void require_position(lua_State *L,const lua_iterator *iter)
{
    if(iter->position>=iter->range_stop)luaL_error(L,"iterator is past the end");
}

static void require_buffer(lua_State *L,const lua_iterator *iter)
{
    if(iter->plan.flags & LN_ITER_DELAY_BUFALLOC)
        luaL_error(L,"reset the iterator before using delayed buffers");
}

static void clear_buffers(lua_iterator *iter)
{
    for(int i=0;i<iter->plan.count;i++) {
        ln_array_free(iter->buffers[i]);
        iter->buffers[i]=NULL;
    }
    iter->buffer_start=iter->buffer_stop=0;
    iter->pending=0;
}

static int flush_chunk(lua_iterator *iter,ln_error *err)
{
    if(!iter->active || !iter->pending)return 0;
    ln_array *updates[LN_ITER_MAX_OPERANDS]={0};
    for(int i=0;i<iter->plan.count;i++)if(iter->pending & (UINT64_C(1)<<i))
        updates[i]=iter->buffers[i];
    int mask=iter->plan.mask_operand;
    return ln_iterator_flush(&iter->plan,updates,mask<0?NULL:iter->buffers[mask],iter->buffer_start,
                             iter->buffer_stop-iter->buffer_start,err);
}

enum {SEEK_CHUNK,RESTART_CHUNK,ADVANCE_CHUNK};

static int stage_chunk(lua_iterator *iter,const ln_iterator *plan,ln_intp position,
                       ln_intp stop,int mode,ln_error *err)
{
    if(!(plan->flags & LN_ITER_BUFFERED))return 0;
    if(mode!=RESTART_CHUNK && position>=iter->buffer_start && position<iter->buffer_stop &&
            iter->buffer_stop<=stop)return 0;
    if(flush_chunk(iter,err)<0)return -1;
    if(position>=stop) {
        clear_buffers(iter);
        return 0;
    }
    ln_intp size=ln_iterator_buffer_length(plan,position,stop);
    ln_array *staged[LN_ITER_MAX_OPERANDS]={0};
    for(int i=0;i<plan->count;i++) {
        const ln_array *previous=mode==ADVANCE_CHUNK?iter->buffers[i]:NULL;
        staged[i]=ln_iterator_buffer(plan,i,position,size,previous,iter->buffer_start,err);
        if(!staged[i]) {
            for(int j=0;j<i;j++)ln_array_free(staged[j]);
            return -1;
        }
    }
    clear_buffers(iter);
    memcpy(iter->buffers,staged,sizeof staged);
    iter->buffer_start=position;
    iter->buffer_stop=position+size;
    return 0;
}

static void load_chunk(lua_State *L,lua_iterator *iter,ln_intp position,ln_intp stop,int mode)
{
    ln_error err={0};
    if(stage_chunk(iter,&iter->plan,position,stop,mode,&err)<0)ln_lua_fail(L,&err);
}

static void reset_descendants(lua_State *L,int head,const lua_iterator *parent,
                              const ln_iterator *plan,ln_intp position,ln_intp stop)
{
    if(!parent->nested || position>=stop)return;
    int top=lua_gettop(L),depth=0;
    lua_iterator *children[LN_MAXDIMS-1];
    ln_intp origins[LN_MAXDIMS-1][LN_ITER_MAX_OPERANDS];
    const ln_intp *origin=plan->origin;
    luaL_checkstack(L,LN_MAXDIMS,"nested iterator depth");
    while(depth<LN_MAXDIMS-1 && position<stop) {
        if(lua_getiuservalue(L,head,3)!=LUA_TUSERDATA)break;
        lua_iterator *child=luaL_checkudata(L,-1,ITERATOR_MT);
        if(!child->plan.count)break;
        ln_iterator_origins_at(plan,position,origin,origins[depth]);
        origin=origins[depth];
        children[depth++]=child;
        plan=&child->plan;
        position=child->range_start;
        stop=child->range_stop;
        if(plan->flags & LN_ITER_BUFFERED) {
            ln_iterator staged=*plan;
            memcpy(staged.origin,origin,(size_t)plan->count*sizeof origin[0]);
            ln_error err={0};
            if(stage_chunk(child,&staged,position,stop,RESTART_CHUNK,&err)<0)ln_lua_fail(L,&err);
            break;
        }
        head=lua_gettop(L);
    }
    for(int d=0;d<depth;d++) {
        lua_iterator *child=children[d];
        memcpy(child->plan.origin,origins[d],(size_t)child->plan.count*sizeof origins[d][0]);
        child->plan.flags&=~LN_ITER_DELAY_BUFALLOC;
        child->position=child->range_start;
        child->started=0;
    }
    lua_settop(L,top);
}

static int same_input_layout(const ln_array *a,const ln_array *b)
{
    return a->owner==b->owner && a->data==b->data && a->descr==b->descr && a->nd==b->nd &&
        !memcmp(a->dimensions,b->dimensions,(size_t)a->nd*sizeof a->dimensions[0]) &&
        !memcmp(a->strides,b->strides,(size_t)a->nd*sizeof a->strides[0]);
}

int ln_lua_nested_attach(lua_State *L)
{
    luaL_checktype(L,1,LUA_TTABLE);
    size_t count=lua_rawlen(L,1);
    if(count<2 || count>LN_MAXDIMS)return luaL_error(L,"nested iterator count is out of range");
    lua_iterator *levels[LN_MAXDIMS];
    uint64_t used[LN_ITER_MAX_OPERANDS]={0};
    for(size_t level=0;level<count;level++) {
        lua_rawgeti(L,1,(lua_Integer)level+1);
        lua_iterator *iter=luaL_checkudata(L,-1,ITERATOR_MT);
        lua_pop(L,1);
        if(!iter->plan.count || iter->nested)
            return luaL_error(L,"nested iteration requires fresh iterators");
        if(level+1<count && (iter->plan.flags & (LN_ITER_EXTERNAL_LOOP|LN_ITER_BUFFERED)))
            return luaL_error(L,"only the innermost iterator can buffer or expose external loops");
        for(size_t prev=0;prev<level;prev++)if(levels[prev]==iter)
            return luaL_error(L,"nested iterator levels must be distinct");
        if(level && iter->plan.count!=levels[0]->plan.count)
            return luaL_error(L,"nested iterator operand counts must match");
        for(int i=0;i<iter->plan.count;i++) {
            const ln_array *input=iter->plan.operands[i];
            if(!ln_array_size(input) || iter->plan.origin[i] || iter->plan.writeback[i])
                return luaL_error(L,"nested iteration requires direct operands with an accessible origin");
            if(level && !same_input_layout(input,levels[0]->plan.operands[i]))
                return luaL_error(L,"nested iterators must share operand layouts");
            if(used[i] & iter->plan.used_axes[i])
                return luaL_error(L,"nested iterator axes must be disjoint");
            used[i]|=iter->plan.used_axes[i];
        }
        levels[level]=iter;
    }
    for(size_t level=0;level<count;level++) {
        levels[level]->nested=1;
        if(level+1==count)break;
        lua_rawgeti(L,1,(lua_Integer)level+1);
        lua_rawgeti(L,1,(lua_Integer)level+2);
        lua_setiuservalue(L,-2,3);
        lua_pop(L,1);
    }
    lua_rawgeti(L,1,1);
    lua_iterator *root=levels[0];
    reset_descendants(L,lua_gettop(L),root,&root->plan,root->position,root->range_stop);
    return 0;
}

static int close_iterator_with_status(lua_State *L,int report)
{
    lua_iterator *iter=iterator(L);
    ln_error err={0},writeback_err={0};
    int status=flush_chunk(iter,&err);
    int writeback_status=ln_lua_iterator_writeback(L,1,&writeback_err);
    clear_buffers(iter);
    ln_iterator_destroy(&iter->plan);
    lua_pushnil(L);
    lua_setiuservalue(L,1,1);
    lua_pushnil(L);
    lua_setiuservalue(L,1,2);
    lua_pushnil(L);
    lua_setiuservalue(L,1,3);
    if(report && status<0)return ln_lua_fail(L,&err);
    if(report && writeback_status<0)return ln_lua_fail(L,&writeback_err);
    return 0;
}

static int close_iterator(lua_State *L) {return close_iterator_with_status(L,1);}
static int collect_iterator(lua_State *L) {return close_iterator_with_status(L,0);}

static void reset(lua_State *L,lua_iterator *iter)
{
    load_chunk(L,iter,iter->range_start,iter->range_stop,RESTART_CHUNK);
    reset_descendants(L,1,iter,&iter->plan,iter->range_start,iter->range_stop);
    iter->plan.flags&=~LN_ITER_DELAY_BUFALLOC;
    iter->position=iter->range_start;
    iter->started=0;
}

static int reset_iterator(lua_State *L)
{
    reset(L,open_iterator(L));
    return 0;
}

static int remove_multi_index(lua_State *L)
{
    lua_iterator *iter=open_iterator(L);
    ln_iterator plan=iter->plan;
    ln_error err={0};
    if(ln_iterator_remove_multi_index(&plan,&err)<0)return ln_lua_fail(L,&err);
    if(stage_chunk(iter,&plan,iter->range_start,iter->range_stop,RESTART_CHUNK,&err)<0)
        return ln_lua_fail(L,&err);
    reset_descendants(L,1,iter,&plan,iter->range_start,iter->range_stop);
    plan.flags&=~LN_ITER_DELAY_BUFALLOC;
    iter->plan=plan;
    iter->position=iter->range_start;
    iter->started=0;
    return 0;
}

static int remove_axis(lua_State *L)
{
    lua_iterator *iter=open_iterator(L);
    lua_Integer axis=luaL_checkinteger(L,2);
    if(axis<0)axis+=iter->plan.nd+1;
    if(axis<1 || axis>iter->plan.nd)return luaL_error(L,"iterator axis is out of bounds");
    ln_error err={0};
    ln_iterator plan=iter->plan;
    if(ln_iterator_remove_axis(&plan,(int)axis-1,&err)<0)return ln_lua_fail(L,&err);
    ln_intp start=iter->range_start<plan.size?iter->range_start:plan.size;
    reset_descendants(L,1,iter,&plan,start,plan.size);
    iter->plan=plan;
    iter->range_start=iter->position=start;
    iter->range_stop=plan.size;
    iter->started=0;
    return 0;
}

static int enable_external_loop(lua_State *L)
{
    lua_iterator *iter=open_iterator(L);
    if(lua_getiuservalue(L,1,3)==LUA_TUSERDATA)
        return luaL_error(L,"nested external loops belong to the innermost iterator");
    lua_pop(L,1);
    unsigned flags=iter->plan.flags;
    unsigned blocked=LN_ITER_MULTI_INDEX|LN_ITER_C_INDEX|LN_ITER_F_INDEX;
    if((flags & blocked) || ((flags & LN_ITER_RANGED) && !(flags & LN_ITER_BUFFERED)))
        return luaL_error(L,"external loops cannot track indices or unbuffered ranges");
    reset(L,iter);
    iter->plan.flags|=LN_ITER_EXTERNAL_LOOP;
    return 0;
}

static void advance(lua_State *L,lua_iterator *iter)
{
    if(iter->position>=iter->range_stop)return;
    require_buffer(L,iter);
    ln_intp step=(iter->plan.flags & LN_ITER_EXTERNAL_LOOP) && iter->plan.loop_nd?
        iter->plan.loop_shape[0]:1;
    if((iter->plan.flags & (LN_ITER_BUFFERED|LN_ITER_EXTERNAL_LOOP))==
            (LN_ITER_BUFFERED|LN_ITER_EXTERNAL_LOOP)) {
        const ln_array *chunk=iter->buffers[0];
        step=chunk->dimensions[chunk->nd-1];
    }
    ln_intp next=iter->position+step;
    load_chunk(L,iter,next,iter->range_stop,ADVANCE_CHUNK);
    reset_descendants(L,1,iter,&iter->plan,next,iter->range_stop);
    iter->position=next;
}

static int iternext(lua_State *L)
{
    lua_iterator *iter=iterator(L);
    if(iter->plan.count)advance(L,iter);
    lua_pushboolean(L,iter->plan.count && iter->position<iter->range_stop);
    return 1;
}

static void push_view(lua_State *L,lua_iterator *iter,int operand,
                      const ln_intp *coordinates)
{
    ln_error err={0};
    ln_array *view;
    require_buffer(L,iter);
    if(iter->plan.flags & LN_ITER_BUFFERED) {
        const ln_array *chunk=iter->buffers[operand];
        int inner=chunk->nd-1;
        ln_intp position=iter->position-iter->buffer_start,length=chunk->dimensions[inner];
        char *data=chunk->data;
        if(inner) {
            data+=(position/length)*chunk->strides[0];
            position%=length;
        }
        if(iter->plan.flags & LN_ITER_EXTERNAL_LOOP)
            view=ln_array_view(chunk,1,&length,&chunk->strides[inner],data,&err);
        else view=ln_array_view(chunk,0,NULL,NULL,data+position*chunk->strides[inner],&err);
    } else view=ln_iterator_view(&iter->plan,operand,coordinates,&err);
    if(!view)ln_lua_fail(L,&err);
    if(iter->plan.buffered[operand] && !iter->plan.readonly[operand])
        iter->pending|=UINT64_C(1)<<operand;
    ln_lua_push_array(L,view);
}

static int push_values(lua_State *L,lua_iterator *iter,int as_table)
{
    int count=iter->plan.count;
    ln_intp coordinates[LN_MAXDIMS];
    ln_iterator_coordinates(&iter->plan,iter->position,coordinates);
    luaL_checkstack(L,as_table?3:count+2,"iterator operand results");
    if(as_table)lua_createtable(L,count,0);
    for(int i=0;i<count;i++) {
        push_view(L,iter,i,coordinates);
        if(as_table)lua_seti(L,-2,i+1);
    }
    return as_table?1:count;
}

static int next_values(lua_State *L)
{
    lua_iterator *iter=iterator(L);
    if(!iter->plan.count)return 0;
    if(iter->started)advance(L,iter);
    if(iter->position>=iter->range_stop)return 0;
    require_buffer(L,iter);
    iter->started=1;
    return push_values(L,iter,0);
}

static ln_array *snapshot(const ln_array *array,ln_error *err)
{
    return ln_array_view(array,array->nd,array->dimensions,array->strides,array->data,err);
}

static int copy_iterator(lua_State *L)
{
    const lua_iterator *original=open_iterator(L);
    lua_iterator *copy=lua_newuserdatauv(L,sizeof *copy,3);
    *copy=*original;
    copy->active=0;
    copy->nested=0;
    memset(copy->plan.operands,0,sizeof copy->plan.operands);
    memset(copy->buffers,0,sizeof copy->buffers);
    luaL_setmetatable(L,ITERATOR_MT);
    lua_getiuservalue(L,1,1);
    lua_setiuservalue(L,-2,1);
    ln_error err={0};
    for(int i=0;i<copy->plan.count;i++) {
        copy->plan.operands[i]=snapshot(original->plan.operands[i],&err);
        if(!copy->plan.operands[i])return ln_lua_fail(L,&err);
        ln_array *buffer=original->buffers[i];
        if(!buffer)continue;
        if(copy->plan.buffered[i] && !copy->plan.readonly[i]) {
            copy->buffers[i]=ln_array_new_keeporder(buffer,buffer->descr,&err);
            if(!copy->buffers[i] ||
                    ln_array_copyto(copy->buffers[i],buffer,NULL,1,LN_NO_CASTING,&err)<0)
                return ln_lua_fail(L,&err);
            for(int d=0;d<buffer->nd;d++)if(!buffer->strides[d])
                copy->buffers[i]->strides[d]=0;
            ln_update_contiguous_flags(copy->buffers[i]);
        } else {
            copy->buffers[i]=snapshot(buffer,&err);
            if(!copy->buffers[i])return ln_lua_fail(L,&err);
        }
    }
    lua_getiuservalue(L,1,2);
    lua_setiuservalue(L,-2,2);
    copy->active=1;
    return 1;
}

static void push_position_table(lua_State *L,const ln_intp *values,int count,int add)
{
    lua_createtable(L,count,0);
    for(int i=0;i<count;i++) {
        lua_pushinteger(L,(lua_Integer)values[i]+add);
        lua_seti(L,-2,i+1);
    }
}

static ln_intp flat_index(const ln_iterator *plan,const ln_intp *coordinates)
{
    ln_intp index=0;
    for(int i=0;i<plan->nd;i++) {
        int axis=plan->flags & LN_ITER_F_INDEX?plan->nd-1-i:i;
        index=index*plan->shape[axis]+coordinates[axis];
    }
    return index;
}

static void push_operands(lua_State *L,int count)
{
    lua_getiuservalue(L,1,1);
    lua_createtable(L,count,0);
    for(int i=1;i<=count;i++) {
        lua_rawgeti(L,-2,i);
        lua_seti(L,-2,i);
    }
}

static const luaL_Reg iterator_methods[]={
    {"next",next_values},{"iternext",iternext},{"reset",reset_iterator},
    {"copy",copy_iterator},{"close",close_iterator},
    {"remove_multi_index",remove_multi_index},{"enable_external_loop",enable_external_loop},
    {"remove_axis",remove_axis},
    {NULL,NULL}
};

static int iterator_index(lua_State *L)
{
    lua_iterator *iter=iterator(L);
    if(lua_isinteger(L,2)) {
        open_iterator(L);
        require_position(L,iter);
        lua_Integer operand=lua_tointegerx(L,2,NULL);
        if(operand<0)operand+=iter->plan.count+1;
        if(operand<1 || operand>iter->plan.count)return luaL_error(L,"operand index out of range");
        ln_intp coordinates[LN_MAXDIMS];
        ln_iterator_coordinates(&iter->plan,iter->position,coordinates);
        push_view(L,iter,(int)operand-1,coordinates);
        return 1;
    }
    size_t length;
    const char *key=lua_type(L,2)==LUA_TSTRING?lua_tolstring(L,2,&length):NULL;
    if(!key || strlen(key)!=length)return 0;
    for(const luaL_Reg *method=iterator_methods;method->name;method++) {
        if(!strcmp(key,method->name)) {
            lua_pushcfunction(L,method->func);
            return 1;
        }
    }
    const ln_iterator *plan=&iter->plan;
    unsigned flags=plan->flags;
    unsigned flat=flags & (LN_ITER_C_INDEX|LN_ITER_F_INDEX);
    if(!strcmp(key,"finished")) {
        lua_pushboolean(L,!plan->count || iter->position>=iter->range_stop);
        return 1;
    }
    open_iterator(L);
    if(!strcmp(key,"nop"))lua_pushinteger(L,plan->count);
    else if(!strcmp(key,"ndim"))lua_pushinteger(L,plan->loop_nd);
    else if(!strcmp(key,"itersize"))lua_pushinteger(L,plan->size);
    else if(!strcmp(key,"has_index"))lua_pushboolean(L,flat!=0);
    else if(!strcmp(key,"has_multi_index"))lua_pushboolean(L,(flags & LN_ITER_MULTI_INDEX)!=0);
    else if(!strcmp(key,"has_delayed_bufalloc"))lua_pushboolean(L,(flags & LN_ITER_DELAY_BUFALLOC)!=0);
    else if(!strcmp(key,"operands"))push_operands(L,plan->count);
    else if(!strcmp(key,"itviews")) {
        ln_error err={0};
        lua_createtable(L,plan->count,0);
        for(int i=0;i<plan->count;i++) {
            ln_array *view=ln_iterator_full_view(plan,i,&err);
            if(!view)return ln_lua_fail(L,&err);
            ln_lua_push_array(L,view);
            lua_seti(L,-2,i+1);
        }
    }
    else if(!strcmp(key,"iterrange")) {
        if((lua_Integer)iter->range_stop==LLONG_MAX)
            return luaL_error(L,"one-past range endpoint exceeds Lua's integer range");
        ln_intp bounds[]={iter->range_start,iter->range_stop};
        push_position_table(L,bounds,2,1);
    }
    else if(!strcmp(key,"dtypes")) {
        lua_createtable(L,plan->count,0);
        for(int i=0;i<plan->count;i++) {
            ln_lua_push_dtype(L,plan->dtypes[i]);
            lua_seti(L,-2,i+1);
        }
    } else if(!strcmp(key,"shape")) {
        require_position(L,iter);
        if(flags & LN_ITER_MULTI_INDEX)push_position_table(L,plan->shape,plan->nd,0);
        else push_position_table(L,plan->loop_shape,plan->loop_nd,0);
    } else if(!strcmp(key,"iterindex")) {
        require_position(L,iter);
        lua_pushinteger(L,iter->position+1);
    } else if(!strcmp(key,"multi_index") || !strcmp(key,"index")) {
        require_position(L,iter);
        require_buffer(L,iter);
        ln_intp coordinates[LN_MAXDIMS];
        ln_iterator_coordinates(plan,iter->position,coordinates);
        if(key[0]=='m') {
            if(!(flags & LN_ITER_MULTI_INDEX))return luaL_error(L,"iterator does not track multi_index");
            push_position_table(L,coordinates,plan->nd,1);
        } else {
            if(!flat)return luaL_error(L,"iterator does not track a flat index");
            lua_pushinteger(L,flat_index(plan,coordinates)+1);
        }
    } else if(!strcmp(key,"value")) {
        require_position(L,iter);
        return push_values(L,iter,plan->count>1);
    } else return 0;
    return 1;
}

static ln_intp checked_position(lua_State *L,int argument,ln_intp size)
{
    lua_Integer value=lua_tointegerx(L,argument,NULL);
    if(!lua_isinteger(L,argument) || value<1 || value>size)
        luaL_error(L,"iterator index out of bounds");
    return (ln_intp)(value-1);
}

static ln_intp range_boundary(lua_State *L,int index,ln_intp size)
{
    lua_rawgeti(L,3,index);
    lua_Integer bound=lua_tointegerx(L,-1,NULL);
    if(!lua_isinteger(L,-1) || bound<1 || bound-1>size)
        luaL_error(L,"iterator range endpoint out of bounds");
    lua_pop(L,1);
    return (ln_intp)(bound-1);
}

static int iterator_set(lua_State *L)
{
    lua_iterator *iter=open_iterator(L);
    const ln_iterator *plan=&iter->plan;
    unsigned flags=plan->flags;
    size_t length;
    const char *key=lua_type(L,2)==LUA_TSTRING?lua_tolstring(L,2,&length):NULL;
    if(!key || strlen(key)!=length)return luaL_error(L,"iterator property is read-only");
    ln_intp position;
    if(!strcmp(key,"iterrange")) {
        if(!(flags & LN_ITER_RANGED))return luaL_error(L,"iterator range requires ranged");
        luaL_checktype(L,3,LUA_TTABLE);
        if(lua_rawlen(L,3)!=2)return luaL_error(L,"iterator range requires two endpoints");
        ln_intp first=range_boundary(L,1,plan->size),stop=range_boundary(L,2,plan->size);
        if(first>stop)return luaL_error(L,"iterator range begins after its end");
        load_chunk(L,iter,first,stop,RESTART_CHUNK);
        reset_descendants(L,1,iter,plan,first,stop);
        iter->plan.flags&=~LN_ITER_DELAY_BUFALLOC;
        iter->range_start=first;
        iter->range_stop=stop;
        iter->position=first;
        iter->started=0;
        return 0;
    } else if(!strcmp(key,"iterindex")) {
        require_buffer(L,iter);
        if(flags & LN_ITER_EXTERNAL_LOOP)return luaL_error(L,"cannot seek an external-loop iterator");
        position=checked_position(L,3,plan->size);
    } else {
        ln_intp coordinates[LN_MAXDIMS];
        if(!strcmp(key,"multi_index")) {
            if(!(flags & LN_ITER_MULTI_INDEX))return luaL_error(L,"iterator does not track multi_index");
            if(flags & LN_ITER_BUFFERED)return luaL_error(L,"buffered seeks require iterindex");
            luaL_checktype(L,3,LUA_TTABLE);
            if(lua_rawlen(L,3)!=(size_t)plan->nd || !plan->size)
                return luaL_error(L,"invalid iterator coordinate rank or size");
            for(int i=0;i<plan->nd;i++) {
                lua_rawgeti(L,3,i+1);
                coordinates[i]=checked_position(L,-1,plan->shape[i]);
                lua_pop(L,1);
            }
        } else if(!strcmp(key,"index")) {
            if(!(flags & (LN_ITER_C_INDEX|LN_ITER_F_INDEX)))
                return luaL_error(L,"iterator does not track a flat index");
            if(flags & LN_ITER_BUFFERED)return luaL_error(L,"buffered seeks require iterindex");
            ln_intp index=checked_position(L,3,plan->size);
            for(int i=0;i<plan->nd;i++) {
                int axis=flags & LN_ITER_F_INDEX?i:plan->nd-1-i;
                coordinates[axis]=index%plan->shape[axis];
                index/=plan->shape[axis];
            }
        } else return luaL_error(L,"iterator property is read-only");
        position=ln_iterator_position(plan,coordinates);
    }
    if(position<iter->range_start || position>=iter->range_stop)
        return luaL_error(L,"index is outside the iterator range");
    load_chunk(L,iter,position,iter->range_stop,SEEK_CHUNK);
    reset_descendants(L,1,iter,plan,position,iter->range_stop);
    iter->position=position;
    iter->started=0;
    return 0;
}

static int iterator_len(lua_State *L)
{
    lua_pushinteger(L,open_iterator(L)->plan.count);
    return 1;
}

typedef struct named_flag {const char *name;unsigned flag;} named_flag;

static unsigned read_flags(lua_State *L,int index,const named_flag *known)
{
    index=lua_absindex(L,index);
    luaL_checktype(L,index,LUA_TTABLE);
    size_t count=lua_rawlen(L,index);
    unsigned flags=0;
    for(size_t i=1;i<=count;i++) {
        lua_rawgeti(L,index,(lua_Integer)i);
        size_t length;
        const char *name=lua_type(L,-1)==LUA_TSTRING?lua_tolstring(L,-1,&length):NULL;
        if(!name || strlen(name)!=length)luaL_error(L,"iterator flags must be strings");
        const named_flag *match=known;
        while(match->name && strcmp(match->name,name))match++;
        if(!match->name)luaL_error(L,"unsupported iterator flag: %s",name);
        flags|=match->flag;
        lua_pop(L,1);
    }
    return flags;
}

static void read_mapping(lua_State *L,int index,const ln_array *op,int *axes,int *rank)
{
    index=lua_absindex(L,index);
    luaL_checktype(L,index,LUA_TTABLE);
    size_t nd=lua_rawlen(L,index);
    if(nd>LN_MAXDIMS || (*rank>=0 && nd!=(size_t)*rank))
        luaL_error(L,"operand axis mappings must match the iterator rank");
    *rank=(int)nd;
    for(size_t d=0;d<nd;d++) {
        lua_rawgeti(L,index,(lua_Integer)d+1);
        if(!lua_isinteger(L,-1))luaL_error(L,"operand axes must be Lua integers");
        lua_Integer axis=lua_tointegerx(L,-1,NULL);
        if(axis<0) {
            if(!op || axis < -op->nd)luaL_error(L,"operand axis out of range");
            axis+=op->nd+1;
        }
        if(axis>(op?op->nd:(int)nd))luaL_error(L,"operand axis out of range");
        axes[d]=(int)axis-1;
        lua_pop(L,1);
    }
}

int ln_lua_iterator(lua_State *L)
{
    static const named_flag iterator_flags[]={
        {"external_loop",LN_ITER_EXTERNAL_LOOP},{"multi_index",LN_ITER_MULTI_INDEX},
        {"c_index",LN_ITER_C_INDEX},{"f_index",LN_ITER_F_INDEX},
        {"zerosize_ok",LN_ITER_ZEROSIZE_OK},{"reduce_ok",LN_ITER_REDUCE_OK},
        {"ranged",LN_ITER_RANGED},
        {"copy_if_overlap",LN_ITER_COPY_IF_OVERLAP},
        {"buffered",LN_ITER_BUFFERED},{"grow_inner",LN_ITER_GROW_INNER},
        {"delay_bufalloc",LN_ITER_DELAY_BUFALLOC},
        {"refs_ok",0},{"common_dtype",0},{NULL,0}
    };
    static const named_flag operand_flags[]={
        {"readonly",LN_ITER_READONLY},{"readwrite",LN_ITER_READWRITE},
        {"writeonly",LN_ITER_WRITEONLY},{"no_broadcast",LN_ITER_NO_BROADCAST},
        {"aligned",LN_ITER_ALIGNED},{"allocate",LN_ITER_ALLOCATE},
        {"copy",LN_ITER_COPY},{"updateifcopy",LN_ITER_UPDATEIFCOPY},
        {"overlap_assume_elementwise",LN_ITER_OVERLAP_ASSUME_ELEMENTWISE},
        {"contig",LN_ITER_CONTIG},
        {"arraymask",LN_ITER_ARRAYMASK},{"writemasked",LN_ITER_WRITEMASKED},
        {"nbo",LN_ITER_NATIVE_ORDER},
        {"nbo",0},{"nosubtype",0},{NULL,0}
    };
    luaL_checktype(L,1,LUA_TTABLE);
    size_t count=lua_rawlen(L,1);
    if(!count || count>LN_ITER_MAX_OPERANDS)return luaL_error(L,"invalid iterator operand count");
    size_t length;
    const char *order=luaL_checklstring(L,2,&length);
    if(length!=1 || !strchr("CAFK",order[0]) || !order[0])return luaL_error(L,"invalid iterator order");
    unsigned flags=read_flags(L,3,iterator_flags);
    luaL_checktype(L,4,LUA_TTABLE);
    const ln_array *operands[LN_ITER_MAX_OPERANDS];
    unsigned permissions[LN_ITER_MAX_OPERANDS];
    int axis_data[LN_ITER_MAX_OPERANDS][LN_MAXDIMS];
    const int *axes[LN_ITER_MAX_OPERANDS]={0};
    const ln_dtype *dtypes[LN_ITER_MAX_OPERANDS]={0};
    ln_intp shape[LN_MAXDIMS];
    ln_iterator_request request={.order=order[0],.flags=flags,.nd=-1,.axes=axes,.dtypes=dtypes};
    const char *casting=luaL_checklstring(L,8,&length);
    if(strlen(casting)!=length || ln_parse_casting(casting,&request.casting)<0)
        return luaL_error(L,"invalid iterator casting rule");
    lua_Integer buffer_size=luaL_checkinteger(L,9);
    if(buffer_size>INTPTR_MAX)return luaL_error(L,"iterator buffer size exceeds the native range");
    request.buffer_size=buffer_size>0?(ln_intp)buffer_size:0;
    if(lua_type(L,6)==LUA_TTABLE) {
        ln_lua_shape(L,6,shape,&request.nd);
        request.shape=shape;
    }
    for(size_t i=0;i<count;i++) {
        lua_rawgeti(L,1,(lua_Integer)i+1);
        operands[i]=ln_lua_test_array(L,-1);
        if(!operands[i] && (lua_type(L,-1)!=LUA_TBOOLEAN || lua_toboolean(L,-1)))
            return luaL_error(L,"iterator operand must be an ndarray or an allocated output");
        lua_pop(L,1);
        lua_rawgeti(L,4,(lua_Integer)i+1);
        permissions[i]=read_flags(L,-1,operand_flags);
        lua_pop(L,1);
        if(lua_type(L,5)==LUA_TTABLE) {
            lua_rawgeti(L,5,(lua_Integer)i+1);
            if(lua_type(L,-1)==LUA_TTABLE) {
                read_mapping(L,-1,operands[i],axis_data[i],&request.nd);
                axes[i]=axis_data[i];
            }
            lua_pop(L,1);
        }
        lua_rawgeti(L,7,(lua_Integer)i+1);
        if(lua_type(L,-1)!=LUA_TBOOLEAN)dtypes[i]=ln_lua_check_dtype(L,-1);
        lua_pop(L,1);
    }
    if(luaL_newmetatable(L,ITERATOR_MT)) {
        static const luaL_Reg metamethods[]={
            {"__index",iterator_index},{"__newindex",iterator_set},{"__len",iterator_len},
            {"__call",next_values},{"__close",close_iterator},{"__gc",collect_iterator},{NULL,NULL}
        };
        luaL_setfuncs(L,metamethods,0);
        lua_pushboolean(L,0);
        lua_setfield(L,-2,"__metatable");
    }
    lua_pop(L,1);
    lua_iterator *iter=lua_newuserdatauv(L,sizeof *iter,3);
    memset(iter,0,sizeof *iter);
    luaL_setmetatable(L,ITERATOR_MT);
    lua_pushvalue(L,1);
    lua_setiuservalue(L,-2,1);
    ln_error err={0};
    if(ln_iterator_initialize(&iter->plan,(int)count,operands,permissions,&request,&err)<0) {
        ln_iterator_destroy(&iter->plan);
        return ln_lua_fail(L,&err);
    }
    iter->range_stop=iter->plan.size;
    if(!(iter->plan.flags & LN_ITER_DELAY_BUFALLOC))
        load_chunk(L,iter,0,iter->range_stop,RESTART_CHUNK);
    if(ln_lua_iterator_outputs(L,-1,1,&iter->plan,&err)<0)return ln_lua_fail(L,&err);
    iter->active=1;
    return 1;
}
