---
docs_examples: true
---
# Random generators

Create a PCG64 generator with `lr.random.default_rng(seed)`. Each generator
keeps its own state. Pass the same seed and make the same calls to reproduce a
sequence in the same LuaRay version. Generator methods use Lua's `:` syntax.

```lua
local lr = require("luaray")
local rng = lr.random.default_rng(42)
local samples = rng:random({2, 3})
local replay = lr.random.default_rng(42)
assert(lr.array_equal(samples, replay:random({2, 3})))
```

Use a nonnegative Lua integer or a list of nonnegative Lua integers
as the seed. LuaRay splits each integer into low and high 32-bit words
as needed, then mixes the full sequence. The generator retains a
snapshot of the entropy for its child streams.

```lua
local mixed = lr.random.default_rng({0, 5, 4294967297, 7, 2})
assert(mixed:raw_hex() == "ec9d7381db6e94d4")
```

## Poisson sampling

`rng:poisson(lam, size)` accepts finite `lam` values from 0 to
`1e12` inclusive. For reproducible streams, use NumPy 2.5.5 as the
reference. NumPy 2.6.0rc1 changes how probabilities are computed for
large means, which can also change `negative_binomial` samples.

## Spawn child streams

`rng:spawn(count)` returns a Lua list of independent generators using the parent's bit generator algorithm.
Repeated calls take successive child keys, and each child can spawn
its own streams. Spawning leaves the parent’s draw position intact.
Use `rng:reseed(seed)` to start a fresh tree and draw stream.

```lua
local parent = lr.random.default_rng(42)
local children = parent:spawn(2)
assert(children[1]:raw_hex() == "eaafbebf7f55d256")
assert(children[2]:raw_hex() == "77ad79cb131f4097")
assert(parent:raw_hex() == lr.random.default_rng(42):raw_hex())
```

## Build a SeedSequence

`lr.random.SeedSequence(entropy, options)` exposes the entropy pool
and reproducible state words. It accepts a seed integer, a list of
nonnegative integers, or omitted entropy to draw it from the operating
system. Options include `pool_size`, `spawn_key` and
`n_children_spawned`. `:generate_state(count, dtype)` returns
uint32 words by default and also accepts `"uint64"`.
`:spawn(count)` extends the key and returns child sequences.

```lua
local seq = lr.random.SeedSequence(42)
assert(lr.array_equal(seq:generate_state(4),
    {3444837047, 2669555309, 2046530742, 3581440988}))
local child = seq:spawn(1)[1]
assert(child.spawn_key[1] == 0)
```

Pass a SeedSequence to `lr.random.default_rng` or `rng:reseed` to
use its current pool. Generators constructed from the same sequence
start at the same draw position and share its child counter.
Passing an existing generator to `default_rng` returns that generator.

```lua
local seq = lr.random.SeedSequence(42)
local rng = lr.random.default_rng(seq)
assert(rng:raw_hex() == lr.random.default_rng(42):raw_hex())
seq:spawn(1)
assert(rng:spawn(1)[1]:raw_hex() == "77ad79cb131f4097")
assert(seq.n_children_spawned == 2)
```

## Work with raw PCG64 draws

`lr.random.PCG64(seed)` creates a bit generator. Use
`lr.random.Generator(bits)` or `lr.random.default_rng(bits)` to draw
from the same stream. Each LuaRay stream has one generator
object, available with either constructor, and `rng.bit_generator`
returns the bit generator.

`bits:random_raw(size, output)` returns a uint64 ndarray. Omitting
the size gives a rank-zero array that keeps all 64 bits.
Pass `false` as the second argument to discard the requested draws.
Raw draws preserve the cached uint32 word used by float32 sampling.

```lua
local bits = lr.random.PCG64(42)
local rng = lr.random.Generator(bits)
assert(rng.bit_generator == bits)
local raw = bits:random_raw({2, 3})
assert(raw.dtype == "uint64" and raw.size == 6)
```

Read and assign `bits.state` to checkpoint a stream. The nested
`state.state` and `state.inc` fields are 32-digit hexadecimal strings
that retain all 128 bits. The table also includes `bit_generator`,
`has_uint32` and `uinteger` for the cached draw.

`:advance(delta)` accepts a signed Lua integer or a hexadecimal string
such as `"0x10000000000000000"`. A minus sign rewinds by the given
offset. Advancement resets the cached uint32 word.

```lua
local bits = lr.random.PCG64(42)
local saved = bits.state
local word = bits:raw_hex()
bits.state = saved
assert(bits:raw_hex() == word)
bits:advance(-1)
assert(bits:raw_hex() == word)
```

Use `bits:jumped(jumps)` to make a new bit generator advanced by
the PCG64 jump distance. The default is one jump. The method accepts
the same integer and hexadecimal formats as `:advance()`. It leaves
the source’s draw position and cached word intact.

Use `bits.seed_seq` to inspect the SeedSequence associated with the
stream. Its counter reflects children spawned through either object.
Reading the property leaves the bit generator’s numerical state
and cached word intact.

```lua
local bits = lr.random.PCG64(42)
local seq = bits.seed_seq
bits:spawn(2)
assert(seq.entropy == 42 and seq.n_children_spawned == 2)
```

### PCG64DXSM

`lr.random.PCG64DXSM(seed)` selects the DXSM output function and
64-bit step multiplier. Both classes accept the same seed formats and
provide the methods above. Spawned and jumped streams retain the
algorithm. Restore a snapshot on a stream of the matching class.

```lua
local bits = lr.random.PCG64DXSM(42)
assert(bits.state.bit_generator == "PCG64DXSM")
assert(bits:raw_hex() == "ab1c50338e63481d")
```

## Use SFC64

`lr.random.SFC64(seed)` selects the Small Fast Chaotic generator. A seed
or a `SeedSequence` initializes three words, a counter and twelve warm-up
steps. Save the entire state to reproduce a sequence of mixed draws.

```lua
local lr = require("luaray")
local bits = lr.random.SFC64(42)
local rng = lr.random.Generator(bits)
assert(bits:raw_hex() == "87a9e37f3ed2c19d")
rng:random(1, "float32")
local snapshot = bits.state
local sample = rng:random(5, "float32")
bits.state = snapshot
assert(lr.array_equal(sample, rng:random(5, "float32")))
```

The snapshot contains the four-word `uint64` array `state.state` and the
cached half-word fields `has_uint32` and `uinteger`. Modifying the snapshot
leaves the generator unchanged until you assign it back. Use `bits:spawn(n)`
for child streams. SFC64 has no advance or jump method. Discarding raw draws
with `bits:random_raw(n, false)` takes time proportional to `n`.

## Replay a Philox stream

Philox generates four 64-bit words per counter increment. Save `bits.state`
to resume a stream partway through a block. The snapshot also includes the
unused half of a word after an odd number of 32-bit draws.

```lua
local bits = lr.random.Philox(42)
local rng = lr.random.Generator(bits)
rng:random(1, "float32")
local saved = bits.state
local draws = rng:random(7, "float32")
bits.state = saved
assert(lr.array_equal(draws, rng:random(7, "float32")))

local keyed = lr.random.Philox(nil, {key=9, counter=15})
assert(keyed:raw_hex() == "e6e7c0d9e4bc8aa1")
local next_block = lr.random.Philox(42):advance(1)
local control = lr.random.Philox(42)
control:random_raw(4, false)
assert(control:raw_hex() == next_block:raw_hex())
```

Use a seed or a `SeedSequence` to spawn child streams. A direct key requires
a nil seed. In this mode `bits.seed_seq` is nil and `bits:spawn(n)` raises an
error. You can set the initial counter in either mode. Keys and counters
accept nonnegative Lua integers. For larger values pass a one-dimensional
`uint64` array, least significant word first. A key has two words and a
counter has four.

`bits:advance(n)` moves the current counter by **n blocks** modulo 2²⁵⁶.
It discards buffered values even when n is zero. Use a signed integer or
a four-word array. `bits:jumped(n)` returns a separate stream offset by
n × 2¹²⁸ blocks and leaves the original stream unchanged. The default is one jump.

## Sample bounded integers

`integers(low, high, size, dtype, endpoint)` includes `low` and excludes
`high` by default. Set `endpoint` to `true` to include both. Pass a shape
table for an ndarray or omit size for a scalar draw.

```lua
local dice = rng:integers(1, 7, {10}, "int32")
for _, face in ipairs(dice:tolist()) do
  assert(face >= 1 and face <= 6)
end
```

Search the [API inventory](api_inventory.md) for `numpy.random.Generator`
to look up distribution and sampling methods. See [numerical portability](portability.md)
for the effect of floating-point math on sampled values.
