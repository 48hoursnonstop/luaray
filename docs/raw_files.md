---
docs_examples: true
---
# Binary array files

`lr.fromfile(file, {dtype = "float64"})` reads native binary elements into an
owned one-dimensional ndarray. `array:tofile(file)` writes the array in
logical C order. Each function accepts a file path or an open Lua file handle.

```lua
local lr = require("luaray")
local source = lr.array({{1, 2}, {3, 4}}, "int16")
local file = assert(io.tmpfile())
lr.transpose(source):tofile(file)
assert(file:seek("set", 0) == 0)
local values = lr.fromfile(file, {dtype = "int16"})
assert(values.size == 4 and values[2] == 3)
assert(file:close())
```

Read controls are `dtype` (default float64), `count` and `offset`. The byte
offset is relative to the current position. A negative count reads all
complete items from the current position of a seekable file. A positive count
reads up to that many items, and the result contains only full items.

```lua
local file = assert(io.tmpfile())
assert(file:write("xx" .. string.pack("<i2i2", 7, 9)))
assert(file:seek("set", 0) == 0)
local first = lr.fromfile(file, {dtype = "int16", offset = 2, count = 1})
assert(first[1] == 7 and file:seek() == 4)
assert(file:close())
```

The examples use the native little-endian byte order on the tested platform.
The file format stores only element bytes. Keep the dtype, byte order and
shape separately when sharing files. Opening an output by path replaces the
file. Passing an open handle writes at its current position and leaves it open.
This API currently handles binary data. For an in-memory string of numeric text,
see [Reading numeric text](fromstring.md).

## Validation

**2,826 cases / 34,186 checks** passed with NumPy 2.5.5. The suite compares binary bytes, dtype and shape, counts, signed offsets, final stream position, and C-order writes from transposed, reversed and read-only arrays. Binary I/O accepts native descriptors with nonzero itemsize. Text streams and additional file formats have separate compatibility scopes.

## Map data from a file

`lr.memmap(path, options)` creates an ndarray whose elements are backed by a
regular file. The default dtype is `uint8`. The `offset` counts bytes from
the start of the file, and `order` accepts `"C"` or `"F"`. Omit `shape`
to infer a vector from the complete elements in the remaining bytes.

| Mode | Behavior |
| --- | --- |
| `"r"` | Read an existing file. |
| `"r+"` | Share writes with an existing file and extend it when an explicit shape requires it. |
| `"w+"` | Create or truncate the file. A shape is required. |
| `"c"` | Write to a private copy-on-write mapping without changing the file. |

Views keep the mapping alive and can call `:flush()` to synchronize shared
writes. They expose `.filename`, `.mode` and the mapping’s original
`.offset`. Keep the mapped file’s size stable while its bytes are mapped.
This interface uses regular files on POSIX. [mmap](https://man7.org/linux/man-pages/man2/mmap.2.html) · [msync](https://man7.org/linux/man-pages/man2/msync.2.html)

```lua
local path = os.tmpname()
local cleanup <close> = setmetatable({path}, {
  __close = function(file) os.remove(file[1]) end
})
local mapped = lr.memmap(path, {mode = "w+", shape = {2, 2}, dtype = "int16"})
mapped[2][1] = 42
mapped:flush()
local persisted = lr.memmap(path, {mode = "r", dtype = "int16"})
assert(persisted[3] == 42 and not persisted.flags.writeable)
```

You can also map an open file with `lr.memmap(handle, options)`. Mapping
flushes pending writes, preserves the stream position and stays valid after
you close the handle. `.filename` is `nil` for Lua file handles. With an
already-open file, mode `"w+"` preserves its contents and extends it as
needed, like `"r+"`.
