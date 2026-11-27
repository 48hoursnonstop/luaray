#include "lua_iterator_writeback.h"
#include "lua_array_api.h"
#include "ln_write.h"

#include <stdio.h>
#include <string.h>

#define WRITEBACK_MT "luaray.iterator_writeback"

typedef struct writeback_entry {
    ln_array *destination,*source;
    int was_owner;
} writeback_entry;

typedef struct writeback_state {
    int count,armed;
    writeback_entry entries[LN_ITER_MAX_OPERANDS];
} writeback_state;

static ln_array *pin(const ln_array *array,ln_error *err)
{
    return ln_array_view(array,array->nd,array->dimensions,array->strides,array->data,err);
}

static ln_array *read_head(lua_State *L,int table,int index)
{
    lua_rawgeti(L,table,index);
    ln_array *head=ln_lua_test_array(L,-1);
    lua_pop(L,1);
    return head;
}

static int settle(lua_State *L,int index,writeback_state *state,ln_error *err)
{
    int status=0;
    index=lua_absindex(L,index);
    if(state->armed) {
        ln_array *staged[LN_ITER_MAX_OPERANDS]={0};
        /* Resolve every potentially failing cast before mutating a target. */
        for(int i=0;i<state->count;i++) {
            writeback_entry *entry=&state->entries[i];
            staged[i]=ln_array_new_keeporder(entry->destination,entry->destination->descr,err);
            if(!staged[i] || ln_array_copyto(staged[i],entry->source,NULL,1,LN_UNSAFE_CASTING,err)<0) {
                status=-1;
                break;
            }
        }
        for(int i=0;status==0 && i<state->count;i++)
            status=ln_array_copyto(state->entries[i].destination,staged[i],NULL,1,LN_NO_CASTING,err);
        lua_getiuservalue(L,index,1);
        for(int i=0;i<state->count;i++) {
            writeback_entry *entry=&state->entries[i];
            ln_array *destination=read_head(L,-1,2*i+1);
            ln_array *source=read_head(L,-1,2*i+2);
            if(destination) {
                destination->flags&=~LN_ARRAY_WRITEBACK_LOCKED;
                destination->flags|=LN_ARRAY_WRITEABLE;
            }
            if(entry->was_owner)entry->destination->owner->root_writeable=1;
            if(source)source->flags&=~LN_ARRAY_WRITEBACKIFCOPY;
            ln_array_free(staged[i]);
        }
        lua_pop(L,1);
        state->armed=0;
    }
    for(int i=0;i<state->count;i++) {
        ln_array_free(state->entries[i].destination);
        ln_array_free(state->entries[i].source);
    }
    state->count=0;
    lua_pushnil(L);
    lua_setiuservalue(L,index,1);
    return status;
}

static int collect_writeback(lua_State *L)
{
    writeback_state *state=luaL_checkudata(L,1,WRITEBACK_MT);
    ln_error err={0};
    (void)settle(L,1,state,&err);
    return 0;
}

int ln_lua_iterator_writeback(lua_State *L,int cursor,ln_error *err)
{
    int status=0;
    if(lua_getiuservalue(L,cursor,2)==LUA_TUSERDATA) {
        writeback_state *state=luaL_checkudata(L,-1,WRITEBACK_MT);
        status=settle(L,-1,state,err);
    }
    lua_pop(L,1);
    return status;
}

static int prepare(lua_State *L,int operand_table,const ln_iterator *plan,ln_error *err)
{
    if(luaL_newmetatable(L,WRITEBACK_MT)) {
        lua_pushcfunction(L,collect_writeback);
        lua_setfield(L,-2,"__gc");
    }
    lua_pop(L,1);
    writeback_state *state=lua_newuserdatauv(L,sizeof *state,1);
    memset(state,0,sizeof *state);
    luaL_setmetatable(L,WRITEBACK_MT);
    lua_createtable(L,2*plan->count,0);
    int heads=lua_absindex(L,-1);
    for(int i=0;i<plan->count;i++)if(plan->writeback[i]) {
        lua_rawgeti(L,operand_table,i+1);
        ln_array *destination=ln_lua_test_array(L,-1);
        for(int j=0;j<state->count;j++)if(read_head(L,heads,2*j+1)==destination) {
            snprintf(err->message,sizeof err->message,"duplicate writable iterator source");
            return -1;
        }
        int n=state->count++;
        writeback_entry *entry=&state->entries[n];
        entry->was_owner=(destination->flags & LN_ARRAY_OWNDATA)!=0;
        lua_seti(L,heads,2*n+1);
        entry->destination=pin(destination,err);
        if(!entry->destination)return -1;
        entry->source=pin(plan->operands[i],err);
        if(!entry->source)return -1;
    }
    lua_setiuservalue(L,-2,1);
    return 0;
}

int ln_lua_iterator_outputs(lua_State *L,int cursor,int operand_table,
                            ln_iterator *plan,ln_error *err)
{
    cursor=lua_absindex(L,cursor);
    operand_table=lua_absindex(L,operand_table);
    int with_writeback=0;
    for(int i=0;i<plan->count;i++)with_writeback|=plan->writeback[i];
    writeback_state *state=NULL;
    int heads=0;
    if(with_writeback) {
        if(prepare(L,operand_table,plan,err)<0)return -1;
        state=luaL_checkudata(L,-1,WRITEBACK_MT);
        lua_pushvalue(L,-1);
        lua_setiuservalue(L,cursor,2);
        lua_getiuservalue(L,-1,1);
        heads=lua_absindex(L,-1);
    }
    int next_writeback=0;
    for(int i=0;i<plan->count;i++)if(plan->operands[i]->flags & LN_ARRAY_OWNDATA) {
        ln_array *output=plan->operands[i];
        ln_array *view=pin(output,err);
        if(!view)return -1;
        plan->operands[i]=view;
        ln_lua_push_array(L,output);
        if(plan->writeback[i]) {
            lua_pushvalue(L,-1);
            lua_seti(L,heads,2*next_writeback+2);
            next_writeback++;
        }
        lua_seti(L,operand_table,i+1);
    }
    if(state) {
        for(int i=0;i<state->count;i++) {
            ln_array *destination=read_head(L,heads,2*i+1);
            ln_array *source=read_head(L,heads,2*i+2);
            destination->flags&=~LN_ARRAY_WRITEABLE;
            destination->flags|=LN_ARRAY_WRITEBACK_LOCKED;
            if(state->entries[i].was_owner)destination->owner->root_writeable=0;
            source->flags|=LN_ARRAY_WRITEBACKIFCOPY;
        }
        state->armed=1;
        lua_pop(L,2);
    }
    return 0;
}
