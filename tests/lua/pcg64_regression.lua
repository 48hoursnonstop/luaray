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

local seed = lr.random.SeedSequence(42)
local associated = lr.random.PCG64(seed)
assert(associated.seed_seq == seed)
assert(lr.random.default_rng(seed).bit_generator.seed_seq == seed)

local tree = lr.random.PCG64({1,3,5})
tree:spawn(2)
local healthy = tree.state.state.state
local identity = tree.seed_seq
assert(tree.seed_seq == identity and tree.state.state.state == healthy)
assert(identity.n_children_spawned == 2)
assert(identity.entropy[1] == 1)
local later = tree:spawn(1)[1]
assert(later.seed_seq.spawn_key[1] == 2 and identity.n_children_spawned == 3)
local next_seed = identity:spawn(1)[1]
assert(next_seed.spawn_key[1] == 3)
lr.random.Generator(tree):reseed(17)
assert(tree.seed_seq.entropy == 17 and tree.seed_seq.n_children_spawned == 0)
assert(identity.n_children_spawned == 4)

local system = lr.random.PCG64()
local replay = lr.random.PCG64(system.seed_seq)
assert(system:raw_hex() == replay:raw_hex())
