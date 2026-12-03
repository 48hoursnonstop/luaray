local lr = require("luaray")
local calls = 0
local f = lr.vectorize(function(x, y)
  calls = calls + 1
  return x+y, x>y
end)
local sums, flags = f({1, 2}, {{0}, {9}})
assert(calls == 4)
assert(lr.array_equal(sums, {{1, 2}, {10, 11}}))
assert(lr.array_equal(flags, {{true, true}, {false, false}}))
local scalar = lr.vectorize(function(x) return x*2 end)(3)
assert(scalar.ndim == 0 and scalar:item() == 6)

local words = lr.vectorize(function(x) return x==1 and "é" or "longer" end)({1,2,1})
assert(lr.array_equal(words, {"é","longer","é"}))
assert(lr.dtype(words.dtype).itemsize == 6*4)

local exclude = lr.vectorize(function(n, weights) return n*lr.sum(weights) end, {excluded={2}})
assert(lr.array_equal(exclude({1, 2, 3}, lr.arange(5)), {10, 20, 30}))
local typed = lr.vectorize(lr.types.float32)
assert(typed({1, 2}).dtype == "float32")

local empty = lr.vectorize(function() error("empty arrays must not invoke the callback") end,
                           {otypes={"int8","bool"}})
local zero, zero_bool = empty(lr.empty({0, 2}))
assert(zero.size==0 and zero.shape[2]==2 and zero.dtype=="int8")
assert(zero_bool.size==0 and zero_bool.dtype=="bool")

assert(not pcall(f, lr.empty({0}), 1))
assert(not pcall(lr.vectorize, 3))
assert(not pcall(lr.vectorize, f, {otypes={}}))
assert(not pcall(lr.vectorize, f, {excluded={"a"}}))
assert(not pcall(lr.vectorize(function(x) return {x} end), {1}))
assert(not pcall(lr.vectorize(function(x) if x==1 then return x else return x,x end end), {1,2}))
