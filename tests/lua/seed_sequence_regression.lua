local lr = require("luaray")
local seq = lr.random.SeedSequence(42)
assert(seq.pool_size == 4 and seq.entropy == 42 and seq.n_children_spawned == 0)
assert(lr.array_equal(seq.pool, {1662858758,128880814,1875164712,753753205}))
assert(lr.array_equal(seq:generate_state(4), {3444837047,2669555309,2046530742,3581440988}))
assert(seq:generate_state(0,"uint64").size == 0)
assert(not pcall(seq.generate_state,seq,4,"int32"))
local child = seq:spawn(1)[1]
assert(seq.n_children_spawned == 1 and child.spawn_key[1] == 0)
assert(lr.array_equal(child:generate_state(2), {2684470948,3757501821}))

local key = child.spawn_key
key[1] = 7
assert(child.spawn_key[1] == 0)
local entropy = {1,2,3}
local initial = lr.random.SeedSequence(entropy,{pool_size=8})
entropy[1] = 456
assert(initial.entropy[1] == 1)
assert(not pcall(lr.random.SeedSequence,1,{pool_size=3}))
assert(not pcall(lr.random.SeedSequence,1,{spawn_key={1,-2}}))
local random_entropy = lr.random.SeedSequence()
assert(#random_entropy.entropy == 4)
assert(lr.array_equal(random_entropy.pool,lr.random.SeedSequence(random_entropy.entropy).pool))

local last = lr.random.SeedSequence(42,{n_children_spawned=(1 << 32)-2})
local children = last:spawn(2)
assert(children[2].spawn_key[1] == (1 << 32)-1)
assert(last.n_children_spawned == 1 << 32)
assert(not pcall(last.spawn,last,1) and #last:spawn(0) == 0)

local identity = lr.random.SeedSequence(42)
local first = lr.random.default_rng(identity)
local second = lr.random.default_rng(identity)
assert(first:raw_hex() == second:raw_hex())
assert(rawequal(first,lr.random.default_rng(first)))
identity:spawn(1)
assert(first:spawn(1)[1]:raw_hex() == "77ad79cb131f4097")
assert(second:spawn(1)[1]:raw_hex() == "123cbb7eb40465f6")
assert(identity.n_children_spawned == 3)
first:reseed(identity)
assert(first:raw_hex() == lr.random.default_rng(42):raw_hex())
first:reseed(42)
assert(first:spawn(1)[1]:raw_hex() == "eaafbebf7f55d256")
assert(identity.n_children_spawned == 3)
