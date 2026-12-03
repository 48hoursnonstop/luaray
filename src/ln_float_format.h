#ifndef LUARAY_FLOAT_FORMAT_H
#define LUARAY_FLOAT_FORMAT_H
#include <stddef.h>
/* NumPy2.5.3 scalar str precision/cutoffs; component omits a trailing .0.
 * Copies from unaligned input into caller-owned output. Returns length or -1.
 * Supported type numbers: HALF/FLOAT/DOUBLE/LONGDOUBLE. No interpreter API. */
int ln_float_format(const char *src,int type_num,int component,char *buf,size_t cap);

enum { LN_FLOAT_FORMAT_CAPACITY = 16384, LN_FLOAT_FORMAT_MAX_OPTION = 4096 };

typedef struct {
    int scientific, unique, fractional, sign;
    int precision, min_digits, pad_left, pad_right, exp_digits;
    char trim;
} ln_float_format_options;

/* Omitted numeric options are -1. Caller supplies a format capacity buffer
 * to cover even subnormal long doubles and padded output. */
int ln_float_format_explicit(const char *src, int type_num,
                             const ln_float_format_options *options,
                             char *buf, size_t cap);
#endif
