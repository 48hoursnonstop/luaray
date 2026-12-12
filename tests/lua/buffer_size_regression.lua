local lr = require("luaray")
assert(lr.getbufsize() == 8192)
for _,invalid in ipairs({false,true,-16,0,15,16.0,17,10000016,"16",{},math.maxinteger}) do
  assert(not pcall(lr.setbufsize,invalid) and lr.getbufsize()==8192)
end
assert(not pcall(lr.setbufsize) and not pcall(lr.setbufsize,16,32))
assert(not pcall(lr.getbufsize,16))

-- A cast to half precision rounds after each buffer. A segment uses one loop.
local cycle = {1000.25,0.125,-1000,1.5,1/3}
local t = {}
for i=1,33 do t[i]=cycle[(i-1)%5+1] end
local x = lr.array(t,"float32")
local function sum() return lr.sum(x,{dtype="float16"}) end
assert(sum()==11.875)
local task = coroutine.create(function()
  assert(lr.getbufsize()==8192)
  local guard <close> = lr.errstate({})
  assert(lr.setbufsize(16)==8192)
  assert(sum()==12 and lr.ufunc("add"):reduceat(x,{1},{dtype="float16"})[1]==11.875)
  coroutine.yield(lr.getbufsize())
  assert(lr.getbufsize()==16 and sum()==12)
  assert(not pcall(lr.errstate,{},function()
    assert(lr.setbufsize(32)==16)
    error("restore on error")
  end))
  assert(lr.getbufsize()==16)
end)
assert(lr.setbufsize(10000000)==8192)
local ok,n = coroutine.resume(task)
assert(ok and n==16)
assert(lr.getbufsize()==10000000 and sum()==11.875)
assert(lr.setbufsize(8192)==10000000)
assert(coroutine.resume(task))
assert(lr.getbufsize()==8192 and sum()==11.875)

do
  local guard <close> = lr.errstate({all="ignore"})
  lr.setbufsize(16)
  local mask = lr.greater(x,0)
  local out = lr.full({33},-1,"float64")
  lr.add(x,1,{out=out,where=mask})
  assert(out[1]==1001.25 and out[3]==-1 and out[33]==-1)
  assert(not pcall(lr.power,{1,2},{2,-2}))
  assert(lr.getbufsize()==16 and sum()==12)
end
assert(lr.getbufsize()==8192)
