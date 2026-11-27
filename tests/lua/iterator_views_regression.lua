local lr = require("luaray")
local source = lr.arange(12):reshape({3, 4})
local reversed = lr.flip(source):transpose()
local it <close> = lr.nditer(reversed, {
  order = "K",
  flags = {"multi_index", "ranged"},
  op_flags = {"readwrite"}
})
local initial = it.itviews[1]
assert(lr.shares_memory(initial, source))
assert(lr.array_equal(initial, source))
it.iterrange = {2, 5}
it:remove_axis(1)
assert(it.ndim == 1 and it.itersize == 3 and it.iterindex == 2)
assert(it.iterrange[1] == 2 and it.iterrange[2] == 4)
local projected = it.itviews[1]
assert(lr.array_equal(projected, {3, 7, 11}))
projected:set(42, 2)
assert(source:get(2, 4) == 42)
assert(it:next():item() == 42)
it:close()
assert(lr.array_equal(projected, {3, 42, 11}))
assert(initial:get(2, 4) == 42)

local readonly <close> = lr.nditer(source, {flags = {"multi_index"}})
assert(not readonly.itviews[1].flags.writeable)
assert(not pcall(function() readonly:remove_axis(0) end))
assert(not pcall(function() readonly:remove_axis(3) end))
readonly:remove_axis(-1)
readonly:remove_axis(1)
assert(readonly.itviews[1].ndim == 0 and readonly.itviews[1]:item() == 0)

local buffered <close> = lr.nditer(source, {flags = {"buffered", "multi_index"}})
assert(not pcall(function() return buffered.itviews end))
assert(not pcall(function() buffered:remove_axis(1) end))
assert(buffered.itersize == 12)

local empty <close> = lr.nditer(lr.zeros({0, 2}), {flags = {"multi_index", "zerosize_ok"}})
assert(not pcall(function() empty:remove_axis(1) end))
empty:remove_axis(2)
assert(empty.finished and empty.itviews[1].size == 0)

print("Ndarray iterator views regression passed")
