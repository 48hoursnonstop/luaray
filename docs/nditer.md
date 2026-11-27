---
docs_examples: true
---

# Iterating with ndarray views

`lr.nditer(operands, options)` gives you views into array storage. For one
operand, pass an ndarray or scalar. For several operands, pass a sequence.
Use `lr.array` first when a Lua table should describe the elements of one array.

```lua
local lr = require("luaray")
local a = lr.array({{1, 2}, {3, 4}}, "int64")
local totals = lr.zeros({2}, "int64")

local cells <close> = lr.nditer({a, totals}, {
  flags = {"reduce_ok"},
  op_flags = {{"readonly"}, {"readwrite"}}
})
for value, total in cells do
  total:set(total:item() + value:item())
end
assert(lr.array_equal(totals, {4, 6}))
```

Each step returns a zero-dimensional ndarray for each operand. With multiple
operands, the views are separate Lua return values. `it.value` returns the
current view or a table of views. `it[1]` reads the first operand's current
view. Use `view:item()` to read a scalar or `view:set(value)` to write it.

## Order and blocks

The default order `"K"` follows physical strides when the operands permit it.
It reverses an axis internally when it can visit all operands in increasing
memory order along that axis. `"C"` advances the last logical axis fastest and
`"F"` advances the first. `"A"` uses F order if every operand is Fortran
contiguous and C order otherwise.

`flags = {"external_loop"}` returns one-dimensional blocks. Adjacent axes are
combined when their strides permit a single native block. The views may have
positive, negative, or zero strides.

```lua
local blocks <close> = lr.nditer(a, {order = "F", flags = {"external_loop"}})
local sums = {}
for column in blocks do
  sums[#sums + 1] = lr.sum(column)
end
assert(table.concat(sums, ",") == "4,6")
```

## Indices and lifetime

- `multi_index` tracks the logical coordinates. Use `it.multi_index` to read or
  seek to a coordinate table.
- `c_index` or `f_index` tracks the logical flat index in that order. Use
  `it.index` to read or seek. Either can be combined with `multi_index`.
- `it.iterindex` reflects traversal order. Assign a new position to seek within
  a scalar iterator. All these positions start at **1**.
- `it.shape` gives the logical broadcast shape when tracking `multi_index`.
  Otherwise it gives the coalesced loop dimensions from innermost to outermost.
  `it.ndim` is the number of dimensions in that shape. `it.itersize` counts
  elements per operand, and `it.nop` counts operands.
- A call to `it:next()` or a Lua `for` step returns the value at the iterator's
  current position on the first call. Subsequent calls advance before returning
  a value. `it:iternext()` explicitly advances and reports whether a position
  remains. `it:reset()` restarts. `it:copy()` copies traversal state and shares
  operand storage.
- `it:close()` or a Lua 5.4 `<close>` local releases the iterator's storage
  references. Views already returned keep their storage alive. A resize that
  would reallocate that storage raises an error while views retain it.

## Permissions and limits

Supply `op_flags` as a shared list or a list of lists. Each operand uses one of
`readonly` (default), `readwrite` or `writeonly`. Writable operands must be
ndarrays. For reductions that repeatedly visit the same physical cell, use
`readwrite` with `reduce_ok`. `no_broadcast` requires a matching shape, and
`aligned` requires aligned backing storage. `nbo`, `nosubtype` and `refs_ok`
are accepted for LuaRay's native descriptors.

Use `zerosize_ok` for empty operands. Index tracking and external loops are
mutually exclusive. This version covers unbuffered traversal of up to 64
operands. Options for casting buffers, custom operand axes, output allocation,
and iterator ranges are pending.

## Validation

The NumPy 2.5.5 comparison passed 1,405 cases and 90,012 checks covering axis
order, shape coalescing, rank-64 arrays, strided blocks, typed views and writes
to source storage. Native and Lua regressions also cover seeking, copying,
write permissions and the lifetime of returned views.
