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

## Spawn child streams

`rng:spawn(count)` returns a Lua list of independent PCG64 generators.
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
