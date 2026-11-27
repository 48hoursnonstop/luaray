local lr = require("luaray")

local input = lr.arange(12):astype("int16"):reshape({3, 4})
local result = lr.ones({1, 4}, "int16")
local iter <close> = lr.nditer({input, result}, {
  flags = {"buffered", "reduce_ok", "external_loop"},
  op_flags = {{"readonly"}, {"readwrite"}},
  op_dtypes = {false, "float64"},
  casting = "unsafe",
  order = "C",
  buffersize = 8
})
local values, accumulators = iter:next()
lr.copyto(accumulators, lr.add(accumulators, lr.multiply(values, 0.25)), "safe")
local snapshot <close> = iter:copy()
local _, snapshot_view = snapshot:next()
assert(snapshot_view:get(4) == 1.75)
assert(not lr.shares_memory(accumulators, snapshot_view))
snapshot:close()

values, accumulators = iter:next()
lr.copyto(accumulators, lr.add(accumulators, lr.multiply(values, 0.25)), "safe")
values, accumulators = iter:next()
assert(accumulators:get(4) == 3.5)
lr.copyto(accumulators, lr.add(accumulators, lr.multiply(values, 0.25)), "safe")
iter:close()
assert(lr.array_equal(result, {{4, 4, 5, 6}}))

local selected = lr.ones({1, 4}, "int16")
local selection = lr.array({{true, false, true, false}}, "bool")
local masked <close> = lr.nditer({input, selected, selection}, {
  flags = {"buffered", "reduce_ok", "external_loop"},
  op_flags = {{"readonly"}, {"readwrite", "writemasked"}, {"readonly", "arraymask"}},
  op_dtypes = {"float64", "float64", false},
  casting = "unsafe",
  order = "F",
  buffersize = 10
})
for block, cell, mask in masked do
  assert(block.size == 3 and cell.strides[1] == 0 and mask.strides[1] == 0)
  cell:fill(cell:get(1) + lr.sum(lr.add(lr.multiply(block, 0.25), 0.5)))
end
assert(lr.array_equal(selected, {{5, 1, 7, 1}}))

local ranged_output = lr.zeros({3, 1}, "int16")
local ranged <close> = lr.nditer({input, ranged_output}, {
  flags = {"buffered", "reduce_ok", "external_loop", "ranged"},
  op_flags = {{"readonly"}, {"readwrite"}},
  op_dtypes = {false, "float64"},
  casting = "unsafe",
  order = "C",
  buffersize = 9
})
ranged.iterrange = {3, 11}
for block, cell in ranged do
  assert(cell.strides[1] == 0)
  cell:fill(cell:get(1) + lr.sum(block))
end
assert(lr.array_equal(ranged_output, {{5}, {22}, {17}}))

print("Ndarray iterator axis reduction regression passed")
