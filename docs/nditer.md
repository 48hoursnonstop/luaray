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

## View and project a traversal

`it.itviews` returns one view per operand for an unbuffered iterator.
The axes run from slowest to fastest in traversal order, including any
coalescing and stride reversal. The views cover the current layout from
its origin independently of the cursor position.

Use `it:remove_axis(axis)` to fix a logical axis at its first element.
Create an unbuffered iterator with `multi_index` to use this method. Axis
numbers start at 1, and negative numbers count from the end. Removing
an axis resets the cursor and sets the stop to the new traversal size.
A range's start is retained up to the new stop.

```lua
local projection <close> = lr.nditer(a, {order = "F", flags = {"multi_index"}})
assert(lr.array_equal(projection.itviews[1], a:transpose()))
projection:remove_axis(2)
assert(lr.array_equal(projection.itviews[1], {1, 3}))
```

## Nest iterators over axis groups

`lr.nested_iters(operands, axis_groups, options)` returns one iterator per
group. Moving an outer iterator resets its inner iterators at the new
position. Use one-based axis numbers and assign each axis to one group.
Omitted axes stay at their first element. An empty group contributes one
position.

Nested iteration uses operands with an accessible origin. Specify `order`,
`flags`, or `op_flags` as with `lr.nditer`. `external_loop` and `buffered`
apply to the innermost iterator.

```lua
local rows, entries = lr.nested_iters(a, {{1}, {2}})
local sums = {}
for _ in rows do
  local sum = 0
  for value in entries do sum = sum + value:item() end
  sums[#sums + 1] = sum
end
rows:close()
entries:close()
assert(table.concat(sums, ",") == "3,7")
```

Use `readwrite` or `writeonly` for a nested destination. Unbuffered views
write directly to the original array. Use `reduce_ok` with a broadcast
`readwrite` accumulator.

```lua
local output = lr.zeros({2, 2}, "int64")
local rows, entries = lr.nested_iters({a, output}, {{1}, {2}}, {
  op_flags = {{"readonly"}, {"writeonly"}}
})
for _ in rows do
  for value, destination in entries do
    destination:set(2 * value:item())
  end
end
rows:close()
entries:close()
assert(lr.array_equal(output, {{2, 4}, {6, 8}}))
```

Use `op_dtypes`, `casting`, and `buffersize` to configure an inner buffer.
Moving an outer iterator commits the active inner block before reading data
at the new position.

```lua
local rows, blocks = lr.nested_iters(a, {{1}, {2}}, {
  flags = {"buffered", "external_loop"},
  op_dtypes = {"float64"},
  buffersize = 2
})
for _ in rows do
  local block = blocks:next()
  assert(block.dtype == "float64" and block.size == 2)
end
rows:close()
blocks:close()
```

## Iterate with buffers

Add `buffered` to read operands in chunks. Use `op_dtypes` to convert elements
as each chunk loads. `buffersize` sets the target number of elements per
chunk and defaults to 8192. With `grow_inner`, a direct strided block can
exceed that size. A block may stay on the original storage when its layout
and dtype already fit. Materialized blocks retain their values as iteration
advances or closes.

```lua
local buffered <close> = lr.nditer(a, {
  flags = {"buffered", "external_loop"},
  op_dtypes = {"float64"},
  buffersize = 2
})
local total = 0
for block in buffered do
  assert(block.dtype == "float64" and block.size <= 2)
  total = total + lr.sum(block)
end
assert(total == 10)
```

Buffered external loops can use `ranged`. A buffered scalar iterator supports
seeking through `iterindex` and reading its logical indices.

Add `contig` to an operand's flags to require a forward stride of one element.
Buffering packs strided or broadcast values where needed. Add
`delay_bufalloc` to defer loading the first buffer. Read
`it.has_delayed_bufalloc` to check whether initialization is pending, then
call `it:reset()` before reading values or advancing.

```lua
local delayed <close> = lr.nditer(a:transpose(), {
  flags = {"buffered", "external_loop", "delay_bufalloc"},
  op_flags = {"readonly", "contig"},
  order = "C"
})
assert(delayed.has_delayed_bufalloc)
delayed:reset()
assert(not delayed.has_delayed_bufalloc)
assert(delayed:next().flags.c_contiguous)
```

### Write through a buffer

Use `readwrite` or `writeonly` to write to a buffer. Direct views write to
their underlying array immediately. A materialized block writes back when
the iterator leaves that block, resets, or closes. Fill every element of an
exposed `writeonly` block before leaving it. Retained materialized views keep
their own storage after writeback.

```lua
local output = lr.zeros({4}, "int16")
local writer <close> = lr.nditer(output, {
  flags = {"buffered", "external_loop"},
  op_flags = {"writeonly"},
  op_dtypes = {"float64"},
  casting = "unsafe",
  buffersize = 2
})
writer:next():fill(7)
writer:next():fill(9)
writer:close()
assert(lr.array_equal(output, {7, 7, 9, 9}))
```

### Reduce along axes

A buffered iterator with `reduce_ok` can reduce into a single `readwrite`
cell. Each accumulator block has stride zero, so every position in the
block refers to the same cell. A writable operand with a singleton
dimension can also act as an accumulator along that axis. With a
converted accumulator, the iterator retains the working dtype as it
visits the same destination across consecutive blocks.

```lua
local accumulator = lr.array(0, "int16")
local reduction <close> = lr.nditer({a, accumulator}, {
  flags = {"buffered", "external_loop", "reduce_ok"},
  op_flags = {{"readonly"}, {"readwrite"}},
  op_dtypes = {false, "float64"},
  casting = "unsafe",
  buffersize = 2
})
for values, total in reduction do
  total:fill(total:get(1) + lr.sum(values))
end
assert(accumulator:item() == 10)
```

Give the accumulator the same rank as the input to select a reduced
axis explicitly. Here the first dimension is one, so each column
has its own sum.

```lua
local columns = lr.zeros({1, 2}, "int64")
local reduce_columns <close> = lr.nditer({a, columns}, {
  flags = {"buffered", "reduce_ok"},
  op_flags = {{"readonly"}, {"readwrite"}}
})
for value, sum in reduce_columns do
  sum:set(sum:item() + value:item())
end
assert(lr.array_equal(columns, {{4, 6}}))
```

### Mask buffered writes

Mark one operand as `arraymask` and each destination as `writemasked`.
A materialized destination writes back where the corresponding boolean or
`uint8` mask is nonzero. Check the mask explicitly when writing a direct
view. Masking operates at writeback, so each buffered block still exposes
all of its positions during iteration.
A reduction uses a mask that broadcasts along each reduced axis.

```lua
local output = lr.array({1, 2, 3, 4}, "int16")
local mask = lr.array({true, false, false, true}, "bool")
local selected <close> = lr.nditer({output, mask}, {
  flags = {"buffered", "external_loop"},
  op_flags = {{"readwrite", "writemasked"}, {"readonly", "arraymask"}},
  op_dtypes = {"float64", false},
  casting = "unsafe",
  buffersize = 2
})
for block in selected do
  block:fill(8)
end
assert(lr.array_equal(output, {8, 2, 3, 8}))
```

## Restrict the traversal range

With `flags = {"ranged"}`, assign `it.iterrange = {first, stop}` to visit a
window of the traversal. Positions start at 1. The stop is exclusive, and
equal endpoints create an empty range. Resetting or copying the iterator
preserves its range. Every seek must land within it.

```lua
local window <close> = lr.nditer(a, {flags = {"ranged"}, order = "C"})
window.iterrange = {2, 4}
local values = {}
for cell in window do
  values[#values + 1] = cell:item()
end
assert(table.concat(values, ",") == "2,3")
```

Call `it:remove_multi_index()` to drop coordinate tracking and restart. Then
`it:enable_external_loop()` switches a compatible iterator from scalar views
to blocks and restarts it. Unbuffered blocks require a full traversal with
index tracking disabled.

## Map axes and allocate outputs

Set `op_axes` to one map per operand. Every map has one entry per logical
iterator axis. A positive entry refers to an operand axis, a negative entry
counts from the operand's end, and zero inserts a broadcast axis. Use `false`
in place of a map for default right alignment. Omitted input axes stay at their
first position. Use `itershape` to fix dimensions or put `-1` at dimensions the
mapped operands should determine.

Use a `false` operand with `allocate` and a writable access mode to create a
result array. Read it from `it.operands`. It follows the iterator's memory
order, and its map can permute the result's axes. `op_dtypes` supplies one dtype
per operand, using `false` for defaults. Outputs without a dtype use the common
dtype of the readable inputs.

```lua
local mapped <close> = lr.nditer({a, false}, {
  op_axes = {{1, 2}, {2, 1}},
  op_flags = {{"readonly"}, {"writeonly", "allocate"}},
  op_dtypes = {false, "float64"}
})
for value, destination in mapped do
  destination:set(value:item())
end
assert(lr.array_equal(mapped.operands[2], {{1, 3}, {2, 4}}))
```

Allocated outputs start uninitialized. Before reducing into one, initialize
it via `it.operands` and select `readwrite` with `reduce_ok`.

## Convert read-only operands

Add `nbo` to request native byte order for an existing operand. A fixed-width
Unicode operand may need buffering or a whole-operand copy to satisfy that
request. View and writeback conversions preserve the string values.

Supply a requested dtype with `op_dtypes`. Add `copy` to a read-only operand's
flags to permit a temporary copy when the dtype or alignment requires it. A
read-only scalar can be converted directly. Use `casting` to choose the rule.
The default is `"safe"`.

```lua
local samples = lr.array({1, 2}, "int16")
local converted <close> = lr.nditer(samples, {
  op_dtypes = {"float64"}, op_flags = {"readonly", "copy"}
})
assert(converted.dtypes[1].str == "<f8")
assert(converted:next():item() == 1)
assert(samples.dtype == "int16")
```

Use `common_dtype` in `flags` to promote operands to a common descriptor.
Array operands that need conversion still need copy permission. When a
temporary is created, `it.operands` exposes that array and iteration yields
read-only views into it.

## Write through a converted operand

Use `updateifcopy` with `readwrite` or `writeonly` to permit a writable temporary.
The casting rule must allow writing the temporary back to the original dtype.
It must also allow reading into the temporary for `readwrite`.

```lua
local original = lr.array({1, 2}, "int16")
do
  local writable <close> = lr.nditer(original, {
    op_dtypes = {"float64"}, casting = "unsafe",
    op_flags = {"readwrite", "updateifcopy"}
  })
  for cell in writable do cell:set(cell:item() + 2.75) end
  assert(lr.array_equal(original, {1, 2}))
end
assert(lr.array_equal(original, {3, 4}))
```

While the temporary is active, the original is read-only. Closing the
iterator restores its permission and commits the changes. Iterator copies share
this writeback, and the first close resolves it. Each temporary starts with
a copy of the source for `readwrite`. Initialize all used cells yourself for
`writeonly`. A failed conversion on close leaves the original arrays intact
and restores permissions. Use `<close>` or `close()` to receive writeback errors.

## Protect overlapping operands

Set `copy_if_overlap` in `flags` when a writable operand might share memory
with a separate readable operand. A temporary preserves the original input
during traversal and writes back when the iterator closes.

```lua
local values = lr.arange(5)
local left = values:get(lr.slice(1, -1))
local right = values:get(lr.slice(2, nil))
do
  local overlap <close> = lr.nditer({left, right}, {
    flags = {"copy_if_overlap"}, op_flags = {{"readonly"}, {"writeonly"}}
  })
  for input, output in overlap do output:set(input:item() + 10) end
end
assert(lr.array_equal(values, {0, 10, 11, 12, 13}))
```

For identical views with distinct cells, both operands can opt into
`overlap_assume_elementwise`. Use that flag only when each operation finishes
reading the current cell before writing it. When LuaRay cannot establish
disjointness from the layout, it uses a temporary.

## Permissions and limits

Supply `op_flags` as a shared list or a list of lists. Each operand uses one of
`readonly` (default), `readwrite` or `writeonly`. Writable operands must be
ndarrays. For reductions that repeatedly visit the same physical cell, use
`readwrite` with `reduce_ok`. `no_broadcast` requires a matching shape, and
`aligned` requires aligned backing storage. `nbo`, `nosubtype` and `refs_ok`
are accepted for LuaRay's native descriptors.

Use `zerosize_ok` for empty operands. Index tracking and external loops are
mutually exclusive. An iterator accepts up to 64 operands.

## Validation

The NumPy 2.5.5 comparison passed 1,405 cases and 90,012 checks covering axis
order, shape coalescing, rank-64 arrays, strided blocks, typed views and writes
to source storage. Native and Lua regressions also cover seeking, copying,
write permissions and the lifetime of returned views.

Axis mapping and allocation passed a separate 732 cases and 61,455 checks,
including transposed outputs, dtype inference, shape errors, and reductions.

Range and loop-control tests passed 894 cases and 18,760 checks. In 270 cases,
NumPy 2.5.5's original indexed range traversals differed from the corresponding
window of its full traversal. Those cases use the independently executed full
traversal as the reference. The original discrepancies are recorded separately.

The read-only conversion corpus passed 883 cases and 25,849 checks. It covers
alignment, dtype promotion, text widths, permissions and temporary layouts.

The writeback corpus passed 459 cases and 16,171 checks. Direct regressions
cover closing, garbage collection, shared state and failed conversions.

The overlap corpus passed 300 cases and 5,092 checks of shifted, reversed,
interleaved, transposed and identical views.
