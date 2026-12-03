local lr = require("luaray")
local parent = lr.random.default_rng(42)
local replay = lr.random.default_rng(42)
assert(#parent:spawn(0) == 0)
assert(not pcall(parent.spawn, parent, -1))
assert(not pcall(parent.spawn, parent, 1.5))
assert(not pcall(parent.spawn, parent, math.maxinteger))

local a = parent:spawn(1)[1]
local b = parent:spawn(2)
assert(a:raw_hex() == "eaafbebf7f55d256")
assert(b[1]:raw_hex() == "77ad79cb131f4097")
assert(b[2]:raw_hex() == "123cbb7eb40465f6")
assert(parent:raw_hex() == replay:raw_hex())

parent:random(3, "float32")
replay:random(3, "float32")
local child = parent:spawn(1)[1]
assert(parent:random(nil, "float32") == replay:random(nil, "float32"))
assert(parent:raw_hex() == replay:raw_hex())
local grandchild = child:spawn(1)[1]
parent, child = nil, nil
collectgarbage("collect")
assert(#grandchild:raw_hex() == 16)
grandchild:reseed(42)
assert(grandchild:spawn(1)[1]:raw_hex() == "eaafbebf7f55d256")

local entropy = {0,5,4294967297,7,2}
local mixed = lr.random.default_rng(entropy)
entropy[1] = 321
assert(mixed:raw_hex() == "ec9d7381db6e94d4")
assert(mixed:spawn(2)[2]:raw_hex() == "fba8b9870c43f5c6")
assert(lr.random.default_rng({}):raw_hex() == lr.random.default_rng(0):raw_hex())
assert(not pcall(lr.random.default_rng, {[1]=2,[3]=7}))
assert(not pcall(lr.random.default_rng, {3, foo=1}))
assert(not pcall(lr.random.default_rng, {1,-1}))
assert(not pcall(lr.random.default_rng, {1,0.5}))
assert(type(lr.random.default_rng()) == "userdata")

local fresh = lr.random.default_rng({1,2,3})
local expected = lr.random.default_rng({1,2,3})
assert(not pcall(fresh.reseed, fresh, {1,-2}))
assert(fresh:raw_hex() == expected:raw_hex())
assert(fresh:spawn(1)[1]:raw_hex() == expected:spawn(1)[1]:raw_hex())
fresh:reseed({1,2,3})
assert(fresh:raw_hex() == lr.random.default_rng({1,2,3}):raw_hex())
