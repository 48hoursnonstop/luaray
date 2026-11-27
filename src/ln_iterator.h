#ifndef LUARAY_ITERATOR_H
#define LUARAY_ITERATOR_H

#include "ln_core.h"

#define LN_ITER_MAX_OPERANDS 64

enum ln_iter_flags {
    LN_ITER_EXTERNAL_LOOP = 1 << 0,
    LN_ITER_MULTI_INDEX   = 1 << 1,
    LN_ITER_C_INDEX       = 1 << 2,
    LN_ITER_F_INDEX       = 1 << 3,
    LN_ITER_ZEROSIZE_OK   = 1 << 4,
    LN_ITER_REDUCE_OK     = 1 << 5
};

enum ln_iter_operand_flags {
    LN_ITER_READONLY      = 1 << 0,
    LN_ITER_READWRITE     = 1 << 1,
    LN_ITER_WRITEONLY     = 1 << 2,
    LN_ITER_NO_BROADCAST  = 1 << 3,
    LN_ITER_ALIGNED       = 1 << 4
};

typedef struct ln_iterator {
    int count,nd,loop_nd;
    unsigned flags;
    ln_intp size;
    ln_intp shape[LN_MAXDIMS],loop_shape[LN_MAXDIMS];
    int axes[LN_MAXDIMS],reversed[LN_MAXDIMS];
    ln_array *operands[LN_ITER_MAX_OPERANDS];
    ln_intp strides[LN_ITER_MAX_OPERANDS][LN_MAXDIMS];
    ln_intp inner_stride[LN_ITER_MAX_OPERANDS];
} ln_iterator;

/* Initialize zeroed storage and retain an independent header for each operand.
 * Cleanup is required after either success or failure. */
int ln_iterator_initialize(ln_iterator *iter,int count,const ln_array *const *operands,
                           const unsigned *permissions,char order,unsigned flags,ln_error *err);
void ln_iterator_destroy(ln_iterator *iter);
void ln_iterator_coordinates(const ln_iterator *iter,ln_intp position,ln_intp *coordinates);
ln_intp ln_iterator_position(const ln_iterator *iter,const ln_intp *coordinates);
ln_array *ln_iterator_view(const ln_iterator *iter,int operand,
                           const ln_intp *coordinates,ln_error *err);

#endif
