local lr = require("luaray")

local bits = lr.random.PCG64DXSM(42)
local rng = lr.random.Generator(bits)
assert(rng.bit_generator == bits and lr.random.default_rng(bits) == rng)
local start = bits.state
assert(start.bit_generator == "PCG64DXSM")
assert(bits:jumped():raw_hex() == "aa145b0c5aaaf0fb")
assert(bits:spawn(1)[1]:raw_hex() == "be63b562eb8a888f")
assert(bits:raw_hex() == "ab1c50338e63481d")
bits:advance(-1)
assert(bits.state.state.state == start.state.state)

local classic = lr.random.PCG64(42)
assert(not pcall(function() bits.state = classic.state end))
assert(not pcall(function() classic.state = start end))
assert(bits:raw_hex() == "ab1c50338e63481d")
assert(not pcall(lr.random.PCG64DXSM, bits))
assert(not pcall(lr.random.PCG64DXSM, 42, 1))
assert(not pcall(lr.random.PCG64DXSM, -1))

local seed = lr.random.SeedSequence(42)
rng:reseed(seed)
assert(bits.seed_seq == seed)
assert(seed.n_children_spawned == 0)
local child = rng:spawn(1)[1]
assert(child.bit_generator.state.bit_generator == "PCG64DXSM")
assert(child:raw_hex() == "be63b562eb8a888f")
assert(seed.n_children_spawned == 1)
rng:reseed(42)
assert(bits:raw_hex() == "ab1c50338e63481d")
bits.state = start
assert(bits:raw_hex() == "ab1c50338e63481d")
