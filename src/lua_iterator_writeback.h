#ifndef LUARAY_LUA_ITERATOR_WRITEBACK_H
#define LUARAY_LUA_ITERATOR_WRITEBACK_H

#include "lua_compat.h"
#include "ln_iterator.h"

/* Attach owned outputs and any shared writeback state to the cursor. The
 * operand table is private to this family of iterator copies. */
int ln_lua_iterator_outputs(lua_State *L,int cursor,int operand_table,
                            ln_iterator *plan,ln_error *err);
int ln_lua_iterator_writeback(lua_State *L,int cursor,ln_error *err);

#endif
