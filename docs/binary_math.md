---
docs_examples: true
---
# Binary mathematics and input coercion

LuaRay 0.109.0-dev adds native `fmod` and `float_power`, broadens ordinary Lua
inputs to existing binary calls, and implements fixed-width string addition
and source-derived boolean promotion. These run in Lua/C/C++ without Python.

## Remainders and powers

```lua
local lr = require('luaray')
assert(lr.fmod(-5, 3):tolist() == -2)
assert(lr.remainder(-5, 3):tolist() == 1)
assert(lr.float_power(2, -3):tolist() == 0.125)
local huge = lr.float_power(lr.array({2}, 'int8'), 300)
assert(huge.dtype == 'float64') -- promotes before converting the exponent
```

`fmod(a,b)` retains the sign of the dividend. Integer division by zero and
minimum-signed-integer modulo -1 produce zero without invoking undefined C
division. Half computes in float32; float32, float64 and longdouble use their
corresponding native fmod functions. Complex/string/time inputs have no fmod
signature. Bool inputs resolve to an integer loop. Mixed numeric inputs choose
the first signature that safely accepts both types.

`float_power(a,b)` always computes at least in float64 or complex128, preserving
longdouble/clongdouble when needed. It supports negative integer exponents.
Weak Lua scalars preserve their default precision until this forced signature
is resolved, so an int8 input does not make exponent 300 overflow prematurely.
Negative real bases with fractional powers produce NaN; supply an explicitly
complex input for a complex result. Existing native power/complex kernels are
shared, with separate signature resolution from integer-preserving `power`.

## Ordinary Lua inputs

```lua
local sum = lr.add({1,2,3}, 2) -- {3,4,5}
local broadcast = lr.multiply({{1},{2}}, {10,20,30}) -- shape {2,3}
local scalar = lr.add(1, 2) -- typed int64 rank-zero ndarray
print(scalar:tolist()) -- 3

local out = lr.full({3}, 99, 'float64')
assert(rawequal(lr.fmod({5,6,7}, 3, {
  out=out, where=lr.array({true,false,true}),
}), out)) -- {2,99,1}
```

Existing binary arithmetic, comparison, logical, bitwise, extrema, copysign,
arctan2 and hypot entry points now accept scalars and rectangular Lua tables.
Two ordinary scalars materialize as their natural typed rank-zero arrays.
Tables materialize through the existing constructor. An ordinary scalar paired
with a table/ndarray keeps weak scalar resolution; an explicit rank-zero
ndarray retains its strong dtype. Constructor limitations still apply, including
incomplete nested ndarray/foreign-object and string-to-numeric table coercion.

Options are parsed before allocating temporary operands on the Lua stack.
Two non-nil operands are required. `operation(a,b,{out=...,where=...})` and
`operation(a,b,out,where)` use the same broadcast/mask/writeback path. Output
shape must match the broadcast result exactly; it must be writable and permit
`same_kind` output casting. Existing output identity is retained. Masked-off
output values retain their contents. Without output, masked-off contents are
uninitialized. Overlapping input/output views are evaluated through safe staging.

## Fixed-width strings

```lua
assert(lr.add('λ', '🙂'):tolist() == 'λ🙂')
local a = lr.array({'a\0b', 'x\0'}, 'S4')
local b = lr.array({'c', 'y'}, 'S4')
local c = lr.add(a, b) -- |S8: {'a\0bc', 'xy'}
```

Addition has native S+S and U+U signatures. The result descriptor reserves the
sum of declared input widths; the actual contents concatenate after trimming
trailing zero padding from each input. Embedded NUL values are preserved.
Unicode loops canonicalize byte order before iteration. Narrower explicit
outputs truncate through normal string casts. Sum lengths exceeding INT_MAX
bytes are rejected during descriptor resolution, including for empty arrays.
Mixed S/U and numeric/string addition are rejected. Variable StringDType is
not implemented. Lua strings normally become Unicode; a weak Lua string paired
with an explicit S/U array follows that array's class. Lua does not provide
separate Python-style str and bytes scalar classes here; use an explicit dtype
when raw byte semantics matter. Output casts can still fail, for example an
ASCII-only S-to-U conversion containing a non-ASCII byte.

## Logical promotion

NumPy's binary logical promoter converts supported inputs to bool before
calculation. This differs from rounding a weak scalar in the other operand's
floating dtype: `logical_and(float16_array, 1e-100)` must see a true scalar.
LuaRay now preserves that truth value, including tiny imaginary components.
Fixed-width strings use their nonempty stored contents, not numeric parsing:
`'0'` and `'False'` are true, an empty string is false. This describes binary
logical operations; unary logical_not has its own supported signatures.

## Duration multiplication

`multiply` supports integer, Boolean and floating coefficients for timedelta64.
Integer multiplication uses int64 overflow checks and preserves defined writes
when an operation raises. See [duration scaling](temporal_scaling.md).

## Verification and remaining scope

Original NumPy 2.5.3 references cover **4,986 cases / 514,816 checks**:
fmod 1,428 / 189,111; float_power 1,428 / 205,745; binary coercion 784 / 18,244;
string addition and boolean promotion 1,346 / 101,716. Values, metadata, errors,
output identity, source/backing mutations, layouts, masks, shared outputs,
integer extremes, special values, Unicode, byte order, padding and width overflow
are checked. Fmod/coercion/string values compare exactly. General float_power,
power, arctan2 and hypot comparisons allow relative error 2e-12; observed maximum
relative error was about 3.23e-15 (absolute 3.20e-14) in float_power.

Native C boundary tests and 303 directed Lua checks also passed. All functions
remain `implemented_partial`. Full dtype/casting/order/device/subclass protocols,
ufunc objects/methods, warning categories, FP status and nondefault rounding
modes are incomplete. Scalar results deliberately remain typed ndarrays. These
measurements are scoped compatibility evidence, not overall NumPy completion.

```sh
make -j4 full-test
make reference-test
```

See [unary mathematics](unary_math.md), [creation](creation.md) and the
[availability inventory](api_inventory.md). Source hashes are recorded in
[pinned source hashes](https://github.com/48hoursnonstop/luaray/blob/main/compatibility/numpy-source.sha256); existing NumPy BSD attribution remains.

## Represent integers as text

`lr.binary_repr(value, width)` writes binary digits. For negative values,
specifying a width selects two's complement and checks that the result fits.
`lr.base_repr(value, base, padding)` writes uppercase digits in bases 2
through 36. Positive padding adds that many zeros. Real inputs to
`base_repr` are truncated toward zero. Floating-point arrays use their
Lua number value before conversion.

```lua
local lr = require("luaray")
assert(lr.binary_repr(-3, 5) == "11101")
assert(lr.base_repr(255, 16, 2) == "00FF")
local max = lr.fromstring("18446744073709551615", {dtype = "uint64", sep = " "})
assert(lr.base_repr(max:get(1, lr.ellipsis), 16) == "FFFFFFFFFFFFFFFF")
```

Use a zero-dimensional integer array to preserve the full `uint64` range.

## Choose casting and memory order

Native elementwise operations such as `add`, `sqrt` and `divmod` accept a
`casting` policy and an `order` option. The casting policies are `"no"`,
`"equiv"`, `"safe"`, `"same_kind"` and `"unsafe"`. An explicit policy
checks conversions into the selected loop and into any supplied `out`.

Use `"C"` for row-major order, `"F"` for column-major order, `"A"` for
column-major when all operands are Fortran-contiguous and `"K"` to keep
the iterator’s inferred order. `"K"` is the default. When you supply
`out`, its existing strides determine where values are stored.

```lua
local a = lr.array({{1.5, 2.5}, {3.5, 4.5}})
local column_major = lr.add(a, a, {order = "F"})
assert(column_major.flags.f_contiguous)

local out = lr.zeros({2, 2}, "int16")
assert(rawequal(lr.add(a, a, {out = out, casting = "unsafe"}), out))
assert(lr.array_equal(out, {{3, 5}, {7, 9}}))
```

## Choose the calculation dtype

Pass `dtype` to select the native loop’s numeric result dtype. The dtype
of `out` controls how the result is stored. Combine these controls with
`casting` and `where`. For two-output operations, `dtype` specifies the
type of both outputs. For example, `modf` supports this option, while
`frexp` requires a floating result and an integer exponent.

```lua
local bytes = lr.array({200, 255}, "uint8")
local widened = lr.add(bytes, 300, {dtype = lr.types.float32})
assert(widened.dtype == "float32")
assert(lr.array_equal(widened, {500, 555}))
```

## Specify a loop signature

Use `signature` to select the loop’s input and output dtypes. Pass dtype
codes separated by `->`, or a list with one entry per input and output.
Use `false` in a list to leave a slot open to promotion. `sig` is an
alias.

```lua
local fraction, exponent = lr.frexp(lr.array({1.5, 16}, "float64"), {
  signature = {lr.types.float64, lr.types.float64, lr.types.int32}
})
assert(lr.array_equal(fraction, {0.75, 0.5}))
assert(lr.array_equal(exponent, {1, 5}))
```

## Use an operation as a ufunc

`lr.ufunc("add")` returns a callable descriptor for a native operation.
Use its `nin` and `nout` fields for its arity, `identity` for its reduction
identity when defined, and `types` for a copy of the available native loop
signatures.

```lua
local lr = require("luaray")
local add = lr.ufunc("add")
assert(add.nin == 2 and add.nout == 1 and add.identity == 0)
assert(lr.array_equal(add({1, 2}, {3, 4}), {4, 6}))

local a = lr.array({{1, 2}, {3, 4}})
assert(lr.array_equal(add:reduce(a), {4, 6}))
assert(add:reduce(a, {axis = false}) == 10)
local all_pairs = add:outer({1, 2}, {10, 20, 30})
assert(lr.array_equal(all_pairs, {{11, 21, 31}, {12, 22, 32}}))
```

Binary ufuncs provide `outer`. Use `reduce` for one result per slice,
`accumulate` for all intermediate results and `reduceat` for segments.
The default axis is 1. For reductions that allow several axes, pass
`axis = false` to select them all. Addition, multiplication and the
minimum and maximum operations support all three methods.

```lua
local lr = require("luaray")
local values = lr.array({5, 3, 7, 2}, "int16")
assert(lr.array_equal(lr.ufunc("minimum"):accumulate(values), {5, 3, 3, 2}))
assert(lr.array_equal(lr.ufunc("maximum"):reduceat(values, {1, 3}), {5, 7}))
```

Cumulative extrema preserve the input dtype by default. The `fmin` and
`fmax` variants use valid values when paired with NaN or NaT. Axis and
index arguments use one-based positions. Negative positions count from
the end.

`logical_and`, `logical_or`, and `logical_xor` also provide all three
folds. `logical_xor:reduce` returns true when an odd number of selected
values are true. Use `initial` to include a starting truth value.

```lua
local lr = require("luaray")
local xor = lr.ufunc("logical_xor")
assert(not xor:reduce({true, false, true}))
assert(xor:reduce({true, false, true}, {initial = true}))
assert(lr.array_equal(xor:accumulate({1, 1, 0, 1}), {true, false, false, true}))
```

### Reduce integers along an axis

Use `bitwise_and` to find the bits shared by all inputs and `bitwise_or`
to collect bits present in any input. With `bitwise_xor`, each occurrence
of a bit toggles its state. All three accept booleans and integers and
preserve the input dtype by default.

```lua
local lr = require("luaray")
local permissions = lr.array({7, 3, 1, 5}, "uint8")
local common = lr.ufunc("bitwise_and")
local union = lr.ufunc("bitwise_or")
assert(common:reduce(permissions) == 1)
assert(lr.array_equal(union:accumulate(permissions), {7, 7, 7, 7}))
assert(lr.array_equal(union:reduceat(permissions, {1, 3}), {7, 5}))
assert(common:reduce(lr.empty({0}, "uint8")) == 255)
```

`reduce` combines the values along the chosen axis. `accumulate` keeps
each intermediate result. In `reduceat`, one-based indices mark the
start of each segment. If the next index is equal or smaller, the
segment uses only its first element.

`gcd` computes the greatest common divisor and `lcm` the least common
multiple. Both require an integer computation dtype. Pick a wider type
if the result could overflow the original type.

```lua
local lr = require("luaray")
local periods = lr.array({{6, 9, 12}, {10, 15, 20}}, "int16")
local gcd, lcm = lr.ufunc("gcd"), lr.ufunc("lcm")
assert(lr.array_equal(gcd:reduce(periods, -1), {3, 5}))
local selected = lr.array({true, false, true})
local cycles = lcm:reduce(periods, {
  axis = 2, dtype = "int64", where = selected, initial = 1
})
assert(lr.array_equal(cycles, {12, 20}))
```

`lcm:reduce` accepts at most one axis and requires `initial` for empty
reduction axes or masks. Without an initial value, a single element
keeps its sign. `gcd:reduce` starts at zero.

`dtype` selects the computation type and `out` specifies the destination.
For AND, a boolean output casts the all-bits-set seed to `true`, which
becomes 1 in the integer loop. To retain every bit of a `uint64` result
above `math.maxinteger`, use `keepdims = true` or a `uint64` output array.

### Reduce values in order

Subtraction starts with the first value and subtracts the rest from left
to right. For a running balance use `accumulate`. To start a new balance
at positions 1 and 3, use `reduceat` with those starting indices.

```lua
local lr = require("luaray")
local sub = lr.ufunc("subtract")
local x = lr.array({20, 5, 2, 1}, "int16")
assert(sub:reduce(x) == 12)
assert(lr.array_equal(sub:accumulate(x), {20, 15, 13, 12}))
assert(lr.array_equal(sub:reduceat(x, {1, 3}), {15, 1}))
```

An ordered reduction accepts at most one axis. Use `initial` to set the
starting balance. It is required for subtraction with a mask or an empty
reduction axis. Here each row starts at 30 and skips the middle column.

```lua
local lr = require("luaray")
local x = lr.array({{20, 5, 2}, {15, 3, 1}}, "int16")
local y = lr.ufunc("subtract"):reduce(x, {
  axis = 2, initial = 30, where = lr.array({true, false, true}),
  keepdims = true
})
assert(lr.array_equal(y, {{8}, {14}}))
assert(lr.ufunc("power"):reduce({2, -1}, {dtype = "float64"}) == 0.5)
```

`dtype` selects the computation type. Integer powers reject negative
exponents. `out` can overlap the input, including a reversed view.

| Operations | Rules for reduction |
| --- | --- |
| `subtract`, `divide`, `floor_divide`, `remainder`, `fmod`, `power`, `float_power` | Preserve order. Integer true division produces floating results by default. |
| `left_shift`, `right_shift`, `copysign`, `arctan2`, `heaviside`, `nextafter` | Preserve order. Each step uses the previous result as the left operand. |
| `equal`, `not_equal`, `less`, `less_equal`, `greater`, `greater_equal` | Use boolean inputs. The accumulated value is itself a boolean. |
| `hypot`, `logaddexp`, `logaddexp2` | Allow multiple axes. Empty slices return zero for `hypot` and negative infinity for the logarithmic sums. |
| `fmin`, `fmax` | Allow multiple axes. Provide `initial` for masks or empty reduction axes. |
| `ldexp` | Only `reduce` is available. It pairs a floating accumulator with integer exponents. |

All other rows also support `accumulate` and `reduceat` along one axis.
See [validation](development/validation.md) for observed differences with
NumPy's CPU-specific loops for `power`, `arctan2` and `ldexp`.

### Inspect dtype resolution before computing

`operation:resolve_dtypes(dtypes, options)` returns an ordered table of
descriptors for the native loop's inputs and outputs. Supply dtype names or
descriptors for typed inputs. A Lua integer, float, or complex value
indicates a weak scalar kind. The resolution uses its kind independently
of its magnitude.

```lua
local lr = require("luaray")
local add = lr.ufunc("add")
local promoted = add:resolve_dtypes({lr.types.int32, "float32"})
assert(promoted[1] == lr.types.float64 and promoted[3] == lr.types.float64)
local weak = add:resolve_dtypes({lr.types.float32, 0.0})
assert(weak[1] == lr.types.float32 and weak[3] == lr.types.float32)
```

Output slots may be omitted or set to `false`. A dtype in an output slot
checks whether the selected loop can cast to that dtype. The optional
`casting` rule defaults to `"same_kind"`. Mixed weak and typed inputs are
supported for binary ufuncs. The reported descriptors describe LuaRay's
actual numerical loops, including its direct integer and boolean
`signbit` loops.

Pass `signature` to inspect a specific loop without executing it.
Output dtypes in the first list are storage targets for casting checks.
The signature fixes the selected calculation dtypes.

```lua
local lr = require("luaray")
local types = lr.ufunc("add"):resolve_dtypes({"int16", "int16"}, {
  signature = {"float32", "float32", "float32"}
})
assert(types[1] == lr.types.float32 and types[3] == lr.types.float32)
```

### Update indexed elements in place

`operation:at(array, selector, operand)` applies a binary ufunc to an
indexed selection. Omit `operand` for a unary ufunc. Write each update to
the original array, including updates through views. Repeated indices
use the value from the previous update.

```lua
local lr = require("luaray")
local bins = lr.zeros({4}, "int32")
lr.ufunc("add"):at(bins, lr.array({1, 1, 4}), {2, 3, 5})
assert(lr.array_equal(bins, {5, 0, 0, 5}))
lr.ufunc("negative"):at(bins, lr.slice(2, 5))
assert(lr.array_equal(bins, {5, 0, 0, -5}))
```

Use an integer, slice, integer array, or boolean mask as a selector. Use a
Lua table of selectors for multiple dimensions. Indices and operands that
overlap the destination are read from snapshots. Invalid indices and
incompatible operand shapes are checked before writing.
If an operation raises an arithmetic error partway through, completed
updates remain visible.
