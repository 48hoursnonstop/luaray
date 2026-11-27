local lr = require("luaray")
local function fails(fn)
    assert(not pcall(fn))
end

local source = lr.flip(lr.arange(6):astype("int16"):reshape({2, 3}), 2)
local it <close> = lr.nditer(source, {
    flags = {"external_loop"}, op_flags = {"readonly", "copy"}, op_dtypes = {"float64"}
})
local backing = it.operands[1]
assert(backing.flags.owndata and backing.flags.writeable)
assert(not lr.shares_memory(source, backing))
assert(lr.array_equal(backing, {{2, 1, 0}, {5, 4, 3}}))
local block = it:next()
assert(block.dtype == "float64" and block.strides[1] == -8)
assert(lr.array_equal(block, {0, 1, 2}))
assert(not block.flags.writeable)
fails(function() block:setflags({write = true}) end)
backing:set(27, 1, 3)
assert(block:get(1) == 27 and source:get(1, 3) == 0)
it:close()
assert(block:get(1) == 27)

local scalar <close> = lr.nditer(lr.array(3, "int16"), {op_dtypes = {"float64"}})
assert(scalar.value.dtype == "float64" and scalar.value:item() == 3)

local common <close> = lr.nditer({lr.array({1, 2}, "int16"), lr.array({3, 4}, "float32")}, {
    flags = {"common_dtype"}, op_flags = {"readonly", "copy"}
})
assert(common.dtypes[1].str == "<f4" and common.dtypes[2].str == "<f4")
for a, b in common do assert(b:item() == a:item() + 2) end

local text = lr.array({"xy", "z"}, "U4")
local inferred <close> = lr.nditer(text, {op_dtypes = {"U0"}})
assert(rawequal(inferred.operands[1], text) and inferred.dtypes[1].itemsize == 16)
assert(inferred:next():item() == "xy")

local bytes = "p" .. string.pack("=i4i4", 7, 12)
local unaligned = lr.frombuffer(bytes, "int32", 2, 1)
assert(not unaligned.flags.aligned)
fails(function() lr.nditer(unaligned, {op_flags = {"readonly", "aligned"}}) end)
local aligned <close> = lr.nditer(unaligned, {op_flags = {"readonly", "aligned", "copy"}})
assert(aligned.operands[1].flags.aligned)
assert(lr.array_equal(aligned.operands[1], {7, 12}))

fails(function() lr.nditer(source, {op_dtypes = {"float64"}}) end)
fails(function() lr.nditer(source, {op_dtypes = {"float64"}, op_flags = {"readonly", "copy"}, casting = "no"}) end)
fails(function() lr.nditer(source, {op_flags = {"readwrite", "copy"}}) end)
fails(function() lr.nditer(source, {casting = "safe\0unsafe"}) end)
print("Ndarray iterator read-only casting regression passed")
