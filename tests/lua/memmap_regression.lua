local lr = require("luaray")
local path = os.tmpname()
local cleanup <close> = setmetatable({path}, {__close=function(t) os.remove(t[1]) end})
local w = lr.memmap(path, {shape={2,2}, dtype="int16", mode="w+", order="F", offset=7})
assert(w.filename == path and w.mode == "w+" and w.offset == 7)
assert(w.flags.f_contiguous and w.flags.writeable and not w.flags.owndata)
assert(not w.flags.aligned)
w[1][1], w[1][2], w[2][1], w[2][2] = 1, 3, 2, 4
w:flush()

local view = lr.flip(w,1)
local copy = view:copy()
assert(copy.flush == nil and copy.filename == nil)
w = nil
collectgarbage("collect")
assert(view.filename == path and view[1][2] == 4)
view[1][1] = 12
view:flush()

local read = lr.memmap(path, {dtype="int16", mode="readonly", offset=7})
assert(read.mode=="r" and not read.flags.writeable)
assert(lr.array_equal(read,{1,12,3,4}))
assert(not pcall(function() read[1]=0 end))

local private = lr.memmap(path, {dtype="int16",mode="copyonwrite",offset=7})
private[1] = 99
private:flush()
assert(private[1] == 99 and read[1] == 1)
assert(not pcall(lr.memmap, path, {mode="w+"}))
assert(not pcall(lr.memmap, path, {mode="w+",shape={-1}}))
assert(not pcall(lr.memmap, path, {mode="w+",shape={math.maxinteger,2}}))
assert(not pcall(lr.memmap, path, {mode="r",shape={128}}))
assert(not pcall(lr.memmap, path, {mode="r",offset=-1}))
assert(not pcall(lr.memmap, path, {mode="r",offset=1.25}))
assert(not pcall(lr.memmap, path .. "\0", {mode="r"}))
assert(lr.array_equal(read,{1,12,3,4}))

-- Verify the mapping's off_t path above 32 bits using a sparse file.
local sparse_path = os.tmpname()
local sparse_cleanup <close> = setmetatable({sparse_path},
    {__close=function(t) os.remove(t[1]) end})
local offset = 2^33 + 11
offset = math.tointeger(offset)
local sparse = lr.memmap(sparse_path, {mode="w+",offset=offset,shape=4})
sparse[4] = 42
sparse:flush()
local file = assert(io.open(sparse_path,"rb"))
assert(file:seek("end") == offset + 4)
assert(file:seek("set",offset) == offset)
assert(file:read(4) == string.char(0,0,0,42))
assert(file:close())

local f = assert(io.tmpfile())
assert(f:setvbuf("full",8192))
assert(f:write("xyzabc"))
local borrowed = lr.memmap(f, {mode="w+",offset=2,shape=3})
assert(f:seek()==6 and borrowed.filename==nil)
assert(lr.array_equal(borrowed,{122,97,98}))
borrowed[2]=45
assert(f:close())
borrowed:flush()
assert(lr.array_equal(borrowed,{122,45,98}))
assert(not pcall(lr.memmap,f))
