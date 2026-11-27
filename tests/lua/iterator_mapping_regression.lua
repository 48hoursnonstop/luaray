local lr = require("luaray")
local function fails(fn)
    assert(not pcall(fn))
end

local base = lr.arange(6):reshape({2, 3})
local transposed <close> = lr.nditer({base, false}, {
    op_axes = {{1, 2}, {2, 1}},
    op_flags = {{"readonly"}, {"writeonly", "allocate"}},
    op_dtypes = {false, "float64"},
    flags = {"external_loop"}
})
for source, output in transposed do
    lr.copyto(output, source, "safe")
end
local result = transposed.operands[2]
assert(result.flags.owndata and result.flags.f_contiguous)
assert(result.dtype == "float64")
assert(lr.array_equal(result, {{0, 3}, {1, 4}, {2, 5}}))
assert(not lr.shares_memory(base, result))
transposed:close()
assert(result:get(3, 2) == 5)

local projected <close> = lr.nditer(base, {op_axes = {{-1}}, flags = {"multi_index"}})
assert(projected.ndim == 1 and projected.shape[1] == 3)
for cell in projected do
    assert(cell:item() == projected.multi_index[1] - 1)
end

local broadcast <close> = lr.nditer({base, lr.array({20, 30})}, {
    op_axes = {{1, 2}, {1, 0}}, itershape = {-1, 3},
    order = "C", flags = {"multi_index"}
})
for a, b in broadcast do
    local index = broadcast.multi_index
    assert(a:item() == base:get(index[1], index[2]))
    assert(b:item() == 10 + 10 * index[1])
end

local sum <close> = lr.nditer({base, false}, {
    op_axes = {{1, 2}, {0, 1}},
    op_flags = {{"readonly"}, {"readwrite", "allocate"}},
    flags = {"reduce_ok"}
})
sum.operands[2]:fill(0)
for value, out in sum do out:set(out:item() + value:item()) end
assert(lr.array_equal(sum.operands[2], {3, 5, 7}))

local text <close> = lr.nditer({false}, {
    itershape = {3}, op_flags = {"writeonly", "allocate"}, op_dtypes = {"U0"}
})
local storage = text.operands[1]
storage:fill("a")
assert(storage.dtype == "<U1" and storage.strides[1] == 0)
assert(text.dtypes[1].str == "<U0")
for cell in text do
    assert(cell.dtype == "<U0" and cell:item() == "")
    cell:set("z")
end
assert(lr.array_equal(storage, {"a", "a", "a"}))

fails(function() lr.nditer(base, {op_axes = {{1, 1}}}) end)
fails(function() lr.nditer(base, {op_axes = {{-3, 1}}}) end)
fails(function() lr.nditer(base, {op_axes = {{1}}, itershape = {2, 3}}) end)
fails(function() lr.nditer(base, {op_axes = {false}}) end)
fails(function() lr.nditer(base, {itershape = {1, 3}}) end)
fails(function() lr.nditer(1, {itershape = {math.maxinteger, 2}}) end)
fails(function() lr.nditer({false}, {op_flags = {"writeonly", "allocate"}}) end)
fails(function() lr.nditer({false}, {op_flags = {"readonly", "allocate"}, op_dtypes = {"int64"}}) end)
fails(function()
    lr.nditer({base, false}, {
        op_flags = {{"readonly"}, {"writeonly", "allocate"}}, op_axes = {{1, 2}, {2, 0}}
    })
end)
print("Ndarray iterator mapping and allocation regression passed")
