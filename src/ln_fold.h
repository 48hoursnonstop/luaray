#ifndef LUARAY_FOLD_H
#define LUARAY_FOLD_H

#include "ln_ufunc.h"

typedef enum { LN_NO_IDENTITY, LN_ZERO_IDENTITY, LN_NEG_INF_IDENTITY } ln_fold_identity;
typedef struct {
    const char *name;
    ln_reduce_op op;
    ln_fold_identity identity;
    int reorderable;
} ln_fold_spec;

const ln_fold_spec *ln_fold_spec_for(ln_reduce_op op);
const ln_fold_spec *ln_fold_by_name(const char *name);
int ln_fold_resolve(const ln_fold_spec *spec, const ln_array *input,
                    const ln_dtype *requested, const ln_dtype *out,
                    ln_ufunc_resolution *plan, ln_error *err);
#endif
