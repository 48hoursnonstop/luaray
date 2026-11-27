local lr = require("luaray")

local source = lr.arange(8):astype("int16")
local buffered <close> = lr.nditer(source, {
  flags = {"buffered", "external_loop"},
  buffersize = 3,
  op_dtypes = {"float64"}
})
assert(rawequal(buffered.operands[1], source))

local first = buffered:next()
assert(first.size == 3 and first.dtype == "float64")
assert(not first.flags.writeable and not lr.shares_memory(first, source))
assert(not pcall(function() first.flags.writeable = true end))
assert(lr.array_equal(first, {0, 1, 2}))

local copy <close> = buffered:copy()
source:set(42, 4)
local second = buffered:next()
assert(lr.array_equal(second, {42, 4, 5}))
assert(lr.array_equal(copy:next(), second))
assert(lr.array_equal(buffered:next(), {6, 7}))
assert(buffered:next() == nil)
buffered:close()
copy:close()
collectgarbage()
assert(lr.array_equal(first, {0, 1, 2}))

local direct <close> = lr.nditer(source, {
  flags = {"buffered", "external_loop", "grow_inner", "ranged"},
  buffersize = 2
})
direct.iterrange = {3, 7}
local block = direct:next()
assert(lr.shares_memory(block, source))
assert(lr.array_equal(block, {2, 42, 4, 5}))
assert(direct:next() == nil)
direct.iterrange = {9, 9}
assert(direct.finished)
direct:reset()
assert(direct:next() == nil)

local a = lr.arange(12):reshape({3, 4}):transpose()
local indexed <close> = lr.nditer(a, {
  flags = {"buffered", "multi_index", "c_index"},
  order = "C",
  buffersize = 2
})
indexed.iterindex = 5
assert(indexed.index == 5)
assert(indexed.multi_index[1] == 2 and indexed.multi_index[2] == 2)
assert(indexed.value:item() == 5)
assert(not pcall(function() indexed.index = 3 end))
assert(not pcall(function() indexed.multi_index = {1, 2} end))
assert(not pcall(function() indexed:enable_external_loop() end))

local changing <close> = lr.nditer(a, {
  flags = {"buffered", "multi_index"},
  op_dtypes = {"float64"},
  order = "C",
  buffersize = 9
})
changing:remove_multi_index()
changing:enable_external_loop()
assert(lr.array_equal(changing:next(), {0, 4, 8, 1, 5, 9, 2, 6, 10}))

local text = lr.array({"1", "2", "bad", "4"}, "S3")
local cast <close> = lr.nditer(text, {
  flags = {"buffered"},
  casting = "unsafe",
  op_dtypes = {"int16"},
  buffersize = 2
})
assert(cast:next():item() == 1)
assert(cast:next():item() == 2)
assert(not pcall(function() cast:next() end))
assert(cast.iterindex == 2 and cast.value:item() == 2)
text:set("3", 3)
assert(cast:next():item() == 3)

print("Ndarray iterator buffering regression passed")
