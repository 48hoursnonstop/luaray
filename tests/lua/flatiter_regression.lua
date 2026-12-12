local lr = require("luaray")
local a = lr.arange(1,7):reshape({2,3})
local x = lr.transpose(a)
local f = lr.flatiter(x)
assert(rawequal(f.base,x) and #f==6 and f.index==1)
assert(f:next()==1 and f()==4 and f.index==3)
assert(table.concat(f.coords,",")=="2,1")
local copy = f:copy()
assert(f.index==3 and lr.array_equal(copy,{1,4,2,5,3,6}))
copy[1] = 55
assert(f[1]==1 and f.index==1 and f[-1]==6)
assert(lr.array_equal(f[lr.ellipsis],{1,4,2,5,3,6}))
assert(lr.array_equal(f[lr.s(nil,nil,-2)],{6,5,4}))
assert(lr.array_equal(f[{{2,4},{6,1}}],{{4,5},{6,1}}))
assert(lr.array_equal(f[{true,false,true,false,true,false}],{1,2,3}))
f[2]=44
assert(a:get(2,1)==44)
f[lr.s(1,nil,2)]={7,8}
assert(lr.array_equal(a,{{7,8,7},{44,5,6}}))
f[lr.array({true,false,false,true,false,true})]={-1,-2}
assert(lr.array_equal(a,{{-1,8,7},{44,-2,-1}}))
f[{1,3,1}]={3,5,8}
assert(f.index==1 and f[1]==8)
x.flat={11,12,13}
assert(lr.array_equal(a,{{11,13,12},{12,11,13}}))
local b=lr.arange(1,7)
b.flat[lr.s(nil,nil,-1)]=b
assert(lr.array_equal(b,{1,2,3,3,2,1}))
b.flat=x.flat
assert(lr.array_equal(b,{11,12,13,11,12,13}))
b.flat=lr.flip(b,1)
assert(lr.array_equal(b,{13,12,11,13,12,11}))

local owned=lr.flip(lr.array({false,true,false}),1).flat
collectgarbage()
local log={}
for v in owned do log[#log+1]=tostring(v) end
assert(table.concat(log,",")=="false,true,false" and owned()==nil)
owned:reset()
assert(owned()==false)
local scalar=lr.array(42)
assert(not lr.iterable(scalar) and lr.iterable(scalar.flat))
assert(scalar.flat[1]==42 and #scalar.flat.coords==0)
assert(lr.iterable({}) and lr.iterable("ab") and lr.iterable(a))
assert(not lr.iterable(1) and not lr.iterable(nil) and not lr.iterable(false))
local empty=lr.empty({0,3}).flat
assert(#empty==0 and empty()==nil and empty:copy().size==0)
assert(not pcall(lr.flatiter,{}))
for _,key in ipairs({0,7,-7,1.5,{true,false},lr.array({1.0},"d")}) do
  assert(not pcall(function() return f[key] end))
end
assert(not pcall(function() f[1]={1,2} end))
assert(not pcall(function() f.index=1 end))
local readonly=lr.broadcast_to(lr.array({1}),{3})
assert(not pcall(function() readonly.flat=2 end))
assert(not pcall(function() readonly.flat[3]=1 end))
local words=lr.array({"abc","d"},"U3")
assert(words.flat[1]=="abc")
assert(words.flat:copy()[2]=="d")
local dates=lr.array({"2024","2026"},"datetime64[Y]")
assert(tostring(dates.flat[2])=="2026")
