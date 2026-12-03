#ifndef LUARAY_MEMMAP_H
#define LUARAY_MEMMAP_H

#include "ln_core.h"

typedef enum ln_mapping_mode {
    LN_MAP_READ,
    LN_MAP_SHARED,
    LN_MAP_CREATE,
    LN_MAP_PRIVATE
} ln_mapping_mode;

typedef struct ln_memmap_info {
    const char *filename;
    ln_intp offset;
    ln_mapping_mode mode;
} ln_memmap_info;

/* A negative rank requests a flat shape inferred from the file size. */
ln_array *ln_memmap_open(const char *path, const ln_dtype *dtype,
                        ln_mapping_mode mode, ln_intp offset,
                        int ndim, const ln_intp *shape, int fortran,
                        ln_error *err);
/* Mapping lifetime is independent of the borrowed file descriptor. */
ln_array *ln_memmap_from_fd(int fd, const char *filename, const ln_dtype *dtype,
                           ln_mapping_mode mode, ln_intp offset,
                           int ndim, const ln_intp *shape, int fortran,
                           int extend, ln_error *err);
const ln_memmap_info *ln_memmap_get_info(const ln_array *array);
int ln_memmap_flush(const ln_array *array, ln_error *err);

#endif
