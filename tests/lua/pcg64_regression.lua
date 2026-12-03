local lr = require("luaray")
local bits = lr.random.PCG64(42)
local rng = lr.random.Generator(bits)
assert(rng == lr.random.default_rng(bits))
assert(rng.bit_generator == bits)
local control = lr.random.default_rng(42)
assert(lr.array_equal(rng:random(3,"float32"),control:random(3,"float32")))
local scalar = bits:random_raw()
assert(scalar.ndim == 0 and scalar.dtype == "uint64")
control:raw_hex()
bits:random_raw({2,3},false)
for _=1,6 do control:raw_hex() end
assert(rng:random(nil,"float32") == control:random(nil,"float32"))
assert(bits:raw_hex() == control:raw_hex())
assert(bits:random_raw({2,0}).size == 0)
assert(not pcall(bits.random_raw,bits,-1))
assert(not pcall(bits.random_raw,bits,2,"false"))
assert(not pcall(lr.random.Generator,{}))
assert(not pcall(lr.random.PCG64,bits))

local children = bits:spawn(2)
assert(children[1]:raw_hex() == "eaafbebf7f55d256")
assert(children[2]:raw_hex() == "77ad79cb131f4097")
assert(lr.random.default_rng(42).bit_generator:raw_hex() == lr.random.default_rng(42):raw_hex())

local weak = setmetatable({}, {__mode="v"})
do
  local child = lr.random.default_rng(7)
  weak[1], weak[2] = child, child.bit_generator
end
collectgarbage("collect")
collectgarbage("collect")
assert(weak[1] == nil and weak[2] == nil)
