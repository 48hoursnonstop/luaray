local lr = require("luaray")
local bits = lr.random.SFC64(42)
local rng = lr.random.Generator(bits)
assert(lr.random.default_rng(bits)==rng and rng.bit_generator==bits)
assert(bits.seed_seq.entropy==42)
assert(bits:raw_hex()=="87a9e37f3ed2c19d")
assert(bits:spawn(1)[1]:raw_hex()=="086f9d6450b3c397")
assert(not bits.advance and not bits.jumped)
assert(not pcall(rng.advance,rng,1))
assert(not pcall(lr.random.SFC64,-1))
assert(not pcall(lr.random.SFC64,42,0))
assert(not pcall(lr.random.SFC64,bits))
rng:reseed(42)
local initial=bits.state
assert(initial.bit_generator=="SFC64" and initial.state.state[4]==13)
initial.state.state[4]=999
assert(bits.state.state.state[4]==13)
rng:random(1,"float32")
local snapshot=bits.state
assert(snapshot.has_uint32==1)
local reference=rng:random(20,"float32")
bits.state=snapshot
assert(lr.array_equal(reference,rng:random(20,"float32")))
local stable=bits.state
for _,bad in ipairs({lr.zeros({3},"uint64"),lr.zeros({4},"int64"),lr.zeros({2,2},"uint64"),{}}) do
  local state=bits.state
  state.state.state=bad
  assert(not pcall(function() bits.state=state end))
  assert(lr.array_equal(stable.state.state,bits.state.state.state))
end
local wrong=bits.state
wrong.uinteger=-1
assert(not pcall(function() bits.state=wrong end))
local pcg=lr.random.PCG64(42)
assert(not pcall(function() bits.state=pcg.state end))
assert(not pcall(function() pcg.state=bits.state end))
local sequence=lr.random.SeedSequence(42)
rng:reseed(sequence)
assert(bits.seed_seq==sequence and bits:raw_hex()=="87a9e37f3ed2c19d")
local child=rng:spawn(1)[1]
assert(child.bit_generator.state.bit_generator=="SFC64")
assert(child:raw_hex()=="086f9d6450b3c397")
