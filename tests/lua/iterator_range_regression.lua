local lr = require("luaray")
local function fails(fn)
    assert(not pcall(fn))
end

local a = lr.arange(6):reshape({2, 3})
local iterator <close> = lr.nditer(a, {
    order = "F", flags = {"ranged", "f_index", "multi_index"}, op_flags = {"readwrite"}
})
assert(table.concat(iterator.iterrange, ",") == "1,7")
iterator.iterrange = {2, 5}
local visited = {}
for element in iterator do
    visited[#visited + 1] = element:item()
    element:set(-element:item())
end
assert(iterator.finished and table.concat(visited, ",") == "3,1,4")
assert(lr.array_equal(a, {{0, -1, 2}, {-3, -4, 5}}))
assert(iterator.itersize == 6)
iterator:reset()
assert(iterator:next():item() == -3 and iterator.index == 2)
fails(function() iterator.iterindex = 1 end)
fails(function() iterator.multi_index = {2, 3} end)
fails(function() iterator.index = 5 end)
fails(function() iterator.iterrange = {1, 8} end)
fails(function() iterator.iterrange = {4, 3} end)
fails(function() iterator:enable_external_loop() end)
assert(iterator.iterindex == 2 and iterator.value:item() == -3)

local copy <close> = iterator:copy()
iterator.iterrange = {7, 7}
assert(iterator.finished and iterator:next() == nil)
assert(copy:next():item() == -1)
assert(table.concat(copy.iterrange, ",") == "2,5")

local blocks <close> = lr.nditer(a, {flags = {"multi_index"}})
blocks:next()
fails(function() blocks:enable_external_loop() end)
blocks:remove_multi_index()
assert(not blocks.has_multi_index and blocks.ndim == 1 and blocks.iterindex == 1)
blocks:enable_external_loop()
assert(lr.array_equal(blocks:next(), {0, -1, 2, -3, -4, 5}))
assert(blocks.finished == false and blocks:next() == nil)
fails(function() blocks.iterrange = {1, 3} end)

local large <close> = lr.nditer(1, {itershape = {math.maxinteger}, flags = {"ranged"}})
fails(function() return large.iterrange end)
large.iterrange = {math.maxinteger-2, math.maxinteger}
assert(large:next():item() == 1 and large.iterindex == math.maxinteger-2)
assert(large:next():item() == 1 and large.iterindex == math.maxinteger-1)
assert(large:next() == nil)
print("Ndarray iterator ranges and loop control regression passed")
