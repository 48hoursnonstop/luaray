#ifndef LUARAY_BUSDAY_H
#define LUARAY_BUSDAY_H

#include "ln_core.h"

/* Date operands and holidays use native datetime64[D] ticks. The holiday
 * vector is sorted, unique and filtered by the supplied seven-day weekmask. */
ln_array *ln_busday_count(const ln_array *start, const ln_array *end,
                          const ln_array *weekmask, const ln_array *holidays,
                          ln_error *err);

typedef enum ln_busday_roll {
    LN_BUSDAY_RAISE,
    LN_BUSDAY_NAT,
    LN_BUSDAY_FOLLOWING,
    LN_BUSDAY_PRECEDING,
    LN_BUSDAY_MODIFIEDFOLLOWING,
    LN_BUSDAY_MODIFIEDPRECEDING
} ln_busday_roll;

ln_array *ln_busday_offset(const ln_array *dates, const ln_array *offsets,
                           const ln_array *weekmask, const ln_array *holidays,
                           ln_busday_roll roll, ln_error *err);

#endif
