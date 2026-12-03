#ifndef LUARAY_TRUTH_H
#define LUARAY_TRUTH_H
#include "ln_core.h"
#ifdef __cplusplus
extern "C" {
#endif
enum { LN_TRUTH_ANY, LN_TRUTH_ALL, LN_TRUTH_COUNT, LN_TRUTH_XOR };
/* Native logical reductions.
 * Axis flags are zero-based internally; where is broadcast over the input.
 * Always compute into a fresh array before copying to out (alias-safe). */
ln_array *ln_truth_reduce(const ln_array *input, const uint8_t *axis_flags,
    int keepdims, const ln_array *where, int kind, ln_array *out, ln_error *err);
ln_array *ln_truth_reduce_seeded(const ln_array *input, const uint8_t *axis_flags,
    int keepdims, const ln_array *where, int kind, int initial, ln_array *out, ln_error *err);
#ifdef __cplusplus
}
#endif
#endif
