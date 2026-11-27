local lr = require("luaray")
local source = lr.arange(12):reshape({3, 4}):transpose()
local iter <close> = lr.nditer(source, {
  order = "C",
  flags = {"buffered", "external_loop", "delay_bufalloc"},
  op_flags = {"readonly", "contig"},
  buffersize = 9
})
assert(iter.has_delayed_bufalloc and not iter.finished and iter.itersize == 12)
assert(rawequal(source, iter.operands[1]))
assert(not pcall(function() return iter[1] end))
assert(not pcall(function() return iter.value end))
assert(not pcall(function() return iter:next() end))
assert(not pcall(function() return iter:iternext() end))

local copy <close> = iter:copy()
assert(copy.has_delayed_bufalloc)
iter:reset()
assert(not iter.has_delayed_bufalloc and copy.has_delayed_bufalloc)
local packed = iter:next()
assert(packed.flags.c_contiguous and not lr.shares_memory(packed, source))
assert(lr.array_equal(packed, {0, 4, 8, 1, 5, 9, 2, 6, 10}))
assert(lr.array_equal(iter:next(), {3, 7, 11}))
assert(iter:next() == nil)

local bad_text = lr.array({"bad", "2"}, "S3")
local retry <close> = lr.nditer(bad_text, {
  flags = {"buffered", "delay_bufalloc"},
  op_dtypes = {"int16"},
  casting = "unsafe",
  buffersize = 1
})
assert(not pcall(function() retry:reset() end))
assert(retry.has_delayed_bufalloc)
bad_text:set("1", 1)
retry:reset()
assert(not retry.has_delayed_bufalloc and retry:next():item() == 1)
assert(retry:next():item() == 2 and retry:next() == nil)

print("Ndarray iterator layout regression passed")
