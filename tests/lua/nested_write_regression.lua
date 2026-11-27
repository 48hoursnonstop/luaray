local lr = require("luaray")

local input = lr.arange(12):reshape({3, 4})
local output = lr.zeros({3, 4}, "int64")
local outer, inner = lr.nested_iters({input, output}, {{1}, {2}}, {
  flags = {"external_loop"},
  op_flags = {{"readonly"}, {"writeonly"}}
})
local retained = inner.value[2]
assert(rawequal(inner.operands[2], output) and retained.flags.writeable)
for _ in outer do
  local values, block = inner:next()
  assert(not values.flags.writeable)
  lr.copyto(block, lr.add(values, 20), "no")
end
outer:close()
inner:close()
assert(lr.array_equal(output, lr.add(input, 20)))
retained:set(99, 1)
assert(output:get(1, 1) == 99 and output:get(2, 1) == 24)

local totals = lr.zeros({1, 4}, "int64")
local rows, cells = lr.nested_iters({input, totals}, {{1}, {2}}, {
  flags = {"reduce_ok"},
  op_flags = {{"readonly"}, {"readwrite"}}
})
for _ in rows do
  for x, total in cells do total:set(total:item() + x:item()) end
end
rows:close()
cells:close()
assert(lr.array_equal(totals, {{12, 15, 18, 21}}))

assert(not pcall(lr.nested_iters, {input, 0}, {{1}, {2}}, {
  op_flags = {{"readonly"}, {"writeonly"}}
}))
assert(not pcall(lr.nested_iters, {input, input}, {{1}, {2}}, {
  flags = {"copy_if_overlap"},
  op_flags = {{"readonly"}, {"readwrite"}}
}))
print("Nested ndarray write regression passed")
