---
docs_examples: true
---

# Iterating over array values

`lr.ndenumerate(array)` yields an independent one-based coordinate
table and its value. It visits elements in logical C order, with the
last axis changing fastest. The traversal order also applies to
transposed and reversed views.

```lua
local lr = require("luaray")
local values = lr.array({{1, 2}, {3, 4}})
local total = 0
for coordinate, value in lr.ndenumerate(values) do
  total = total + coordinate[1] * value
end
assert(total == 17)
```

`lr.broadcast(a, b, ...)` iterates arrays with compatible shapes
together. Each step returns a table with one element per operand. The
iterator reads from broadcast views, so edits to an input array are
visible on subsequent reads.

```lua
local product = lr.broadcast({1, 2}, {{3}, {4}})
assert(product.size == 4 and product.ndim == 2)
local values = {}
for pair in product do
  values[#values + 1] = pair[1] * pair[2]
end
assert(table.concat(values, ",") == "3,6,4,8")
product:reset()
assert(product.index == 0 and product:next()[1] == 1)
```

The iterator exposes read-only `shape`, `size`, `ndim` and `numiter`.
`index` counts how many tuples have been returned. Both direct calls
and `next()` advance the same iterator. Use `reset()` to restart.

## Validation

**583 cases / 14,350 checks** passed with NumPy 2.5.5. The checks cover lazy broadcast views and one-based indexed iteration, C-order traversal with strides, typed scalar conversion, reset and exhaustion.

Use [nditer](nditer.md) when you need live writable views or physical memory order.

## Broadcast a Lua function

`lr.vectorize(callback, options)` returns a function that broadcasts its
array inputs and calls the Lua callback once per output position. Each
scalar result becomes an array with the broadcast shape. Multiple Lua
return values produce multiple arrays.

```lua
local lr = require("luaray")
local compare = lr.vectorize(function(x, y)
  return x + y, x > y
end, {otypes = {"float64", "bool"}})
local sum, greater = compare({1, 2}, {{0}, {4}})
assert(lr.array_equal(sum, {{1, 2}, {5, 6}}))
assert(lr.array_equal(greater, {{true, true}, {false, false}}))
```

`otypes` accepts a dtype or a list of result dtypes. Without it, the
first callback result determines each dtype. Supply `otypes` for an
empty broadcast. Explicit text widths are preserved. The callback
receives the same scalar values as ordinary LuaRay array indexing.
Use `excluded = {2}` to pass the second argument directly to the callback
without broadcasting it.

## Traverse a flat view

Use `a.flat` or `lr.flatiter(a)` for a fresh cursor over an ndarray.
It reads the current storage, including negative strides, and keeps the
array alive. No flattened copy is required to visit the elements.
`index` and `coords` point to the next element, starting at 1. The length
is the total element count, even after the cursor has advanced.

```lua
local lr = require("luaray")
local a = lr.array({{1, 2, 3}, {4, 5, 6}})
local view = lr.transpose(a)
local f = view.flat
assert(rawequal(f.base, view) and #f == 6)
assert(f:next() == 1 and f:next() == 4)
assert(f.index == 3 and table.concat(f.coords, ",") == "2,1")
local snapshot = f:copy()
assert(lr.array_equal(snapshot, {1, 4, 2, 5, 3, 6}))
f:reset()
local sum = 0
for value in f do sum = sum + value end
assert(sum == 21)
```

Use `f:copy()` for an independent one-dimensional array. It includes every
element and preserves the cursor position. Ordinary integer reads and
slices reset the cursor. After traversal `f.index == #f + 1`.

## Write through a flat view

Integer positions are one-based and negative positions count from the
end. Slices, integer arrays and one-dimensional boolean masks select
multiple elements. Writes update the original array. A shorter sequence
of values repeats. To reorder overlapping data from a snapshot, pass
`f:copy()` as the source. Otherwise a slice can see an earlier write.

```lua
local lr = require("luaray")
local a = lr.array({{1, 2, 3}, {4, 5, 6}})
local f = a.flat
assert(f[-1] == 6)
assert(lr.array_equal(f[{6, 1, 6}], {6, 1, 6}))
f[lr.s(1, nil, 2)] = {9, 8}
assert(lr.array_equal(a, {{9, 2, 8}, {4, 9, 6}}))
a.flat = {1, 0}
assert(lr.array_equal(a, {{1, 0, 1}, {0, 1, 0}}))
```

`lr.iterable(x)` recognizes Lua strings, tables, iterator functions, flat
iterators and arrays of rank one or higher. A zero-dimensional array
is a scalar for this test, but its flat iterator yields one value.
Lua objects that supply their own iteration protocol are outside this check.
