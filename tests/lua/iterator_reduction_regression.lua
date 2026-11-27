local lr = require("luaray")

local source = lr.arange(10):astype("int16")
local accumulator = lr.array(5, "int16")
local iter <close> = lr.nditer({source, accumulator}, {
  flags = {"buffered", "ranged", "reduce_ok", "external_loop"},
  op_flags = {{"readonly"}, {"readwrite"}},
  op_dtypes = {false, "float64"},
  casting = "unsafe",
  buffersize = 2
})
iter.iterrange = {3, 8}
local values, total = iter:next()
assert(total.strides[1] == 0 and total.size == 2)
total:set(10, 1)
assert(total:get(2) == 10 and accumulator:item() == 5)
local copy <close> = iter:copy()
copy.value[2]:set(20, 2)
assert(total:get(1) == 10)
copy:close()
assert(accumulator:item() == 20)
values, total = iter:next()
assert(accumulator:item() == 10 and total:get(1) == 10)
total:fill(total:get(1) + lr.sum(values))
values, total = iter:next()
total:fill(total:get(1) + lr.sum(values))
iter:close()
assert(accumulator:item() == 25)

local mask = lr.array(false, "bool")
local masked <close> = lr.nditer({source, accumulator, mask}, {
  flags = {"buffered", "reduce_ok", "external_loop"},
  op_flags = {{"readonly"}, {"readwrite", "writemasked"}, {"readonly", "arraymask"}},
  op_dtypes = {false, "float64", false},
  casting = "unsafe",
  buffersize = 5
})
local _, discarded = masked:next()
discarded:fill(99)
masked:close()
assert(accumulator:item() == 25)

assert(not pcall(function()
  lr.nditer({source, accumulator, lr.ones({10}, "bool")}, {
    flags = {"buffered", "reduce_ok"},
    op_flags = {{"readonly"}, {"readwrite", "writemasked"}, {"readonly", "arraymask"}},
    op_dtypes = {false, "float64", false},
    casting = "unsafe"
  })
end))

local allocated <close> = lr.nditer({source, false}, {
  flags = {"buffered", "external_loop", "reduce_ok", "delay_bufalloc"},
  op_axes = {{1}, {0}},
  op_flags = {{"readonly"}, {"readwrite", "allocate"}},
  op_dtypes = {false, "float64"},
  buffersize = 3
})
local result = allocated.operands[2]
assert(result.ndim == 0)
result:set(5)
allocated:reset()
for block, cell in allocated do
  cell:fill(cell:get(1) + lr.sum(block))
end
assert(result:item() == 50)

print("Ndarray iterator reduction regression passed")
