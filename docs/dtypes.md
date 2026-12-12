---
docs_examples: true
---
# Reusable dtype descriptors

`lr.dtype(specification)` creates an immutable native descriptor. It describes
storage and casting; it does not contain array values. Omit the specification or
pass nil for float64. Passing an existing descriptor returns the same userdata.

```lua
local lr = require("luaray")
local dtype = lr.dtype("float64")
assert(dtype.name == "float64" and dtype.kind == "f" and dtype.char == "d")
assert(dtype.itemsize == 8 and dtype.isnative and not dtype.hasobject)
assert(rawequal(lr.dtype(dtype), dtype))
assert(lr.dtype(dtype.str) == dtype)
```

## Properties

| Property | Meaning for supported scalar descriptors |
| --- | --- |
| name | NumPy canonical name, such as float64, bytes24 or str96 |
| str | Storage format, including byte order, width and temporal unit |
| kind, char, num | General kind, legacy character code and native type number |
| itemsize, alignment | Element width and required alignment in bytes |
| byteorder | `=`, `\|`, `<` or `>`; native endian normalizes to `=` |
| flags | Descriptor flags; Unicode includes NEEDS_INIT (8) |
| isnative, hasobject | Native storage order and contained-object classification |
| ndim, shape, base | Zero, an empty sequence and this descriptor itself |
| fields, names, subdtype, metadata | Nil for the supported scalar kinds |
| isalignedstruct | False; structured descriptors are not implemented |
| descr | Fresh sequence containing the empty field name and storage format |

Fixed Unicode width counts UCS-4 code points; U3 occupies 12 bytes and has the
canonical name str96. Fixed bytes S3 occupies three bytes and is named bytes24.
These names are distinct from their storage formats. Longdouble reports the
NumPy name determined by its storage width, such as float128 on the tested ABI.
It retains that ABI's actual precision rather than becoming a new floating type.

Equality compares concrete descriptor equivalence, including width, endian and
time metadata. Equivalent integer aliases can have different character codes or
legacy type numbers. Compare descriptors with descriptors; Lua does not invoke
userdata equality against a string. `tostring(dtype)` follows the supported
NumPy scalar dtype display.

## Use descriptors with arrays

```lua
local values = lr.array({1, 2, 3}, dtype)
local integers = lr.astype(values, lr.dtype("int32"))
assert(integers.dtype == "int32")
assert(lr.frombuffer(values, lr.dtype("uint8")).shape[1] == 24)
assert(lr.can_cast(lr.dtype("int32"), dtype))
assert(lr.dtype(lr.promote_types(lr.dtype("int8"), dtype)) == dtype)
```

The shared descriptor reader is used by creation/conversion/like constructors,
`arange`, `astype`, `view`, `frombuffer`, matrix dtype controls, joining, reduction
and cumulative dtype controls, and sequence sampling. `require` delegates to
those creation paths. `can_cast`, `issubdtype`, `promote_types` and `result_type`
accept descriptors. Promotion functions retain their existing Lua string results.

An array's `dtype` property also remains its existing Lua storage-name string.
Use `lr.dtype(array.dtype)` to inspect it. Legacy Lua names such as longdouble
and longlong remain valid even when the descriptor's NumPy `name` differs.
Other legacy readers, including some random-generator controls, still require
strings; descriptor arguments are not certified across every public API.

## Select a byte order

`dtype:newbyteorder(order)` returns a descriptor with the selected byte order.
Use `"native"`, `"little"`, `"big"`, `"swap"`, or `"ignore"`. Omitting the
order swaps it. Fixed-width Unicode supports both storage orders. Numeric
and temporal arrays use native storage.

```lua
local swapped = lr.dtype("U4"):newbyteorder()
local text = lr.array({"ñ", "水"}, swapped)
local native <close> = lr.nditer(text, {
  flags = {"buffered"},
  op_flags = {"readonly", "nbo"}
})
local value = native:next()
assert(value:item() == "ñ" and lr.dtype(value.dtype).isnative)
```

## Resolve widths without mutating a descriptor

```lua
local unicode = lr.empty({3}, lr.dtype("U4"))
assert(unicode[1] == "" and unicode[3] == "")
local unsized = lr.dtype("S0")
local joined = lr.concatenate({lr.array({1}, "int32"), lr.array({2}, "int32")},
  {dtype = unsized, casting = "unsafe"})
assert(joined.itemsize == 11 and joined[1] == "1" and joined[2] == "2")
assert(unsized.itemsize == 0)
```

Unicode allocations honor NEEDS_INIT, including `empty` and `empty_like`; newly
allocated code points are zero. Numeric `empty` values remain uninitialized.
A zero-width descriptor stays zero-width. Creation, casting, sampling and joining
resolve an output descriptor according to their own contracts.

An unsized join resolves widths from input descriptors without inspecting
values. One same-class Unicode input retains its endian descriptor; combining
instances normalizes through the class common-instance operation. Sampling's
final string cast uses the calculation dtype's legacy formatting width.

## Aliases and errors

```lua
assert(lr.dtype("float") == lr.dtype("float64"))
assert(lr.dtype("f") == lr.dtype("float32"))
assert(lr.dtype("longlong") == lr.dtype("int64"))
assert(lr.dtype("longlong").itemsize == lr.dtype("int64").itemsize)
assert(not pcall(function() dtype.itemsize = 1 end))
```

`float` now correctly means float64. Use float32 or character code `f` for single
precision. Supported numeric character/width codes and native endian prefixes
are accepted. Non-native numeric and temporal descriptors remain unsupported;
non-native fixed Unicode is supported. Invalid or embedded-NUL specifications
raise rather than selecting a fallback type.

This API is partially compatible with NumPy 2.5.3. Python scalar classes, ctypes,
foreign dtype protocols, structured/subarray/object/void/StringDType descriptors,
constructor align/copy/metadata options, `type`, `isbuiltin`, `newbyteorder` and
other unlisted properties are not implemented. Unsupported properties raise.
No claim of complete dtype-class or Python protocol compatibility follows from
these scalar descriptors. See [temporal operations](temporal_scaling.md) for
reduction dtype rules and [validation](development/validation.md) for evidence.

The native boundary exposes descriptor formatting/equivalence through
`ln_dtype_info.h`; callers supply output buffers. Lua binding readers borrow
immutable descriptors through `ln_lua_check_dtype`. High-level use needs no Python.

## Format a floating-point scalar

`lr.format_float_positional(value, options)` writes decimal notation.
`lr.format_float_scientific(value, options)` writes exponential notation.
A zero-dimensional floating-point array preserves its native precision,
including `float16`, `float32`, and the platform's `longdouble`.

```lua
local lr = require("luaray")
local value = lr.array(math.pi, "float32")
assert(lr.format_float_positional(value) == "3.1415927")
assert(lr.format_float_scientific(value, { exp_digits = 4 }) == "3.1415927e+0000")
assert(lr.format_float_positional(0.125, {
    unique = false, precision = 4, sign = true,
}) == "+0.1250")
```

| Option | Behavior |
| --- | --- |
| `precision` | Caps the number of digits after the decimal point. Positional formatting with `fractional = false` caps significant digits instead. |
| `unique` | Defaults to `true` for the shortest round-trip representation, subject to precision. With `false`, supply a precision to round the exact stored value. |
| `min_digits` | Sets a lower bound on significant output digits in unique mode. |
| `trim` | `"k"` keeps the digits and decimal point, `"."` trims trailing zeros, `"0"` keeps one zero after a bare point, and `"-"` trims zeros and a bare point. |
| `sign` | Requests a plus sign on nonnegative values, where applicable. |
| `pad_left`, `pad_right` | Pad with spaces to the left or right of the decimal point. `pad_right` is positional-only. |
| `exp_digits` | Pads the exponent in scientific mode. Dragon4 caps the exponent padding at five digits. |
| `fractional` | Positional-only. Defaults to `true`. Use `false` to count significant digits. |

Numeric options accept integers from 0 to 4096. Plain Lua numbers, booleans
and zero-dimensional integer and boolean arrays use double precision.

## Inspect temporal units and scalar values

`lr.datetime_data(dtype)` returns the temporal unit and its multiplier as
two Lua values. It accepts a dtype descriptor or a dtype name.

```lua
local lr = require("luaray")
local unit, multiple = lr.datetime_data(lr.dtype("datetime64[3D]"))
assert(unit == "D" and multiple == 3)
local generic, one = lr.datetime_data("timedelta64")
assert(generic == "generic" and one == 1)

assert(lr.isscalar(lr.datetime64("2025-01-01")))
assert(lr.isscalar(lr.complex(1, 2)))
assert(not lr.isscalar(lr.array(2, "int16")))
```

`lr.isscalar(value)` recognizes Lua numbers, booleans, strings, and LuaRay
complex and temporal scalar values. A zero-dimensional ndarray retains its
array type and satisfies `a.ndim == 0`.

## Call a dtype descriptor

A dtype descriptor can construct an array with its dtype. Find common types
and their aliases in `lr.types`, or use `lr.dtype(name)` for a descriptor with
a specific width, byte order, or temporal unit. A scalar input produces a
zero-dimensional array. Arrays and Lua sequences use the same dtype
conversion rules as array creation.

```lua
local lr = require("luaray")
local dtype = lr.types.int16
assert(dtype == lr.dtype("int16"))
assert(dtype(7):item() == 7)
assert(lr.array({1, 2}, dtype).dtype == "int16")
assert(lr.array_equal(dtype({3, 4, 5}), lr.array({3, 4, 5}, dtype)))
local dates = lr.dtype("datetime64[D]")
assert(dates():item().isnat)
```

Numeric descriptors accept decimal text, which can preserve values beyond
the precision of a Lua number. A call without an input creates zero,
`false`, an empty string, or `NaT`, depending on the dtype. Dtype name
constants such as `lr.int16` are strings that can be passed in array options.

## Test scalar classes

A dtype specifies storage. An abstract class groups related scalar types.
Use a class directly in `lr.issubdtype` or call its `accepts` method.

```lua
local lr = require("luaray")
assert(lr.integer:accepts("int32"))
assert(lr.issubdtype(lr.types.float32, lr.inexact))
assert(lr.issubdtype(lr.unsignedinteger, lr.number))
assert(lr.signedinteger:accepts("timedelta64[h]"))
assert(not lr.number:accepts("bool"))
assert(lr.character:accepts("U3"))
```

| Class | Direct abstract subclasses |
| --- | --- |
| `generic` | `number`, `flexible` |
| `number` | `integer`, `inexact` |
| `integer` | `signedinteger`, `unsignedinteger` |
| `inexact` | `floating`, `complexfloating` |
| `flexible` | `character` |

The same read-only tokens are available under `lr.types`. Choose a concrete
dtype such as `lr.types.int32` to create an array. Durations follow the
signed integer hierarchy in `issubdtype`. The separate Array API categories
in `isdtype` exclude durations from the integer group.

For legacy type codes, `lr.typename("d")` returns `"double precision"`.
Only the original code table is supported. For example, `"e"` is a valid
dtype code but lacks a legacy description. Prefer `lr.dtype("d").name`
for the canonical name. NumPy deprecated `typename` in 2.5.
