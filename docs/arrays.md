---
docs_examples: true
---
# Array fundamentals

An ndarray stores values with a shared dtype and a shape. Use it when you want
to calculate over whole collections rather than loop over Lua tables yourself.

## Create an array

```lua
local lr = require("luaray")
local a = lr.array({{1, 2, 3}, {4, 5, 6}}, "float64")

assert(a.ndim == 2)            -- number of axes
assert(a.shape[1] == 2)        -- two rows
assert(a.shape[2] == 3)        -- three columns
assert(a.size == 6)            -- total number of elements
assert(a.dtype == "float64")
```

A shape is a Lua table of dimensions. `{2, 3}` describes two rows and three
columns. Specify a dtype when precision, storage size, or integer range matters.
[Creation and copying](creation.md) covers constructors and conversion options.

## Read and write values

Positive indices start at **1**. Negative indices count backward from the end;
zero is invalid. Use `get()` to address multiple axes and `set()` to assign.
The value comes **first** in `set(value, index, ...)`.

```lua
assert(a:get(2, 3) == 6)
assert(a:get(-1, -1) == 6)
a:set(60, 2, 3)
assert(a:get(2, 3) == 60)

local row = a[1]              -- a view of the first row
row[2] = 20
assert(a:get(1, 2) == 20)
```

For a multidimensional array, indexing its first axis returns a view of the
remaining axes. For a one-dimensional array, numeric indexing returns a value.
`a:tolist()` converts the array into nested Lua data.

## Slice an array

`lr.slice(start, stop, step)` uses an **exclusive stop**. Omit a bound with `nil`.
A negative step reverses traversal. Basic slices share storage with their source.

```lua
local values = lr.array({10, 20, 30, 40, 50}, "int32")
local middle = values[lr.slice(2, 5)] -- {20, 30, 40}
assert(middle.size == 3 and middle[3] == 40)

local reversed = values[lr.slice(nil, nil, -1)]
assert(reversed[1] == 50)
reversed[1] = 99
assert(values[5] == 99)
```

Use `a:get(spec1, spec2, ...)` for slices on several axes. `lr.ellipsis` stands
for the remaining axes; `lr.newaxis` inserts a dimension of length one.

## Calculate elementwise

Arithmetic operators work element by element. Named functions handle common
mathematics such as square roots, powers, clipping, and trigonometry.

```lua
local x = lr.array({1, 4, 9}, "float64")
local y = lr.sqrt(x) * 2
assert(y[1] == 2 and y[2] == 4 and y[3] == 6)
```

See [unary operations](unary_math.md), [binary operations](binary_math.md), and
[clipping](clip.md) for signatures and supported options.

## Broadcast compatible shapes

Broadcasting matches dimensions from the right. Each pair must have equal
lengths or include a length-one dimension. A one-dimensional array can therefore
be combined with every row of a matrix:

```lua
local matrix = lr.array({{1, 2, 3}, {4, 5, 6}}, "float64")
local offsets = lr.array({10, 20, 30}, "float64")
local shifted = matrix + offsets
assert(shifted:get(1, 1) == 11)
assert(shifted:get(2, 3) == 36)
```

Shapes `{2, 3}` and `{3}` broadcast to `{2, 3}`. Shapes `{2, 3}` and `{2}`
are incompatible because the last dimensions have lengths 3 and 2.

## Reduce an axis

Omitting the axis reduces the entire array. Positive axes are one-based:
axis 1 combines rows; axis 2 combines columns in this matrix.

```lua
assert(lr.sum(matrix) == 21)
local row_totals = lr.sum(matrix, 2)
assert(row_totals[1] == 6 and row_totals[2] == 15)
local column_totals = lr.sum(matrix, 1)
assert(column_totals[1] == 5 and column_totals[3] == 9)
```

Full reductions can return a Lua scalar. Reductions that retain axes return an
ndarray. Return types and supported options depend on the operation.

## Choose between a view and a copy

Views share storage. A copy owns independent storage. Use `copy()` before editing
when you need to preserve the original array.

```lua
local view = matrix[1]
local independent = matrix:copy()
assert(lr.shares_memory(matrix, view))
assert(not lr.shares_memory(matrix, independent))
independent:set(100, 1, 1)
assert(matrix:get(1, 1) == 1)
```

Reshaping and transposing can return views. [Shape and layout](layout.md) explains
copy policies, strides, flattening, and contiguity. [Masked writes](masked_writes.md)
explains how shared storage affects assignment.

## Format an array for display

`lr.array2string(array, options)` prints the values and preserves the
array's row structure. It supports numeric, boolean, string, and temporal
arrays.

```lua
local lr = require("luaray")
local a = lr.arange(12):reshape({3, 4})
assert(lr.array2string(a, {threshold = 4, edgeitems = 1}) ==
  "[[ 0 ...  3]\n ...\n [ 8 ... 11]]")

local hex = lr.array2string(lr.arange(3), {
  separator = ", ",
  formatter = {int = function(value) return ("0x%x"):format(value) end},
})
assert(hex == "[0x0, 0x1, 0x2]")
```

`threshold` defaults to 1000 elements and `edgeitems` to 3 values at each
end of a summarized axis. `linewidth` (also `max_line_width` in
`array2string`) defaults to 75. `prefix` and `suffix` reserve space for text
you will add around the result. `sign` controls integer signs. Formatter
callbacks receive LuaRay scalar values and return strings.

`lr.get_printoptions()` returns a copy of the active options.
`lr.set_printoptions(options)` updates the current coroutine's defaults
and resets an omitted formatter. `lr.printoptions(options, callback, ...)`
runs the callback with temporary defaults and restores the previous values
when the callback returns or raises an error.

```lua
local lr = require("luaray")
local text = lr.printoptions({sign = "+"}, function(a)
  return lr.array2string(a)
end, lr.arange(3))
assert(text == "[+0 +1 +2]")
```

`lr.array_str` uses spaces between elements and shows a scalar value for a
zero-dimensional array. `lr.array_repr` uses commas and includes dtype or
shape information when the display needs it. Both accept a print options table.

```lua
local lr = require("luaray")
local a = lr.array({1, 0.00000001, 5}, "float32")
assert(lr.array_str(a) == "[1.e+00 1.e-08 5.e+00]")
assert(lr.array_repr(a, {suppress_small = true, precision = 2}) ==
  "array([1., 0., 5.], dtype=float32)")
```

`floatmode` selects `"maxprec"` (the default), `"maxprec_equal"`, `"unique"`,
or `"fixed"`. `precision` defaults to 8. `suppress` (also `suppress_small`
in a display call) keeps small values in positional notation unless a large
value requires exponent notation. `nanstr` and `infstr` set the special
value labels. `override_repr` accepts a callback for `array_repr` and is
reset when omitted from `set_printoptions`. The current NumPy display
layout is supported.
