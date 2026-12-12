local lr = require("luaray")
local philox = lr.random.Philox
local bits = philox(42)
assert(bits:raw_hex() == "16092f00ecdab98a")
assert(bits:jumped():raw_hex() == "8a41e006d37c839b")
assert(bits:spawn(1)[1]:raw_hex() == "38411d067af41ba0")
local direct = philox(nil, {key=9, counter=15})
assert(direct:raw_hex() == "e6e7c0d9e4bc8aa1")
assert(direct.seed_seq == nil and not pcall(direct.spawn, direct, 1))
local rng = lr.random.Generator(direct)
rng:reseed(42)
assert(direct.seed_seq and direct:raw_hex() == "16092f00ecdab98a")
rng:random(1, "float32")
local st = direct.state
assert(st.has_uint32 == 1 and st.buffer_pos == 2)
local draws = rng:random(24, "float32")
direct.state = st
assert(lr.array_equal(draws, rng:random(24, "float32")))
direct.state = st
rng:advance(1)
assert(direct.state.has_uint32 == 0 and direct.state.buffer_pos == 4)
local control = philox(42)
control:random_raw(8, false)
assert(control:raw_hex() == direct:raw_hex())
local max = lr.ndarray({4}, {dtype="uint64", buffer=string.rep("\255",32)})
local wrap = philox(42, {counter=max})
wrap:random_raw(4, false)
assert(lr.array_equal(wrap.state.state.counter, lr.zeros({4}, "uint64")))
assert(wrap:raw_hex() == "16092f00ecdab98a")
local hi = lr.array({0,0,1,0}, "uint64")
assert(bits:jumped():raw_hex() == philox(42):advance(hi):advance(1):raw_hex())
assert(not pcall(philox, 1, {key=2}))
for _,opts in ipairs({{counter=-1},{key=-1},{key=hi},{counter={}},{foo=1},1}) do
  assert(not pcall(philox, nil, opts))
end
for _,field in ipairs({"buffer","buffer_pos","has_uint32","uinteger"}) do
  local bad = bits.state
  bad[field] = -1
  assert(not pcall(function() bits.state = bad end))
end
local bad = bits.state
bad.state.key = hi
assert(not pcall(function() bits.state = bad end))
assert(not pcall(function() bits.state = lr.random.SFC64(1).state end))
assert(not pcall(bits.advance,bits,lr.ones({2},"uint64")))
local unchanged = philox(42)
unchanged:raw_hex()
assert(lr.array_equal(bits:random_raw(8),unchanged:random_raw(8)))
