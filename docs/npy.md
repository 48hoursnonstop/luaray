---
docs_examples: true
---

# Saving and loading NPY and NPZ arrays

`lr.save(file, array)` writes individual arrays in NumPy's NPY format.
`lr.load(file)` recognizes NPY arrays and NPZ archives from their contents.
An NPY record stores its dtype, shape, storage order, and element bytes.
Supply a path or an open Lua file handle.

```lua
local lr = require("luaray")
local source = lr.asfortranarray(lr.array({{1, 2, 3}, {5, 7, 11}}, "int16"))
local file = assert(io.tmpfile())
lr.save(file, source)
assert(file:seek("set", 0) == 0)
local values = lr.load(file)
assert(lr.array_equal(source, values))
assert(values.dtype == "int16" and values.flags.f_contiguous)
assert(file:close())
```

Saving to a path appends `.npy` if the path lacks the suffix. Loading takes the
path exactly as written. An open handle stays open and advances by one record.

```lua
local file = assert(io.tmpfile())
lr.save(file, lr.array(7, "uint8"), {version = 2})
lr.save(file, lr.array(11, "uint8"), {version = 3})
assert(file:seek("set", 0) == 0)
assert(lr.load(file):item() == 7)
assert(lr.load(file):item() == 11)
assert(file:close())
```

Output defaults to version 1.0. The `version` option selects 1.0, 2.0 or 3.0
using integers 1, 2 or 3. Loading accepts all three and checks the header
length before reading it. Use `max_header_size` to set the byte limit, which
defaults to 10,000.

The supported descriptors cover native numeric and temporal types and
fixed-width byte strings and Unicode. Use [binary array files](raw_files.md)
for raw values whose dtype and shape are stored separately.

## Map an NPY payload

Pass `mmap_mode = "r"` to `lr.load` to use an NPY file’s payload as the
array’s storage. Use `"r+"` for shared writes or `"c"` for a private
copy-on-write mapping. The header supplies the dtype, shape and memory
order. NPZ members load as independent arrays.

```lua
local file = assert(io.tmpfile())
lr.save(file, lr.array({1, 2, 3}, "int32"))
assert(file:seek("set", 0))
local mapped = lr.load(file, {mmap_mode = "r+"})
mapped[2] = 42
mapped:flush()
assert(file:seek("set", 0))
assert(lr.load(file)[2] == 42)
assert(file:close())
```

## Create a mapped NPY file

`lr.open_memmap(path, options)` opens an existing NPY file or creates one
with `mode = "w+"`. Creation requires `shape` and accepts `dtype`, `order`
and `version`. It writes the header to the given path and extends the file
for the array’s data. Call `:flush()` to synchronize changes.

```lua
local path = os.tmpname()
local cleanup <close> = setmetatable({path}, {
  __close = function(file) os.remove(file[1]) end
})
local mapped = lr.open_memmap(path, {mode = "w+", shape = {2, 3}, dtype = "float32"})
mapped[2][3] = 12.5
mapped:flush()
assert(lr.open_memmap(path, {mode = "r"})[2][3] == 12.5)
```

## Store multiple arrays in an NPZ file

`lr.savez(file, arrays)` writes a ZIP archive with one NPY member per array.
Named fields become member names, and positional values receive names
`arr_0`, `arr_1`, and so on. Saving to a path adds `.npz` when needed.

```lua
local lr = require("luaray")
local file = assert(io.tmpfile())
lr.savez(file, {lr.arange(4), matrix = lr.eye(2, 2)})
assert(file:seek("set", 0) == 0)

do
  local archive <close> = lr.load(file)
  assert(#archive == 2 and archive.files[1] == "arr_0")
  assert(lr.array_equal(archive.arr_0, lr.arange(4)))
  assert(lr.array_equal(archive:get("matrix.npy"), lr.eye(2, 2)))
end
assert(file:close())
```

NPZ input must be seekable. Reading a member validates its CRC-32 and returns
a writable array or the bytes of a member with other contents.
`archive.files` lists the names and `archive:get(name, default)` reads a
member by name. `archive:close()` closes archives opened by path. Lua
to-be-closed variables also close them at scope exit. Handles supplied by the
caller stay open.

Use `lr.savez_compressed(file, arrays)` to write Deflate-compressed members.
Both functions accept the same inputs. Loading recognizes stored and
Deflate-compressed entries in ZIP32 and ZIP64 archives. Saving uses ZIP64
when sizes, offsets, or member counts exceed ZIP32 fields. The in-memory
array and compressed member must each fit in the process address space.

```lua
local lr = require("luaray")
local file = assert(io.tmpfile())
local source = lr.zeros({128, 128}, "int16")
lr.savez_compressed(file, {samples = source})
assert(file:seek("end") < source.nbytes)
assert(file:seek("set", 0) == 0)
local archive <close> = lr.load(file)
assert(lr.array_equal(archive.samples, source))
assert(archive:close() and file:close())
```

## Validation

**1,588 cases / 34,411 checks** passed with NumPy 2.5.5 for NPY files. The
checks read and write NPY 1.0, 2.0 and 3.0 arrays, preserve C and Fortran
storage, validate stream offsets and compare bytes for supported descriptors.
NPZ tests cover files written and read by NumPy and LuaRay, CRC-32 checks,
stored and Deflate members, and ZIP64 directories. Both implementations
opened a ZIP64 archive written by LuaRay with 65,536 arrays.
See the [PKWARE ZIP specification](https://pkware.cachefly.net/webdocs/casestudies/APPNOTE.TXT)
for the archive format.
