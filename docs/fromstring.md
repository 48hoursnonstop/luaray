---
docs_examples: true
---
# Reading text files and strings

## Read a table with loadtxt

`lr.loadtxt(source, options)` reads a table from a path, open file,
sequence of lines, or function that returns successive lines. The default
dtype is `float64`. Whitespace separates fields by default, and `#` starts a
comment. Use a literal one-character `delimiter` for a delimited file.
`skiprows` skips physical lines and `max_rows` counts data rows. `usecols`
uses one-based column numbers and negative numbers count from the end.
Set `ndmin = 2` to keep the row and column dimensions.

```lua
local lr = require("luaray")
local table_data = lr.loadtxt({
  "# x,y",
  "1,2",
  "3,4"
}, {delimiter = ",", dtype = "int16", ndmin = 2})
assert(lr.array_equal(table_data, {{1, 2}, {3, 4}}))
```

Set `quotechar` to allow comments and delimiters inside a quoted field.
Double the quote character to insert it literally. Use `"U"` to infer a
Unicode width or pass a fixed width such as `"U12"`. A byte-string dtype
such as `"S8"` encodes retained text as Latin-1.

```lua
local lr = require("luaray")
local parts = lr.loadtxt({'A,"frame, #1"', 'B,"a""b"'}, {
  dtype = "U", delimiter = ",", quotechar = '"'
})
assert(parts:get(1, 2) == "frame, #1")
assert(parts:get(2, 2) == 'a"b')
```

Use `converters` to transform each field before storage. Pass a function
for every selected column or a table keyed by the source column number.
The callback receives the field as text. A converter attached to a
repeated `usecols` entry applies to the first occurrence.

```lua
local lr = require("luaray")
local values = lr.loadtxt({"1,missing", "2,3"}, {
  delimiter = ",",
  converters = {[2] = function(field)
    return field == "missing" and 0 or tonumber(field)
  end}
})
assert(lr.array_equal(values, {{1, 0}, {2, 3}}))

local dates = lr.loadtxt({"2021-01-01", "NaT"}, {dtype = "datetime64[D]"})
assert(tostring(dates:get(1)) == "2021-01-01")
assert(lr.isnat(dates):get(2))
```

## Read missing values with genfromtxt

`lr.genfromtxt(source, options)` accepts the same text sources as
`lr.loadtxt` and supports booleans, integers, float16, float32, float64,
complex64, complex128, Unicode strings and byte strings.
Empty fields default to `false` for booleans, `-1` for signed integers and
NaN for floats. Supply a nonnegative fill for missing unsigned fields.
Use `filling_values` for every column or pass a list in selected-column order. Set
`loose = false` to require numbers or declared missing values.
`missing_values` can be a comma-separated string for all columns or
a list of markers in selected-column order. Successfully parsed
numbers retain their values.

```lua
local lr = require("luaray")
local data = lr.genfromtxt({"x,y", "1,NA", ",2"}, {
  delimiter = ",", skip_header = 1, missing_values = "NA",
  filling_values = {-10, -20}, loose = false, ndmin = 2
})
assert(lr.array_equal(data, {{1, -20}, {-10, 2}}))
```

For integer arrays, use a decimal string to give a fill outside the
range of a signed Lua integer. Decimal input for 64-bit integers retains
all bits. Boolean fields accept `True` and `False` in either case.

```lua
local lr = require("luaray")
local data = lr.genfromtxt({"1,NA", "2,3"}, {
  delimiter = ",", dtype = "uint64", filling_values = "18446744073709551615"
})
assert(data.dtype == "uint64" and data:get(2, 2) == 3)
```

Complex fields use `j` for the imaginary component. Optional
parentheses may enclose the value. Empty fields default to NaN
in the real component and zero in the imaginary component.
Use a number, a complex scalar or a complex string for the fill.

```lua
local lr = require("luaray")
local data = lr.genfromtxt({"(1-2j),NA"}, {
  delimiter = ",", dtype = "complex64", filling_values = "2j"
})
assert(data:get(1).imag == -2 and data:get(2).imag == 2)
```

Use `"U"` or `"S"` to infer a string width, or specify a width
such as `"U12"`. Byte strings encode UTF-8 input text as Latin-1.
In loose mode, text outside Latin-1 uses the ASCII fill, which defaults
to `"???"`.
Set `autostrip = true` to trim the whitespace around each field.
An empty string is a valid string field and stays empty.

```lua
local lr = require("luaray")
local names = lr.genfromtxt({"alpha, ñ ", "beta, é "}, {
  delimiter = ",", dtype = "U", autostrip = true
})
assert(names:get(1, 2) == "ñ" and names:get(2, 2) == "é")
```

`skip_header` counts input lines. `max_rows` counts accepted rows.
`skip_footer` drops the final records before conversion, excluding
blank and comment-only lines from the count. Choose either a positive
`skip_footer` or `max_rows` for a read.
For malformed rows, NumPy compares the physical line number from the
first data row with the record cutoff. A comment or blank line can
therefore put a malformed row in the footer and retain a later valid row.
`usecols` uses one-based indices and resolves negative indices from
the first data row. `invalid_raise = false` skips rows with incompatible
column counts and emits Lua warnings. The current reader handles
homogeneous arrays with whitespace, literal delimiters or fixed widths.
For fixed-width text, set `delimiter` to an integer width or a list of
widths. Widths count Unicode characters. A width of zero in the list
gives an empty field.

```lua
local lr = require("luaray")
local table_data = lr.genfromtxt({"001020", "003040"}, {
  delimiter = {3, 3}, dtype = "int32"
})
assert(lr.array_equal(table_data, {{1, 20}, {3, 40}}))
```

```lua
local lr = require("luaray")
local data = lr.genfromtxt({"x,y", "1,2", "3,4", "end of export", "# note"}, {
  delimiter = ",", skip_header = 1, skip_footer = 1
})
assert(lr.array_equal(data, {{1, 2}, {3, 4}}))
```

## Write a table with savetxt

`lr.savetxt(destination, array, options)` writes a one- or two-dimensional
array to a path or an open file. A vector writes one value per line.
`fmt` accepts one format for every column, a format per column, or a format
for the full row. The default is `"%.18e"`. Set `delimiter` and `newline`
to choose the separators, and use `header` and `footer` for notes prefixed
with `comments`.

```lua
local lr = require("luaray")
local file <close> = assert(io.tmpfile())
lr.savetxt(file, {{1.25, 2}, {3.75, 4}}, {
  delimiter = ",", fmt = {"%.2f", "%d"}, header = "x,count"
})
assert(file:seek("set"))
local samples = lr.loadtxt(file, {delimiter = ",", ndmin = 2})
assert(lr.array_equal(samples, {{1.25, 2}, {3.75, 4}}))
```

## Parse a string with fromstring

Use `lr.fromstring(text, {sep = ",", dtype = "float64"})` to read delimited
values into an owned one-dimensional array. The separator is required.
The default dtype is float64.

```lua
local lr = require("luaray")
local values = lr.fromstring("1, 2, -3", {sep = ",", dtype = "int16"})
assert(values[1] == 1 and values[3] == -3)
assert(values.flags.owndata)
```

A separator can contain multiple characters. Whitespace in the separator
matches runs of ASCII whitespace. A separator containing only whitespace
splits successive values separated by whitespace.

```lua
local xy = lr.fromstring("3.5\t -2.0", {sep = " "})
assert(xy[1] == 3.5 and xy[2] == -2)
local pair = lr.fromstring("1 :: 2", {sep = "::"})
assert(pair.size == 2)
```

Use `count` to read a prefix. A negative count reads to the end. A count of
zero returns an empty array. A positive count requires that many parsed values.
This last rule avoids the uninitialized tail that NumPy 2.5.5 can return
when the input ends early.

```lua
local prefix = lr.fromstring("1,2,skip", {sep = ",", count = 2})
assert(prefix.size == 2 and prefix[2] == 2)
assert(not pcall(lr.fromstring, "1", {sep = ",", count = 2}))
```

Supported formats include integers, Boolean, real floating point, complex64,
complex128 and integer ticks for temporal dtypes. Integer text uses the native
scanner's casting rules. Fixed-width strings and clongdouble do not have a
source text loop. Use `frombuffer` for binary data.

Text ingestion passed **8,848 cases / 50,732 checks** with NumPy 2.5.5. This includes 60 short-count safety cases. LuaRay rejects these requests before returning any array. The remaining cases cover raw values, dtype and shape, delimiter grammar, overflow, extended precision, complex components, large inputs and malformed data. The Lua regression and native span tests passed.
