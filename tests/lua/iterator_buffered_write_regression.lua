local lr = require("luaray")
local source = lr.arange(6):astype("int16")
local iter <close> = lr.nditer(source, {
  flags = {"buffered", "external_loop"},
  op_flags = {"readwrite"},
  op_dtypes = {"float64"},
  casting = "unsafe",
  buffersize = 3
})
local old = iter:next()
assert(rawequal(iter.operands[1], source))
assert(old.flags.writeable and not lr.shares_memory(old, source))
old:fill(11)
assert(source:get(1) == 0)
local copy <close> = iter:copy()
assert(lr.array_equal(copy.value, {11, 11, 11}))
copy.value:fill(19)
assert(old:get(1) == 11)
copy:close()
assert(source:get(1) == 19)
local second = iter:next()
assert(source:get(1) == 11 and second:get(1) == 3)
old:fill(77)
second:fill(23)
assert(source:get(1) == 11 and source:get(4) == 3)
iter:close()
assert(lr.array_equal(source, {11, 11, 11, 23, 23, 23}))

local out = lr.arange(6):astype("int16")
local narrow <close> = lr.nditer(out, {
  flags = {"buffered", "external_loop", "ranged"},
  op_flags = {"writeonly"},
  op_dtypes = {"float64"},
  casting = "unsafe",
  buffersize = 2
})
narrow.iterrange = {4, 6}
narrow:next():fill(41)
narrow:close()
assert(lr.array_equal(out, {0, 1, 2, 41, 41, 5}))

local first = lr.array({1, 2, 3}, "int16")
local last = lr.array({4, 5, 6}, "int16")
local atomic <close> = lr.nditer({first, last}, {
  flags = {"buffered", "external_loop"},
  op_flags = {{"readwrite"}, {"readwrite"}},
  op_dtypes = {"float64", "S3"},
  buffersize = 2,
  casting = "unsafe"
})
local numbers, text = atomic:next()
numbers:fill(20)
text:set("bad", 2)
assert(not pcall(function() atomic:next() end))
assert(atomic.iterindex == 1)
assert(lr.array_equal(first, {1, 2, 3}) and lr.array_equal(last, {4, 5, 6}))
text:set("9", 2)
assert(atomic:next() ~= nil)
assert(lr.array_equal(first, {20, 20, 3}) and lr.array_equal(last, {4, 9, 6}))
atomic:close()

local function deferred_gc()
  local abandoned = lr.nditer(out, {
    flags = {"buffered"},
    op_flags = {"readwrite"},
    op_dtypes = {"float64"},
    casting = "unsafe",
    buffersize = 1
  })
  abandoned.value:set(26)
end
deferred_gc()
collectgarbage()
assert(out:get(1) == 26)

print("Ndarray iterator buffered write regression passed")
