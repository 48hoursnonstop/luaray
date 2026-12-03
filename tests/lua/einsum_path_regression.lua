local lr = require("luaray")
local a, b, c = lr.ones({15, 4}), lr.ones({4, 7}), lr.ones({7, 3})
local expression = "ij,jk,kl->il"
local path, report = lr.einsum_path(expression, a, b, c)
assert(path[1] == "einsum_path" and #path == 3)
assert(path[2][1] == 2 and path[2][2] == 3)
assert(path[3][1] == 1 and path[3][2] == 2)
assert(report.naive_flops == 3780 and report.optimized_flops == 529)
assert(report.naive_scaling == 4 and report.optimized_scaling == 3)
assert(report.largest_intermediate == 45 and report.steps[1].elements == 12)

local forced, exact = lr.einsum_path(expression, a, b, c, {optimize = path})
assert(forced[2] ~= path[2] and exact.optimized_flops == report.optimized_flops)
local direct = lr.einsum_path(expression, a, b, c, {optimize = {"optimal", 0}})
assert(#direct == 2 and #direct[2] == 3)

local function bad(options)
  assert(not pcall(lr.einsum_path, expression, a, b, c, options))
end
bad({optimize = {"einsum_path", {1, 1, 3}}})
bad({optimize = {"einsum_path", {2}}})
bad({optimize = {"einsum_path", {1, 2}, [4] = {1, 2}}})
bad({optimize = {"einsum_path", {[1] = 1, [3] = 3}}})
bad({optimize = {"greedy", math.huge}})
bad({optimize = {"greedy", 0/0}})
bad({out = a})

local args = {}
for i = 1, 8 do args[i] = lr.ones({2}) end
args[9] = {optimize = "optimal"}
assert(not pcall(lr.einsum_path, "i,i,i,i,i,i,i,i->", table.unpack(args)))

local shape = {}
for i = 1, 64 do shape[i] = 1 end
local high = lr.ones(shape)
local _, high_report = lr.einsum_path("...->...", high)
assert(high_report.naive_scaling == 64 and high_report.largest_intermediate == 1)
