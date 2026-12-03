local lr = require("luaray")

local path = os.tmpname()
lr.savetxt(path, {{1.25, 2}, {-3.75, 4}}, {
  delimiter = "%", fmt = {"%.2f", "%d"}, header = "x,n"
})
assert(not pcall(lr.savetxt, path, {1.25}, {fmt = "%x", header = "invalid"}))
assert(lr.array_equal(lr.loadtxt(path, {delimiter = "%"}), {{1.25, 2}, {-3.75, 4}}))
assert(os.remove(path))

local file <close> = assert(io.tmpfile())
local wide = lr.fromstring("18446744073709551615 9223372036854775808", {
  dtype = "uint64", sep = " "
})
lr.savetxt(file, lr.flip(wide), {fmt = "%+d"})
assert(file:seek("set"))
assert(file:read("*a") == "+9223372036854775808\n+18446744073709551615\n")
assert(io.type(file) == "file")

local complex <close> = assert(io.tmpfile())
lr.savetxt(complex, {lr.complex(1.5, -2.75)}, {fmt = "%.3g"})
assert(complex:seek("set"))
assert(complex:read("*a") == " (1.5-2.75j)\n")

print("Savetxt text output regression passed")
