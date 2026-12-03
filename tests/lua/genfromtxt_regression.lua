local lr = require("luaray")
local function read(lines, options)
  options = options or {}
  options.delimiter = ","
  return lr.genfromtxt(lines, options)
end

local result = read({"header", "1, NA", "2,3,4", "NA,4", "3,4"}, {
  skip_header = 1, max_rows = 2, invalid_raise = false, loose = false,
  missing_values = "NA", filling_values = {-1, -2}, dtype = "float32"
})
assert(result.dtype == "float32")
assert(lr.array_equal(result, {{1, -2}, {-1, 4}}))

local file <close> = assert(io.tmpfile())
file:write("1.2,\n,3.4\n")
file:seek("set")
local missing = read(file, {dtype = "float16"})
assert(missing:get(1, 2) ~= missing:get(1, 2))
assert(io.type(file) == "file")

local iterator = string.gmatch("1_234,-0\n2,3\n", "[^\n]+")
local floats = read(iterator)
assert(floats:get(1, 1) == 1234 and 1 / floats:get(1, 2) == -math.huge)
assert(not pcall(read, {"1,0x12"}, {loose = false}))
assert(not pcall(read, {"1,NA"}, {loose = false, missing_values = "null"}))
assert(not pcall(read, {"1,2", "2,3,4"}))
assert(not pcall(read, {"1,2"}, {max_rows = 0}))
assert(not pcall(read, {"1,2"}, {dtype = "complex128"}))
local empty = read({}, {ndmin = 2, unpack = true})
assert(empty.shape[1] == 1 and empty.shape[2] == 0)

local integers = read({"1,NA", "2,3"}, {
  dtype = "uint64", filling_values = "18446744073709551615"
})
assert(integers:tobytes():sub(9, 16) == string.rep("\255", 8))
assert(not pcall(read, {"-1,3"}, {dtype = "uint64", filling_values = 0}))
local narrow = read({"1e2,-1.8", "NA,5.9"}, {dtype = "int8"})
assert(lr.array_equal(narrow, {{100, -1}, {-1, 5}}))
local boolean = read({"TRUE,False", "NA,TrUe"}, {dtype = "bool"})
assert(lr.array_equal(boolean, {{true, false}, {false, true}}))
assert(read({"NA"}, {dtype = "bool", filling_values = true}):item() == true)
