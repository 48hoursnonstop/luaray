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
