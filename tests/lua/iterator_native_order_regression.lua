local lr = require("luaray")

local unicode = lr.dtype("U3")
local swapped = unicode:newbyteorder()
assert(unicode.isnative and not swapped.isnative)
assert(swapped:newbyteorder("swap") == unicode)
assert(swapped:newbyteorder("native") == unicode)
assert(lr.dtype("int16"):newbyteorder("ignore") == lr.dtype("int16"))
assert(lr.dtype("S4"):newbyteorder("swap") == lr.dtype("S4"))
assert(not pcall(function() unicode:newbyteorder("invalid-order", "extra") end))
assert(not pcall(function() unicode:newbyteorder("wrong") end))
assert(not pcall(function() lr.dtype("int16"):newbyteorder("swap") end))

local original = lr.array({{"a", "ñ"}, {"水", "π"}}, swapped)
assert(not lr.dtype(original.dtype).isnative)
local it <close> = lr.nditer(original, {
  flags = {"buffered", "external_loop"},
  op_flags = {"readwrite", "nbo"},
  buffersize = 2
})
local first = it:next()
assert(lr.dtype(first.dtype).isnative)
assert(lr.array_equal(first, {"a", "ñ"}))
first:fill("字")
assert(original:get(1, 1) == "a")
it:close()
assert(original:get(1, 1) == "字" and original:get(2, 1) == "水")
assert(lr.dtype(original.dtype) == swapped)

local outer, inner = lr.nested_iters(original, {{1}, {2}}, {
  flags = {"buffered", "external_loop"},
  op_flags = {"readonly", "nbo"}
})
assert(lr.dtype(outer:next().dtype) == swapped)
local values = inner:next()
assert(lr.dtype(values.dtype).isnative and lr.array_equal(values, {"字", "字"}))
outer:next()
assert(lr.array_equal(inner:next(), {"水", "π"}))
outer:close()
inner:close()
print("Ndarray iterator native order regression passed")
