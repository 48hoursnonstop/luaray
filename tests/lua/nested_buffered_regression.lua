local lr = require("luaray")

local source = lr.array({
  {{"1", "2"}, {"3", "4"}},
  {{"bad", "6"}, {"7", "8"}}
}, "S3")
local planes, rows, blocks = lr.nested_iters(source, {{1}, {2}, {3}}, {
  flags = {"buffered", "external_loop", "delay_bufalloc"},
  op_dtypes = {"int16"},
  casting = "unsafe"
})
assert(not blocks.has_delayed_bufalloc)
assert(planes:next():item() == "1")
assert(rows:next():item() == "1")
assert(rows:next():item() == "3")
local retained = blocks:next()
assert(lr.array_equal(retained, {3, 4}))
assert(not pcall(function() planes:next() end))
assert(planes.iterindex == 1 and rows.iterindex == 2 and blocks.iterindex == 1)
assert(lr.array_equal(blocks.value, {3, 4}))
source:set("5", 2, 1, 1)
assert(planes:next():item() == "5")
assert(rows.iterindex == 1 and lr.array_equal(blocks:next(), {5, 6}))
assert(lr.array_equal(retained, {3, 4}))
planes:close()
rows:close()
blocks:close()

local input = lr.arange(8):reshape({2, 4})
local output = lr.zeros({2, 4}, "int16")
local outer, inner = lr.nested_iters({input, output}, {{1}, {2}}, {
  flags = {"buffered", "external_loop"},
  op_flags = {{"readonly"}, {"readwrite"}},
  op_dtypes = {false, "float64"},
  casting = "unsafe",
  buffersize = 2
})
outer:next()
local _, first = inner:next()
first:fill(4)
assert(output:get(1, 1) == 0)
outer:next()
assert(lr.array_equal(output, {{4, 4, 0, 0}, {0, 0, 0, 0}}))
local _, second = inner:next()
second:fill(7)
outer:reset()
assert(lr.array_equal(output, {{4, 4, 0, 0}, {7, 7, 0, 0}}))
first:fill(99)
assert(lr.array_equal(inner.value[2], {4, 4}))
outer:close()
inner:close()
assert(output:get(1, 1) == 4)
print("Nested ndarray buffering regression passed")
