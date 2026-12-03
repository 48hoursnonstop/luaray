local lr = require("luaray")
local info = lr.__array_namespace_info__()
local capabilities = info:capabilities()
assert(capabilities["boolean indexing"] and capabilities["data-dependent shapes"])
assert(info:default_device() == "cpu" and #info:devices() == 1)
assert(info:devices()[1] == "cpu")
assert(info:default_dtypes().indexing == lr.types.intp)

local types = info:dtypes({device = "cpu", kind = {"bool", "real floating"}})
assert(types.bool == lr.types.bool and types.float32 == lr.types.float32)
assert(types.float64 == lr.types.float64 and types.int16 == nil)
types.float32 = nil
assert(info:dtypes({kind = "real floating"}).float32 == lr.types.float32)
assert(not pcall(info.dtypes, info, {kind = "unknown"}))
assert(not pcall(info.dtypes, info, {kind = {real = "numeric"}}))
assert(not pcall(info.default_dtypes, info, {device = "gpu"}))

local shape = {}
for i = 1, capabilities["max dimensions"] do shape[i] = 1 end
local a = lr.zeros(shape, "int8")
assert(a.ndim == capabilities["max dimensions"])
assert(a.device == "cpu")
assert(rawequal(a, a:to_device("cpu")))
assert(not pcall(a.to_device, a, "cuda"))
assert(not pcall(a.to_device, a, "cpu", false))
shape[#shape + 1] = 1
assert(not pcall(lr.zeros, shape, "int8"))

local values = lr.arange(4)
local view = lr.flip(values)
assert(rawequal(view, view:to_device("cpu", nil)))
view[1] = 14
assert(values[4] == 14)
