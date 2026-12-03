local lr = require("luaray")
local path = os.tmpname()
local cleanup <close> = setmetatable({path}, {__close=function(t) os.remove(t[1]) end})
do
  local file <close> = assert(io.open(path,"wb"))
  assert(file:write("previous contents"))
end
assert(not pcall(lr.open_memmap,path,{mode="w+"}))
assert(not pcall(lr.open_memmap,path,{mode="w+",shape={-1}}))
assert(not pcall(lr.open_memmap,path,{mode="w+",shape={math.maxinteger,2}}))
assert(not pcall(lr.open_memmap,path,{mode="w+",shape={1,2},order="K"}))
do
  local file <close> = assert(io.open(path,"rb"))
  assert(file:read("a")=="previous contents")
end

local a = lr.open_memmap(path,{mode="w+",shape={2,3},order="F",dtype="int16",version=2})
assert(a.mode=="r+" and a.filename==path and a.flags.f_contiguous)
assert(lr.array_equal(a,lr.zeros({2,3})))
a[2][3]=42
a:flush()
assert(lr.load(path)[2][3]==42)
local readonly=lr.open_memmap(path,{mode="r"})
assert(not readonly.flags.writeable and readonly[2][3]==42)
assert(not pcall(lr.open_memmap,path,{mode="r",max_header_size=10}))
local private=lr.open_memmap(path,{mode="c"})
private[2][3]=17
private:flush()
assert(lr.load(path)[2][3]==42)

local largepath=os.tmpname()
local large_cleanup <close> = setmetatable({largepath},{__close=function(t) os.remove(t[1]) end})
local huge=lr.open_memmap(largepath,{mode="w+",shape=100000000,dtype="uint8"})
huge[100000000]=35
huge:flush()
assert(huge[1]==0 and not huge.flags.owndata)
local large=lr.load(largepath,{mmap_mode="r"})
assert(large[100000000]==35 and large.shape[1]==100000000)
