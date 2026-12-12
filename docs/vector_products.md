---
docs_examples: true
---

# Matrix and vector products

`lr.matvec(a, b)` contracts a matrix with a vector. The last two dimensions
of `a` are its rows and columns. The last dimension of `b` matches the
columns. Leading dimensions broadcast.

```lua
local lr = require("luaray")
local matrix = lr.array({{1, 2}, {3, 4}})
local result = lr.matvec(matrix, {2, 1})
assert(result[1] == 4 and result[2] == 10)
local repeats = lr.empty({3, 2}, "float64")
assert(rawequal(lr.matvec(matrix, {2, 1}, {out = repeats}), repeats))
assert(repeats[3][2] == 10)
```

`lr.vecmat(a, b)` contracts the last dimension of a vector with the
penultimate dimension of a matrix. `lr.vecdot(a, b)` contracts the last
dimension of both inputs. Both conjugate the first input for complex dtypes.
`lr.vdot(a, b)` also conjugates the first input and flattens both arrays in
C order before the contraction.

```lua
local a = lr.array({lr.complex(1, 2)})
local b = lr.array({lr.complex(3, 4)})
assert(lr.vecdot(a, b) == lr.complex(11, -2))
assert(lr.vdot(a:reshape({1, 1}), b) == lr.complex(11, -2))
```

## Choose the axes to multiply

`lr.matmul(a, b)` multiplies matrices and allows a vector on either side.
A pair of vectors gives a scalar. For a stack of matrices the leading
dimensions broadcast. By default the last axes form each vector or matrix.

Pass `axes` to name the core axes of the left input, right input and output
in that order. For example, a list of row vectors can be multiplied by a
second list of row vectors to find every pairwise dot product. Here the
right matrix uses its columns as the first core axis, so the calculation
is equivalent to multiplying by its transpose.

```lua
local lr = require("luaray")
local product = lr.ufunc("matmul")
assert(product.signature == "(n?,k),(k,m?)->(n?,m?)")
local loop = product:resolve_dtypes({"int16", "float32"})
assert(loop[3] == lr.types.float32)

local a = lr.array({{1, 2, 3}, {4, 5, 6}}, "int16")
local b = lr.array({{3, 1, 0}, {0, 1, 3}}, "int16")
local c = product(a, b, {axes = {{1, 2}, {2, 1}, {1, 2}}, dtype = "float64"})
assert(lr.array_equal(c, {{5, 11}, {17, 23}}))
```

For `vecdot`, `axis` selects the same vector axis on both inputs. Use
`keepdims = true` to keep its length at one. In this example, each column
produces one dot product. Use `axes` instead when the two inputs store
vectors along different dimensions.

```lua
local lr = require("luaray")
local a = lr.array({{1, 2, 3}, {4, 5, 6}})
local b = lr.array({{3, 1, 0}, {0, 1, 3}})
local columns = lr.vecdot(a, b, {axis = 1, keepdims = true})
assert(lr.array_equal(columns, {{3, 7, 18}}))
```

## Control types and storage

All four operations accept `dtype` or a loop `signature` such as `"dd->d"`.
Choose one. The default `casting` rule is `"same_kind"`. The `order` option
accepts `"K"`, `"C"`, `"F"` or `"A"` before any output axis permutation.
Supply the destination directly or with `out`. Its core dimensions must
match, and leading axes can extend the broadcast batch. The function
returns the supplied array, even when it overlaps an input.

`lr.ufunc` exposes the four core signatures and 18 homogeneous numeric
loops. Python object arrays are unavailable. These generalized operations
do not expose elementwise methods such as `outer` or `at`.

### Singleton dimensions

A result with shape `(1, 1, 5)` can be contiguous in both orders. Check
`strides` when an external consumer needs a specific layout. A stride is the
byte distance between adjacent entries along an axis. For an axis of
length one, changing that distance leaves all values in place.

```lua
local lr = require("luaray")
local matrix = lr.ones({1, 1, 5, 4}, "int16")
local vector = lr.ones({1, 1, 4}, "int16")
local c = lr.matvec(matrix, vector, {order="C"})
local f = lr.matvec(matrix, vector, {order="F"})
assert(lr.array_equal(c, f))
assert(table.concat(c.strides, ",") == "10,10,2")
assert(table.concat(f.strides, ",") == "2,2,2")
```

With `order="A"`, two Fortran-contiguous inputs select Fortran order.
If you provide `out`, the destination keeps its existing strides.

## Validation

**2,326 cases / 25,300 checks** passed with NumPy 2.5.5. The tests compare typed conjugation, batch broadcasting, strided and overlapping outputs, empty contractions, scalar products and rank-64 inputs. The existing linalg matrix corpus also ran against the new contraction path.

Of 2,153 additional cases, 2,151 matched both NumPy 2.5.5 and 2.6.0rc1
directly. In two complex `vecmat` cases the NumPy result changed when only
the output order changed to Fortran. LuaRay matched both the C-order values
and an independent `einsum` contraction with a conjugated left operand.
The tests still check the requested Fortran strides.
