local lr = require("luaray")

local path = os.tmpname()
do
  local file <close> = assert(io.open(path, "wb"))
  assert(file:write("columns\r\n# ignored\r\n1,2,3\r\n4,5,6\r\n"))
end
local values = lr.loadtxt(path, {delimiter=",", skiprows=1, usecols={-1,1}, ndmin=2})
assert(os.remove(path))
assert(lr.array_equal(values, {{3,1},{6,4}}))

local borrowed <close> = assert(io.tmpfile())
assert(borrowed:write("# header\n1\n2\n3\n"))
assert(borrowed:seek("set"))
assert(lr.loadtxt(borrowed, {max_rows=1}):item() == 1)
assert(io.type(borrowed) == "file" and borrowed:read("*l") == "2")

local consumed = 0
local many = lr.loadtxt(function()
  consumed = consumed + 1
  return "1 2 -3"
end, {max_rows=4097, dtype="int16", ndmin=2})
assert(consumed == 4097)
assert(many.shape[1] == 4097 and many.shape[2] == 3)
assert(many:get(4097,3) == -3 and lr.sum(many) == 0)
assert(lr.loadtxt({"18446744073709551615"}, {dtype="uint64"}).dtype == "uint64")
assert(not pcall(lr.loadtxt, {"18446744073709551616"}, {dtype="uint64"}))
assert(not pcall(lr.loadtxt, {"1", "2 3"}))
assert(lr.loadtxt({"1", "2 3"}, {usecols=1, unpack=true}):get(2) == 2)

print("Loadtxt numeric regression passed")
