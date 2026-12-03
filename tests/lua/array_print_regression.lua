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
