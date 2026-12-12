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
assert(not pcall(read, {"1,2"}, {dtype = "datetime64[D]"}))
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

local complex = read({"( 1-2j ),j", "NA,-1e-4+3e-5j"}, {
  dtype = "complex128", missing_values = "NA", filling_values = lr.complex(2, 3), loose = false
})
assert(complex:get(1, 1).real == 1 and complex:get(1, 1).imag == -2)
assert(complex:get(1, 2).real == 0 and complex:get(1, 2).imag == 1)
assert(complex:get(2, 1).real == 2 and complex:get(2, 1).imag == 3)
assert(complex:get(2, 2).real == -1e-4 and complex:get(2, 2).imag == 3e-5)
local complex_missing = read({"1,NA"}, {dtype = "complex64"}):get(2)
assert(complex_missing.real ~= complex_missing.real and complex_missing.imag == 0)
assert(not pcall(read, {"NA"}, {dtype = "complex128", filling_values = "invalid"}))

local unicode = read({"alpha,　mañana　", "é, NA"}, {dtype = "U", autostrip = true})
assert(lr.dtype(unicode.dtype).itemsize == 24)
assert(unicode:get(1, 2) == "mañana" and unicode:get(2, 2) == "NA")
local bytes = read({"é, ñ"}, {dtype = "S2", autostrip = true})
assert(bytes:get(1) == "\233" and bytes:get(2) == "\241")
assert(read({"é字"}, {dtype = "S1"}):item() == "?")
assert(not pcall(read, {"é字"}, {dtype = "S1", loose = false}))
assert(read({"字"}, {dtype = "S", filling_values = "missing"}):item() == "missing")

local fixed = lr.genfromtxt({" 1 2 3 ", " 4 5 6 "}, {delimiter = 2})
assert(lr.array_equal(fixed, {{1, 2, 3, 0/0}, {4, 5, 6, 0/0}}, {equal_nan = true}))
local widths = lr.genfromtxt({"é字12Z", "猫😀34"}, {
  dtype = "U", delimiter = {2, 2, 0, 1}
})
assert(lr.array_equal(widths, {{"é字", "12", "", "Z"}, {"猫😀", "34", "", ""}}))
assert(not pcall(lr.genfromtxt, {"abc"}, {delimiter = -2}))
assert(not pcall(lr.genfromtxt, {"abc"}, {delimiter = {2, -1}}))

local footer = read({"head", "1,2", "3,4", "invalid footer", "", "# note"}, {
  skip_header = 1, skip_footer = 1, loose = false
})
assert(lr.array_equal(footer, {{1, 2}, {3, 4}}))
assert(read({"1,2"}, {skip_footer = math.maxinteger}).size == 0)
assert(not pcall(read, {"1,2"}, {skip_footer = 1, max_rows = 1}))
local interior = read({"1,2", "", "# note", "3", "4,5"}, {skip_footer = 1})
assert(lr.array_equal(interior, {{1, 2}, {4, 5}}))
assert(not pcall(read, {"1,2", "3", "4,5"}, {skip_footer = 1}))
local spaced = lr.genfromtxt({"1\u{a0}2\u{3000}3", "4 5 6"}, {loose = false})
assert(lr.array_equal(spaced, {{1, 2, 3}, {4, 5, 6}}))
assert(lr.array_equal(read({"1,2", "3,4"}, {usecols = {-3}}), {2, 4}))
