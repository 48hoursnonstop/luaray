#ifndef LUARAY_ITERATOR_H
#define LUARAY_ITERATOR_H

#include "ln_core.h"
#include "ln_dtype_transfer.h"

#define LN_ITER_MAX_OPERANDS 64

enum ln_iter_flags {
    LN_ITER_EXTERNAL_LOOP = 1 << 0,
    LN_ITER_MULTI_INDEX   = 1 << 1,
    LN_ITER_C_INDEX       = 1 << 2,
    LN_ITER_F_INDEX       = 1 << 3,
    LN_ITER_ZEROSIZE_OK   = 1 << 4,
    LN_ITER_REDUCE_OK     = 1 << 5,
    LN_ITER_RANGED        = 1 << 6,
    LN_ITER_COPY_IF_OVERLAP = 1 << 7,
    LN_ITER_BUFFERED      = 1 << 8,
    LN_ITER_GROW_INNER    = 1 << 9,
    LN_ITER_DELAY_BUFALLOC = 1 << 10
};

enum ln_iter_operand_flags {
    LN_ITER_READONLY      = 1 << 0,
    LN_ITER_READWRITE     = 1 << 1,
    LN_ITER_WRITEONLY     = 1 << 2,
    LN_ITER_NO_BROADCAST  = 1 << 3,
    LN_ITER_ALIGNED       = 1 << 4,
    LN_ITER_ALLOCATE      = 1 << 5,
    LN_ITER_COPY          = 1 << 6,
    LN_ITER_UPDATEIFCOPY  = 1 << 7,
    LN_ITER_OVERLAP_ASSUME_ELEMENTWISE = 1 << 8,
    LN_ITER_CONTIG       = 1 << 9,
    LN_ITER_ARRAYMASK    = 1 << 10,
    LN_ITER_WRITEMASKED  = 1 << 11,
    LN_ITER_NATIVE_ORDER = 1 << 12
};

typedef struct ln_iterator_request {
    char order;
    unsigned flags;
    ln_casting casting;
    ln_intp buffer_size;
    int nd;                         /* -1 infers the rank from existing operands */
    const ln_intp *shape;            /* nonnegative dimensions are fixed */
    const int *const *axes;          /* NULL rows use right alignment; -1 inserts an axis */
    const ln_dtype *const *dtypes;   /* descriptor for each missing operand */
} ln_iterator_request;

typedef struct ln_iterator {
    int count,nd,loop_nd,mask_operand,buffer_grouped;
    unsigned flags;
    ln_intp size,buffer_size,buffer_capacity,buffer_core,buffer_span;
    ln_intp shape[LN_MAXDIMS],loop_shape[LN_MAXDIMS];
    int axes[LN_MAXDIMS],reversed[LN_MAXDIMS];
    int loop_axis[LN_MAXDIMS];
    ln_array *operands[LN_ITER_MAX_OPERANDS];
    const ln_dtype *dtypes[LN_ITER_MAX_OPERANDS];
    int readonly[LN_ITER_MAX_OPERANDS],writeonly[LN_ITER_MAX_OPERANDS];
    int contiguous[LN_ITER_MAX_OPERANDS];
    int writemasked[LN_ITER_MAX_OPERANDS];
    int reduction[LN_ITER_MAX_OPERANDS];
    int writeback[LN_ITER_MAX_OPERANDS];
    int deferred[LN_ITER_MAX_OPERANDS],buffered[LN_ITER_MAX_OPERANDS];
    int buffer_repeated[LN_ITER_MAX_OPERANDS];
    int buffer_repeat_axis[LN_ITER_MAX_OPERANDS];
    uint64_t used_axes[LN_ITER_MAX_OPERANDS];
    ln_intp origin[LN_ITER_MAX_OPERANDS];
    ln_intp strides[LN_ITER_MAX_OPERANDS][LN_MAXDIMS];
    ln_intp inner_stride[LN_ITER_MAX_OPERANDS];
    ln_intp outer_stride[LN_ITER_MAX_OPERANDS];
} ln_iterator;

/* Initialize zeroed storage and retain an independent header for each operand.
 * Cleanup is required after either success or failure. */
int ln_iterator_initialize(ln_iterator *iter,int count,const ln_array *const *operands,
                           const unsigned *permissions,const ln_iterator_request *request,
                           ln_error *err);
void ln_iterator_destroy(ln_iterator *iter);
int ln_iterator_remove_multi_index(ln_iterator *iter,ln_error *err);
int ln_iterator_remove_axis(ln_iterator *iter,int axis,ln_error *err);
void ln_iterator_coordinates(const ln_iterator *iter,ln_intp position,ln_intp *coordinates);
void ln_iterator_origins_at(const ln_iterator *iter,ln_intp position,
                            const ln_intp *origin,ln_intp *result);
ln_intp ln_iterator_position(const ln_iterator *iter,const ln_intp *coordinates);
ln_array *ln_iterator_view(const ln_iterator *iter,int operand,
                           const ln_intp *coordinates,ln_error *err);
ln_array *ln_iterator_full_view(const ln_iterator *iter,int operand,ln_error *err);
ln_intp ln_iterator_buffer_length(const ln_iterator *iter,ln_intp position,ln_intp stop);
ln_array *ln_iterator_buffer(const ln_iterator *iter,int operand,
                             ln_intp position,ln_intp length,const ln_array *previous,
                             ln_intp previous_position,ln_error *err);
int ln_iterator_flush(const ln_iterator *iter,ln_array *const *buffers,
                      const ln_array *mask,ln_intp position,ln_intp length,ln_error *err);

#endif
