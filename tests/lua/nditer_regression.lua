local lr = require("luaray")
local function fails(fn)
    assert(not pcall(fn))
end

local a = lr.arange(6):reshape({2, 3})
local backward = lr.flip(a, 2)
local it = lr.nditer(backward, {flags = {"multi_index", "f_index"}})
assert(rawequal(it.operands[1], backward))
assert(it.dtypes[1] == lr.dtype(backward.dtype))
assert(it.index == 5 and table.concat(it.multi_index, ",") == "1,3")
assert(it.value:item() == 0 and it[1]:item() == 0)
assert(it:iternext() and it.value:item() == 1 and it:next():item() == 1)
it.index = 6
assert(it.iterindex == 4 and it:next():item() == 3)
it.multi_index = {2, 2}
assert(it.iterindex == 5 and it:next():item() == 4)
fails(function() it.multi_index = {0, 1} end)
fails(function() it.iterindex = 7 end)
assert(it.iterindex == 5)
local copy = it:copy()
it:reset()
assert(it:next():item() == 0 and copy:next():item() == 5)
assert(copy:next() == nil and copy.finished)
fails(function() return copy.iterindex end)
copy.iterindex = 1
assert(not copy.finished and copy:next():item() == 0)
local held = copy.value
copy:close()
copy:close()
assert(copy.finished and copy:next() == nil and not copy:iternext())
assert(held:item() == 0 and lr.shares_memory(held, a))
fails(function() held:set(9) end)
fails(function() held.flags.writeable = true end)
fails(function() held:reshape({1}):setflags({write = true}) end)
assert(a.flags.writeable and a:get(1, 1) == 0)

local x = lr.arange(6):reshape({2, 3})
local y = lr.zeros({3}, "int64")
local reduce <close> = lr.nditer({x, y}, {
    flags = {"reduce_ok"}, op_flags = {{"readonly"}, {"readwrite"}}
})
assert(#reduce == 2 and #reduce.value == 2)
for source, target in reduce do
    target:set(target:item() + source:item())
end
assert(lr.array_equal(y, {3, 5, 7}))
fails(function() lr.nditer({x, y}, {op_flags = {{"readonly"}, {"readwrite"}}}) end)
fails(function() lr.nditer({x, y}, {op_flags = {{"readonly"}, {"readonly", "no_broadcast"}}}) end)
fails(function() lr.nditer(x, {flags = {"external_loop", "multi_index"}}) end)
fails(function()
    lr.nditer({x, y}, {flags = {"buffered", "reduce_ok"},
        op_flags = {{"readonly"}, {"readwrite"}}})
end)
fails(function() lr.nditer(x, {order = "K\0"}) end)
fails(function() lr.nditer(x, {flags = {[1] = "c_index", [3] = "f_index"}}) end)
fails(function() lr.nditer(lr.empty({2, 0})) end)
local empty = lr.nditer(lr.empty({2, 0}), {flags = {"zerosize_ok"}})
assert(empty.finished and empty.itersize == 0 and empty:next() == nil)

local root = lr.arange(4)
local cell
do
    local handle <close> = lr.nditer(root, {op_flags = {"readwrite"}})
    fails(function() root:resize({8}) end)
    cell = handle:next()
end
collectgarbage()
cell:set(19)
assert(root:get(1) == 19)
fails(function() root:resize({8}) end)
cell = nil
collectgarbage()
root:resize({8})
assert(root.size == 8 and root:get(1) == 19)

local operands = {}
for i = 1, 64 do operands[i] = lr.array(i, "int64") end
local many <close> = lr.nditer(operands)
local cells = table.pack(many:next())
assert(cells.n == 64 and cells[64]:item() == 64)
operands[65] = operands[64]
fails(function() lr.nditer(operands) end)
print("Ndarray iterator regression passed")
