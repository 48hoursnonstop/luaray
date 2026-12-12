#include "ln_philox.h"
#include <string.h>

/* Philox4x64-10, as used in NumPy random/src/philox. The counter is
 * least-significant word first. See third_party/philox/LICENSE.md. */
static void add_blocks(ln_philox *s, const uint64_t blocks[4])
{
    uint64_t carry = 0;
    for (int i=0; i<4; ++i) {
        __uint128_t sum = (__uint128_t)s->counter[i] + blocks[i] + carry;
        s->counter[i] = (uint64_t)sum;
        carry = (uint64_t)(sum >> 64);
    }
}

void ln_philox_advance(ln_philox *s, const uint64_t blocks[4])
{
    add_blocks(s,blocks);
    memset(s->buffer,0,sizeof(s->buffer));
    s->pos = 4;
}

uint64_t ln_philox_next(ln_philox *s)
{
    if (s->pos == 4) {
        static const uint64_t one[4] = {1};
        add_blocks(s,one);
        uint64_t x = s->counter[0], y = s->counter[1];
        uint64_t z = s->counter[2], w = s->counter[3];
        uint64_t a = s->key[0], b = s->key[1];
        for (int round=0; round<10; ++round) {
            __uint128_t left = (__uint128_t)x * UINT64_C(0xd2e7470ee14c6c93);
            __uint128_t right = (__uint128_t)z * UINT64_C(0xca5a826395121157);
            x = (uint64_t)(right >> 64) ^ y ^ a;
            z = (uint64_t)(left >> 64) ^ w ^ b;
            y = (uint64_t)right;
            w = (uint64_t)left;
            a += UINT64_C(0x9e3779b97f4a7c15);
            b += UINT64_C(0xbb67ae8584caa73b);
        }
        s->buffer[0]=x; s->buffer[1]=y; s->buffer[2]=z; s->buffer[3]=w;
        s->pos = 0;
    }
    return s->buffer[s->pos++];
}
