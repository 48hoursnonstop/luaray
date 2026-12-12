#ifndef LUARAY_WORK_BUFFER_H
#define LUARAY_WORK_BUFFER_H

#include "ln_core.h"
#include <stdint.h>
#include <stdlib.h>

/* NumPy's extobj.c bounds the capacity in elements. Pure C calls retain
 * the default. A Lua binding installs its coroutine's value only while
 * executing a synchronous kernel, with no Lua API calls inside the scope. */
enum { LN_DEFAULT_BUFFER_SIZE = 8192, LN_MAX_BUFFER_SIZE = 10000000 };
extern _Thread_local ln_intp ln_work_buffer_size;

static inline void *ln_work_buffer_alloc(ln_intp count, size_t itemsize)
{
    size_t capacity = (size_t)(count < ln_work_buffer_size ? count : ln_work_buffer_size);
    if (!capacity || !itemsize) return malloc(1);
    return capacity <= SIZE_MAX / itemsize ? malloc(capacity * itemsize) : NULL;
}

#endif
