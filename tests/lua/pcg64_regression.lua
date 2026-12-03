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

local source = lr.random.PCG64(17)
local source_rng = lr.random.Generator(source)
source_rng:random(1, "float32")
local saved = source.state
assert(saved.bit_generator == "PCG64" and saved.has_uint32 == 1)
assert(#saved.state.state == 32 and #saved.state.inc == 32)
local expected = source_rng:random(4, "float32")
source.state = saved
assert(lr.array_equal(source_rng:random(4, "float32"), expected))
local clone = lr.random.PCG64(0)
clone.state = source.state
clone:advance("0x10000000000000000000000000")
clone:advance("-0x10000000000000000000000000")
assert(source:raw_hex() == clone:raw_hex())
local previous = source.state.state.state
local invalid = source.state
invalid.state.inc = "xyz"
assert(not pcall(function() source.state = invalid end))
assert(source.state.state.state == previous)
assert(not pcall(source.advance, source, "0x100000000000000000000000000000000"))
assert(not pcall(source.advance, source, "0x\0"))

local original = lr.random.PCG64(42)
local at = original.state.state.state
local later = original:jumped()
assert(later ~= original and original.state.state.state == at)
assert(later:jumped(-1).state.state.state == at)
local twice = original:jumped(2)
assert(twice.state.state.state == later:jumped().state.state.state)
assert(not pcall(original.jumped,original,"invalid"))
assert(original.state.state.state == at)
