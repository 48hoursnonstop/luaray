local lr = require("luaray")
local function fails(fn)
    assert(not pcall(fn))
end

local a = lr.array({1, 2, 3}, "int16")
local options = {op_flags = {"readwrite", "updateifcopy"}, op_dtypes = {"float64"}, casting = "unsafe"}
local it <close> = lr.nditer(a, options)
local temporary = it.operands[1]
assert(temporary.flags.writeable and temporary.flags.writebackifcopy)
assert(not lr.shares_memory(a, temporary))
assert(not a.flags.writeable)
fails(function() a:setflags({write = true}) end)
fails(function() a:set(20, 1) end)

local copy = it:copy()
local cell = it:next()
cell:set(5.75)
assert(a:get(1) == 1 and not cell.flags.writebackifcopy)
copy:close()
assert(a:get(1) == 5 and a.flags.writeable and not temporary.flags.writebackifcopy)
cell:set(9)
it:close()
assert(a:get(1) == 5 and cell:item() == 9)

do
    local scoped <close> = lr.nditer(a, {
        op_flags = {"writeonly", "updateifcopy"}, op_dtypes = {"float64"}, casting = "unsafe"
    })
    scoped.operands[1]:fill(7)
end
assert(lr.array_equal(a, {7, 7, 7}))
do
    local collected = lr.nditer(a, options)
    collected.operands[1]:fill(3)
end
collectgarbage()
collectgarbage()
assert(a.flags.writeable and lr.array_equal(a, {3, 3, 3}))

local second = lr.array({8, 9, 10}, "int16")
local rejected = lr.nditer({a, second}, {
    op_flags = {"readwrite", "updateifcopy"},
    op_dtypes = {"float64", "U8"}, casting = "unsafe"
})
local operands = rejected.operands
operands[1]:fill(99)
operands[2]:fill("invalid")
fails(function() rejected:close() end)
assert(a.flags.writeable and second.flags.writeable and rejected.finished)
assert(not operands[1].flags.writebackifcopy and not operands[2].flags.writebackifcopy)
assert(lr.array_equal(a, {3, 3, 3}) and lr.array_equal(second, {8, 9, 10}))
fails(function()
    lr.nditer({a, a}, {
        op_flags = {"readwrite", "updateifcopy"},
        op_dtypes = {"float64", "float64"}, casting = "unsafe"
    })
end)
assert(a.flags.writeable)
fails(function()
    lr.nditer(a, {op_flags = {"readwrite", "updateifcopy"}, op_dtypes = {"float64"}})
end)
assert(a.flags.writeable)
print("Ndarray iterator writeback regression passed")
