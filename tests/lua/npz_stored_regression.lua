local lr = require("luaray")

local a = lr.array({{1, 2, 3}, {4, 5, 6}}, "int16").T
local n = lr.arange(12):reshape({3, 4})
n = lr.flip(n)
local path = os.tmpname()
assert(os.remove(path))
lr.savez(path, {a, n, files = lr.array(7, "uint64"), ["δ"] = lr.array("木", "U")})

do
  local z <close> = lr.load(path .. ".npz")
  assert(#z == 4)
  assert(lr.array_equal(z.arr_0, a) and z.arr_0.flags.f_contiguous)
  assert(lr.array_equal(z["arr_1.npy"], n) and z["arr_1.npy"].flags.c_contiguous)
  assert(z:get("files"):item() == 7 and z:get("unknown", 2) == 2)
  assert(z["δ"]:item() == "木")
  local names = z.files
  names[1] = "changed"
  assert(z.files[1] == "arr_0")
  local count = 0
  for name, array in pairs(z) do
    assert(lr.array_equal(array, z:get(name)))
    count = count + 1
  end
  assert(count == 4)
  local copy = z.arr_0
  copy[1][1] = 21
  assert(z.arr_0[1][1] == 1)
end

local z = lr.load(path .. ".npz", {max_header_size = 1})
assert(not pcall(z.get, z, "arr_0"))
assert(z:close())
assert(z:close())
assert(not pcall(z.get, z, "arr_0"))
assert(os.remove(path .. ".npz"))

local stream = assert(io.tmpfile())
assert(stream:write("reserved"))
lr.savez(stream, {sample = n})
assert(io.type(stream) == "file")
assert(stream:seek("set", 8) == 8)
local archive = lr.load(stream)
assert(lr.array_equal(archive.sample, n))
assert(archive:close() and io.type(stream) == "file")
assert(stream:close())

local empty = assert(io.tmpfile())
lr.savez(empty)
assert(empty:seek("set", 0) == 0)
local blank = lr.load(empty)
assert(#blank == 0 and blank:get("arr_0") == nil)
assert(blank:close() and empty:close())

assert(not pcall(lr.savez, path, {[2] = a}))
assert(not pcall(lr.savez, path, {a, arr_0 = a}))
assert(not pcall(lr.savez, path, {["bad\0name"] = a}))
assert(not pcall(lr.savez, path, {["bad\255name"] = a}))
