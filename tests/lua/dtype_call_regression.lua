local lr = require("luaray")
local types = lr.types

assert(lr.int16 == "int16")
assert(types.int16 == lr.dtype(lr.int16))
assert(types.int16(7).dtype == "int16" and types.int16(7):item() == 7)
assert(types.uint8().ndim == 0 and types.uint8():item() == 0)
assert(types.bool_():item() == false)
assert(lr.dtype(types.str_().dtype).kind == "U" and types.str_():item() == "")
assert(types.bytes_():item() == "")

local exact = types.uint64("18446744073709551615")
assert(lr.base_repr(exact, 16) == "FFFFFFFFFFFFFFFF")
local data = lr.arange(6):reshape({2, 3}).T
local cast = types.float32(data)
assert(cast.flags.f_contiguous and cast.shape[1] == 3)
assert(cast.dtype == "float32" and lr.array_equal(data, cast))
cast[1][1] = 42
assert(data[1][1] == 0)
assert(lr.array({1, 2}, types.int16).dtype == "int16")

assert(lr.dtype("datetime64[D]")():item().isnat)
assert(lr.dtype("timedelta64[s]")("NaT"):item().isnat)
assert(lr.dtype("timedelta64[s]")():item().isnat)
assert(lr.dtype(">U2")("é").dtype == ">U2")
assert(not pcall(types.int8, 300))
assert(not pcall(types.uint64, "18446744073709551616"))
assert(not pcall(types.float64, "this is text"))
assert(not pcall(types.int32, 1, 2))
