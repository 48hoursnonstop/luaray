local lr = require("luaray")

local labels = lr.loadtxt({'name,"description"', 'A,"part, #1"', 'B,"a""b"'}, {
  dtype = "U", delimiter = ",", quotechar = '"', skiprows = 1
})
assert(lr.array_equal(labels, {{"A", "part, #1"}, {"B", 'a"b'}}))

local path = os.tmpname()
do
  local file <close> = assert(io.open(path, "wb"))
  assert(file:write('a,"line 1\r\nline 2",b\r\nx,y,z\r'))
end
local lines = lr.loadtxt(path, {dtype = "U", delimiter = ",", quotechar = '"'})
assert(os.remove(path))
assert(lr.array_equal(lines, {{"a", "line 1\nline 2", "b"}, {"x", "y", "z"}}))

local bytes = lr.loadtxt({"a,ñ"}, {dtype = "S2", delimiter = ","})
assert(bytes:tobytes() == "a\0\241\0")
assert(not pcall(lr.loadtxt, {"水"}, {dtype = "S"}))
assert(lr.loadtxt({"abc水"}, {dtype = "S3"}):item() == "abc")
assert(not pcall(lr.loadtxt, {"a,b"}, {quotechar = '"', comments = {"#", ";"}}))

local offset = 0
local mixed = lr.loadtxt(function()
  offset = offset + 1
  if offset < 4097 then return "a" end
  if offset == 4097 then return "wider" end
end, {dtype = "U"})
assert(mixed.size == 4097 and mixed.itemsize == 20)
assert(mixed:get(1) == "a" and mixed:get(-1) == "wider")

print("Loadtxt quoted and text regression passed")
