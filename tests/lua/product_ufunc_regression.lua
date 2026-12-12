local lr = require("luaray")
local signatures = {
  matmul = "(n?,k),(k,m?)->(n?,m?)", matvec = "(m,n),(n)->(m)",
  vecmat = "(n),(n,m)->(m)", vecdot = "(n),(n)->()",
}
for name,signature in pairs(signatures) do
  local op = lr.ufunc(name)
  assert(op.signature == signature and op.nin == 2 and op.nout == 1 and op.nargs == 3)
  assert(op.identity == nil and op.ntypes == 18 and #op.types == op.ntypes)
  assert(not op.outer and not op.reduce and not op.at)
  local types = op.types
  types[1] = "broken"
  assert(op.types[1] == "??->?")
  assert(op:resolve_dtypes({"int16","float32"})[3] == lr.types.float32)
  assert(not pcall(op.resolve_dtypes,op,{"timedelta64[h]","float64"}))
  assert(not pcall(op.resolve_dtypes,op,{"float64","float64","int16"}))
  assert(not pcall(op.resolve_dtypes,op,{"int16","float32"},{casting="no"}))
end

local a = lr.array({{1,2,3},{4,5,6}},"int16")
local b = lr.array({{3,1,0},{0,1,3}},"int16")
local mul = lr.ufunc("matmul")
local c = mul(a,b,{axes={{1,2},{2,1},{2,1}},dtype="float64"})
assert(c.flags.owndata and c.flags.f_contiguous and c.dtype == "float64")
assert(lr.array_equal(c, {{5,17},{11,23}}))
assert(lr.array_equal(lr.matvec(a,{1,2},{axes={{2,1},1,1}}),{9,12,15}))
local dot = lr.ufunc("vecdot")
local columns = dot(a,b,{axis=1,keepdims=true})
assert(lr.array_equal(columns,{{3,7,18}}))
assert(columns.flags.owndata and columns.strides[1] == 2)
assert(lr.array_equal(dot(a,lr.transpose(b),{axes={2,1}}),{5,23}))
local buf = lr.empty({3,1},"int32")
assert(rawequal(dot(a,b,{axes={1,1,2},keepdims=true,out=buf}),buf))
assert(lr.array_equal(buf,{{3},{7},{18}}))
local batch = lr.empty({3,2,2},"float64")
assert(rawequal(mul(a,lr.transpose(b),batch),batch))
assert(lr.array_equal(batch[3],{{5,11},{17,23}}))
local square = lr.array({{1,2},{3,4}},"int32")
local out = lr.transpose(square)
assert(rawequal(mul(square,square,{out=out,order="F"}),out))
assert(lr.array_equal(out,{{7,10},{15,22}}))
local integers = lr.empty({2},"int16")
lr.matvec(a,{1.5,0,0},{casting="unsafe",out=integers})
assert(lr.array_equal(integers,{1,6}))
assert(lr.matvec({{120,120}},{2,2},{dtype="int8"})[1] == -32)
assert(lr.matvec({{120,120}},{2,2},{sig="dd->d"})[1] == 480)
local empty = lr.matmul(lr.empty({2,0}),lr.empty({0,3}))
assert(lr.array_equal(empty,lr.zeros({2,3})))
for _,opts in ipairs({
    {axis=1},{keepdims=false},{axes={{1,1},{1,2},{1,2}}},
    {axes={{1,2},{1,2},{1,1}}},{axes={1,2}},{dtype="d",signature="dd->d"},
    {casting="invalid"},{order="Z"},{order=false},{where=false},{out=11}
}) do
  assert(not pcall(mul,square,square,opts))
end
assert(not pcall(dot,a,b,{axis=1,axes={1,1}}))
assert(not pcall(dot,a,b,{axis=0}))
assert(not pcall(dot,a,b,{keepdims=true,out=lr.empty({2,2})}))

-- The conjugating product must be independent of the output layout.
local v = lr.array({{0,1,2,3},{4,0,1,2}},"F") + lr.complex(0,0.5)
local m = lr.array({{{0,1,2},{3,4,0},{1,2,3},{4,0,1}}},"F") + lr.complex(0,0.5)
local y = lr.vecmat(v,m,{order="F"})
assert(y.flags.f_contiguous and lr.array_equal(y,lr.vecmat(v,m,{order="C"})))
assert(y:get(1,2)==lr.complex(9,-0.5) and y:get(2,3)==lr.complex(14,0.5))

-- A product can be both C- and F-contiguous and still have the wrong
-- singleton strides for an explicit order or one inferred from the inputs.
local x = lr.ones({1,1,5,4}, "int16")
local y = lr.ones({1,1,4}, "int16")
local c_order = lr.matvec(x,y,{order="C"})
local f_order = lr.matvec(x,y,{order="F"})
assert(lr.array_equal(c_order,f_order) and f_order.flags.owndata)
assert(table.concat(c_order.strides,",") == "10,10,2")
assert(table.concat(f_order.strides,",") == "2,2,2")
local automatic = lr.matvec(lr.asfortranarray(x),y,{order="A"})
assert(table.concat(automatic.strides,",") == "2,2,2")
assert(rawequal(c_order,lr.matvec(x,y,{order="F",out=c_order})))
assert(table.concat(c_order.strides,",") == "10,10,2")
