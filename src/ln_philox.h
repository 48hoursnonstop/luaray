#ifndef LUARAY_PHILOX_H
#define LUARAY_PHILOX_H
#include <stdint.h>

typedef struct {
    uint64_t counter[4], key[2], buffer[4];
    int pos;
} ln_philox;

uint64_t ln_philox_next(ln_philox *stream);
void ln_philox_advance(ln_philox *stream, const uint64_t blocks[4]);
#endif
