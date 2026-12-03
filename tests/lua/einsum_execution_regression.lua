local lr = require("luaray")
local x = lr.array({{1, 2}, {3, 4}})
local y = lr.array({{5, 6}, {7, 8}})
local z = lr.array({{1, 0}, {0, 1}})
local expression = "ij,jk,kl->il"
local path = lr.einsum_path(expression, x, y, z, {optimize = "optimal"})
local expected = lr.matmul(x, y)
assert(lr.array_equal(lr.einsum(expression, x, y, z, {optimize = "greedy"}), expected))
assert(lr.array_equal(lr.einsum(expression, x, y, z, {optimize = path}), expected))

local rounded = lr.einsum("i,i->i", {-1.0}, {0.0}, {optimize = true})
assert(lr.signbit(rounded):tolist()[1])
assert(not lr.signbit(lr.einsum("i,i->i", {-1.0}, {0.0})):tolist()[1])

local overflow = lr.einsum("i,i,i->", {1e308}, {1e308}, {1e-308})
local finite = lr.einsum("i,i,i->", {1e308}, {1e308}, {1e-308},
    {optimize = {"einsum_path", {2, 3}, {1, 2}}})
assert(overflow == math.huge and finite > 9e307 and finite < math.huge)

local repeated = lr.einsum("ii->i", x, {optimize = true})
assert(lr.shares_memory(repeated, x))
local wide = lr.zeros({2, 2}, "float64")
assert(rawequal(lr.einsum("ij,jk->ik", lr.ones({2, 2}, "float32"),
    lr.ones({2, 2}, "float32"), {optimize = true, dtype = "float32", out = wide}), wide))
assert(wide:tolist()[1][2] == 2)

local untouched = x:copy()
assert(not pcall(lr.einsum, expression, x, y, z,
    {optimize = {"einsum_path", {1, 2}}, out = x}))
assert(lr.array_equal(x, untouched))
assert(not pcall(lr.einsum, expression, x, y, z, {optimize = true, out = false}))
assert(rawequal(lr.einsum(expression, x, y, z, {optimize = path, out = x}), x))
assert(lr.array_equal(x, expected))
