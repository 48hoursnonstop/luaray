local lr = require("luaray")

local a = lr.array({1, 2, 3, 4}, "int16")
local b = lr.array({5, 6, 7, 8}, "int16")
local mask = lr.array({2, 0, 255, 0}, "uint8")
local it <close> = lr.nditer({a, b, mask}, {
  flags = {"buffered", "external_loop"},
  op_flags = {{"readwrite", "writemasked"}, {"readwrite", "writemasked"}, {"readonly", "arraymask"}},
  op_dtypes = {"S4", "float64", false},
  casting = "unsafe",
  buffersize = 4
})
local text, numbers, selected = it:next()
assert(lr.shares_memory(selected, mask))
text:fill("bad")
text:set("9", 1)
text:set("11", 3)
numbers:fill(22)
it:close()
assert(lr.array_equal(a, {9, 2, 11, 4}))
assert(lr.array_equal(b, {22, 6, 22, 8}))

local bool = lr.array({false, true, true, false}, "bool")
local direct <close> = lr.nditer({a, bool}, {
  flags = {"buffered", "external_loop"},
  op_flags = {{"readwrite", "writemasked"}, {"readonly", "arraymask"}}
})
local view = direct:next()
assert(lr.shares_memory(view, a))
view:fill(27)
assert(lr.array_equal(a, {27, 27, 27, 27}))

local live <close> = lr.nditer({a, bool}, {
  flags = {"buffered", "external_loop"},
  op_flags = {{"readwrite", "writemasked"}, {"readonly", "arraymask"}},
  op_dtypes = {"float64", false},
  casting = "unsafe"
})
local chunk = live:next()
chunk:fill(34)
bool:set(true, 1)
live:close()
assert(lr.array_equal(a, {34, 34, 34, 27}))

print("Ndarray iterator mask regression passed")
