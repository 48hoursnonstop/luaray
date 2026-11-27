local lr = require("luaray")

local data = lr.arange(6)
local first = data:get(lr.slice(1, -1))
local rest = data:get(lr.slice(2, nil))
local modes = {{"readonly"}, {"writeonly"}}
do
    local protected <close> = lr.nditer({first, rest}, {flags = {"copy_if_overlap"}, op_flags = modes})
    assert(not rest.flags.writeable and protected.operands[2].flags.writebackifcopy)
    for a, b in protected do b:set(a:item() + 10) end
    assert(lr.array_equal(data, {0, 1, 2, 3, 4, 5}))
end
assert(rest.flags.writeable and lr.array_equal(data, {0, 10, 11, 12, 13, 14}))

local shared = lr.arange(6)
local same = shared:view()
local elementwise <close> = lr.nditer({shared, same}, {
    flags = {"copy_if_overlap"},
    op_flags = {{"readonly", "overlap_assume_elementwise"}, {"readwrite", "overlap_assume_elementwise"}}
})
assert(rawequal(elementwise.operands[2], same))
assert(not same.flags.writebackifcopy and same.flags.writeable)
local x, y = elementwise:next()
y:set(x:item() + 20)
assert(shared:get(1) == 20)

local even = shared:get(lr.slice(1, nil, 2))
local odd = shared:get(lr.slice(2, nil, 2))
assert(lr.may_share_memory(even, odd) and not lr.shares_memory(even, odd))
local disjoint <close> = lr.nditer({even, odd}, {flags = {"copy_if_overlap"}, op_flags = modes})
assert(rawequal(disjoint.operands[2], odd))
for source, output in disjoint do output:set(source:item()) end
assert(lr.array_equal(shared, {20, 20, 2, 2, 4, 4}))
print("Ndarray iterator overlap regression passed")
