local lr = require("luaray")
local values = lr.array({{1, 2, 3}, {4, 5, 6}}, "int16")
assert(lr.array2string(values) == "[[1 2 3]\n [4 5 6]]")
assert(lr.array2string(values.T, {separator = ", "}) == "[[1, 4],\n [2, 5],\n [3, 6]]")
assert(lr.array2string(lr.flip(values), {threshold = 0, edgeitems = 0}) == "[...\n [... 1]]")
assert(lr.array2string(lr.empty({3, 0, 2}, "int32")) == "[]")
assert(lr.array2string(lr.array("a'b", "U")) == [["a'b"]])

local full_uint64 = lr.fromstring("18446744073709551615", {dtype = "uint64", sep = " "})
assert(lr.array2string(full_uint64) == "[18446744073709551615]")

local defaults = lr.get_printoptions()
assert(defaults.linewidth == 75 and defaults.edgeitems == 3)
defaults.linewidth = 4
assert(lr.get_printoptions().linewidth == 75)

local custom = {int = function(x) return "#" .. x end}
lr.set_printoptions({formatter = custom})
custom.int = function() return "externally changed" end
assert(lr.array2string(lr.arange(3)) == "[#0 #1 #2]")
lr.get_printoptions().formatter.int = function() return "snapshot changed" end
assert(lr.array2string(lr.arange(3)) == "[#0 #1 #2]")
lr.set_printoptions({sign = "+"})
assert(lr.array2string(lr.arange(3)) == "[+0 +1 +2]")

local a, b, c = lr.printoptions({threshold = 0, edgeitems = 1}, function(name)
  assert(lr.array2string(lr.arange(10)) == "[+0 ... +9]")
  return name, nil, 5
end, "value")
assert(a == "value" and b == nil and c == 5)
assert(lr.get_printoptions().threshold == 1000)

local ok, token = pcall(lr.printoptions, {sign = "-"}, function()
  assert(lr.get_printoptions().sign == "-")
  error("scope error", 0)
end)
assert(not ok and token == "scope error")
assert(lr.get_printoptions().sign == "+")

local thread = coroutine.create(function()
  assert(lr.get_printoptions().sign == "-")
  return lr.printoptions({sign = " "}, function()
    coroutine.yield(lr.array2string(lr.arange(3)))
    assert(lr.get_printoptions().sign == " ")
    return "done"
  end)
end)
local started, output = coroutine.resume(thread)
assert(started and output == "[ 0  1  2]")
assert(lr.get_printoptions().sign == "+")
local resumed, status = coroutine.resume(thread)
assert(resumed and status == "done")

assert(not pcall(lr.set_printoptions, {threshold = 0/0}))
assert(lr.get_printoptions().threshold == 1000)
assert(not pcall(lr.array2string, values, {formatter = {int = function() return 1 end}}))
assert(not pcall(lr.array2string, values, {max_line_width = 20, linewidth = 20}))
assert(not pcall(lr.array2string, values, {edgeitems = -1}))
assert(not pcall(lr.array2string, "text"))
lr.set_printoptions({sign = "-"})

local floats = lr.array({1, 1e-8, 5})
assert(lr.array2string(floats) == "[1.e+00 1.e-08 5.e+00]")
assert(lr.array2string(floats, {suppress_small = true, precision = 2}) == "[1. 0. 5.]")
assert(lr.array_str(lr.array(math.pi, "float32"), {precision = 0}) == "3.1415927")
assert(lr.array_repr(lr.empty({3, 0}, "int8")) == "array([], shape=(3, 0), dtype=int8)")
assert(lr.array_repr(lr.arange(9), {threshold = 0, edgeitems = 1}) ==
       "array([0, ..., 8], shape=(9,))")
local complex = lr.array({lr.complex(1.12, 1e8), lr.complex(-2, -3.12)})
assert(lr.array_str(complex) == "[ 1.12+1.00e+08j -2.  -3.12e+00j]")
assert(lr.array2string(lr.array({0/0, -math.huge}), {nanstr = "missing", infstr = "∞"}) ==
       "[missing      -∞]")

lr.set_printoptions({override_repr = function(a) return a.size .. " values" end})
assert(lr.array_repr(values) == "6 values")
assert(lr.array_repr(lr.arange(3), {override_repr = false}) == "array([0, 1, 2])")
lr.set_printoptions()
assert(lr.array_repr(lr.arange(3)) == "array([0, 1, 2])")
assert(not pcall(lr.array_repr, floats, {floatmode = "unsupported"}))
assert(not pcall(lr.array_repr, floats, {legacy = "1.13"}))
assert(not pcall(lr.array_repr, floats, {precision = 4097}))
assert(not pcall(lr.array_repr, floats, {override_repr = function() return {} end}))
