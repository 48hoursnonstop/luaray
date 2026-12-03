#define _POSIX_C_SOURCE 200809L
#include "ln_memmap.h"

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct file_mapping {
    ln_memmap_info info;
    size_t length;
    char path[];
} file_mapping;

static ln_array *invalid(ln_error *err, const char *message)
{
    if (err) {
        snprintf(err->message, sizeof(err->message), "%s", message);
        err->kind = LN_ERROR_VALUE;
    }
    return NULL;
}

static void system_error(ln_error *err, const char *action, int error)
{
    if (err) snprintf(err->message, sizeof(err->message), "%s: %s", action, strerror(error));
}

static void release_mapping(void *address, void *opaque)
{
    file_mapping *mapping = opaque;
    munmap(address, mapping->length);
    free(mapping);
}

static const file_mapping *mapping_of(const ln_array *array)
{
    if (!array || !array->owner || array->owner->release != release_mapping)
        return NULL;
    return array->owner->context;
}

const ln_memmap_info *ln_memmap_get_info(const ln_array *array)
{
    const file_mapping *mapping = mapping_of(array);
    return mapping ? &mapping->info : NULL;
}

static int representable_offset(ln_intp value)
{
    off_t converted = (off_t)value;
    return converted >= 0 && (uintmax_t)converted == (uintmax_t)value;
}

static ln_array *map_file(const char *path, int fd, const char *filename,
                          const ln_dtype *dtype, ln_mapping_mode mode,
                          ln_intp offset, int ndim, const ln_intp *shape,
                          int fortran, int extend, ln_error *err)
{
    if ((!path && fd < 0) || !dtype || !dtype->elsize || dtype->elsize > (size_t)INTPTR_MAX ||
        ndim < -1 || ndim > LN_MAXDIMS || (ndim > 0 && !shape) ||
        offset < 0 || mode < LN_MAP_READ || mode > LN_MAP_PRIVATE)
        return invalid(err, "invalid memory mapping options");
    if (mode == LN_MAP_CREATE && ndim < 0)
        return invalid(err, "shape is required when creating a mapped file");

    ln_intp itemsize = (ln_intp)dtype->elsize;
    ln_intp bytes = -1, end = offset;
    if (ndim >= 0) {
        ln_intp span = itemsize;
        int empty = 0;
        for (int i = 0; i < ndim; i++) {
            if (shape[i] < 0) return invalid(err, "negative memory mapping dimension");
            if (!shape[i]) empty = 1;
            if (shape[i] && ln_mul_sizes_with_overflow(&span, span, shape[i]))
                return invalid(err, "memory mapping shape is too large");
        }
        bytes = empty ? 0 : span;
        if (bytes > INTPTR_MAX - offset)
            return invalid(err, "memory mapping byte range is too large");
        end += bytes;
    }
    if (!representable_offset(end)) return invalid(err, "map offset exceeds platform range");

    long page_size = sysconf(_SC_PAGE_SIZE);
    if (page_size <= 0 || (uintmax_t)page_size > INTPTR_MAX)
        return invalid(err, "invalid platform page size");
    ln_intp page = (ln_intp)page_size;
    int shared_write = mode == LN_MAP_SHARED || mode == LN_MAP_CREATE;
    size_t path_length = filename ? strlen(filename) : 0;
    if (path_length >= SIZE_MAX - sizeof(file_mapping))
        return invalid(err, "memory mapping path is too long");
    file_mapping *mapping = malloc(sizeof(*mapping) + path_length + 1);
    if (!mapping) {
        if (err) err->kind = LN_ERROR_MEMORY;
        system_error(err, "allocate memory mapping metadata", ENOMEM);
        return NULL;
    }
    if (filename) memcpy(mapping->path, filename, path_length + 1);
    mapping->info = (ln_memmap_info){filename ? mapping->path : NULL,offset,mode};

    if (path) {
        int flags = O_CLOEXEC | (shared_write ? O_RDWR : O_RDONLY);
        if (mode == LN_MAP_CREATE) flags |= O_CREAT;
        fd = open(path, flags, 0666);
        if (fd < 0) {
            system_error(err, "open mapped file", errno);
            free(mapping);
            return NULL;
        }
    }

    struct stat st;
    if (fstat(fd, &st) < 0) {
        system_error(err, "inspect mapped file", errno);
        goto fail_file;
    }
    if (!S_ISREG(st.st_mode) || st.st_size < 0 || (uintmax_t)st.st_size > INTPTR_MAX) {
        invalid(err, "mapping requires a regular file within the platform size range");
        goto fail_file;
    }
    ln_intp file_size = (ln_intp)st.st_size;
    if (path && mode == LN_MAP_CREATE) {
        if (ftruncate(fd, 0) < 0) {
            system_error(err, "truncate mapped file", errno);
            goto fail_file;
        }
        file_size = 0;
    }
    ln_intp flat_length;
    if (ndim < 0) {
        if (offset > file_size || (file_size - offset) % itemsize) {
            invalid(err, "remaining file bytes must span complete array elements");
            goto fail_file;
        }
        bytes = file_size - offset;
        flat_length = bytes / itemsize;
        shape = &flat_length;
        ndim = 1;
        end = file_size;
    }

    if (shared_write) {
        if (!end) end = 1;
        if (end > file_size) {
            if (!extend) {
                invalid(err, "mapping exceeds the existing file payload");
                goto fail_file;
            }
            if (ftruncate(fd, (off_t)end) < 0) {
                system_error(err, "extend mapped file", errno);
                goto fail_file;
            }
        }
    }
    else {
        if (end > file_size || !file_size) {
            invalid(err, "memory mapping exceeds the available file bytes");
            goto fail_file;
        }
        if (!end) end = file_size;
    }

    ln_intp start = offset - offset % page;
    if (start == end) start -= page;
    mapping->length = (size_t)(end - start);
    int writeable = mode != LN_MAP_READ;
    void *address = mmap(NULL, mapping->length,
                         PROT_READ | (writeable ? PROT_WRITE : 0),
                         mode == LN_MAP_PRIVATE ? MAP_PRIVATE : MAP_SHARED,
                         fd, (off_t)start);
    if (address == MAP_FAILED) {
        system_error(err, "map file", errno);
        goto fail_file;
    }
    if (path) close(fd);

    ln_array *storage = ln_array_from_buffer(address, mapping->length, dtype,
        bytes / itemsize, offset - start, writeable, release_mapping, mapping, err);
    if (!storage) {
        release_mapping(address, mapping);
        return NULL;
    }
    ln_intp strides[LN_MAXDIMS];
    int layout = fortran ? LN_ARRAY_F_CONTIGUOUS : LN_ARRAY_C_CONTIGUOUS;
    ln_array_fill_strides(strides, shape, ndim, dtype->elsize, layout, &layout);
    ln_array *array = ln_array_view(storage, ndim, shape, strides, storage->data, err);
    ln_array_free(storage);
    return array;

fail_file:
    if (path) close(fd);
    free(mapping);
    return NULL;
}

ln_array *ln_memmap_open(const char *path, const ln_dtype *dtype,
                        ln_mapping_mode mode, ln_intp offset,
                        int ndim, const ln_intp *shape, int fortran,
                        ln_error *err)
{
    return map_file(path,-1,path,dtype,mode,offset,ndim,shape,fortran,1,err);
}

ln_array *ln_memmap_from_fd(int fd, const char *filename, const ln_dtype *dtype,
                           ln_mapping_mode mode, ln_intp offset,
                           int ndim, const ln_intp *shape, int fortran,
                           int extend, ln_error *err)
{
    return map_file(NULL,fd,filename,dtype,mode,offset,ndim,shape,fortran,extend,err);
}

int ln_memmap_flush(const ln_array *array, ln_error *err)
{
    const file_mapping *mapping = mapping_of(array);
    if (!mapping) {
        invalid(err, "flush requires a memory-mapped array");
        return -1;
    }
    ln_mapping_mode mode = mapping->info.mode;
    if ((mode == LN_MAP_SHARED || mode == LN_MAP_CREATE) &&
        msync(array->owner->ptr, mapping->length, MS_SYNC) < 0) {
        system_error(err, "flush mapped file", errno);
        return -1;
    }
    return 0;
}
