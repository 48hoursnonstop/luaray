local lr = require("luaray")

local called = {}
local output = lr.loadtxt({"2,3", "5,7"}, {
  delimiter = ",", usecols = {2, 2, 1}, dtype = "int16",
  converters = {[2] = function(field)
    called[#called + 1] = field
    return tonumber(field) + 10
  end}
})
assert(lr.array_equal(output, {{13, 3, 2}, {17, 7, 5}}))
assert(table.concat(called, ",") == "3,7")
assert(lr.loadtxt({"anything"}, {dtype = "bool", converters = function() return "0" end}):item())
assert(not pcall(lr.loadtxt, {"1"}, {
  dtype = "int16", converters = function() return 32768 end
}))

local durations = lr.loadtxt({"2", "-3", "NaT"}, {dtype = "timedelta64[D]"})
assert(tostring(durations:get(1)) == "timedelta64(2,'D')")
assert(lr.isnat(durations):get(3))
assert(not pcall(lr.loadtxt, {"9223372036854775808"}, {dtype = "timedelta64[D]"}))

local row = 0
local dates = lr.loadtxt(function()
  row = row + 1
  if row <= 4096 then return "2024" end
  if row == 4097 then return "2024-02-29" end
end, {dtype = "datetime64"})
assert(dates.dtype == "datetime64[D]")
assert(tostring(dates:get(1)) == "2024-01-01")
assert(tostring(dates:get(-1)) == "2024-02-29")

print("Loadtxt converters and temporal regression passed")
