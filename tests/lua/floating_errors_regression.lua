local lr = require("luaray")
local initial = lr.geterr()
assert(initial.divide=="warn" and initial.over=="warn" and initial.invalid=="warn")
assert(initial.under=="ignore")
initial.divide = "ignore"
assert(lr.geterr().divide=="warn")

local previous = lr.seterr({all="ignore",divide="raise"})
assert(previous.divide=="warn" and lr.geterr().divide=="raise")
assert(not pcall(lr.seterr,{divide="unsafe"}))
assert(lr.geterr().divide=="raise")
assert(not pcall(lr.true_divide,{1.0},{0.0}))
assert(lr.divide==lr.true_divide)

local ok, failure = pcall(lr.errstate,{invalid="raise"},function(x)
  return lr.sqrt(x)
end,{-1.0})
assert(not ok and tostring(failure):find("invalid value",1,true))
assert(lr.geterr().invalid=="ignore")

do
  local scope <close> = lr.errstate({over="raise"})
  assert(not pcall(lr.exp,{1000.0}))
end
assert(lr.geterr().over=="ignore")

local task = coroutine.create(function()
  assert(lr.geterr().divide=="warn")
  return lr.errstate({under="raise"},function()
    coroutine.yield(lr.geterr().under)
    assert(not pcall(lr.multiply,{1e-300},{1e-300}))
    return "continued"
  end)
end)
local resumed, state = coroutine.resume(task)
assert(resumed and state=="raise")
assert(lr.geterr().under=="ignore")
resumed, state = coroutine.resume(task)
assert(resumed and state=="continued")

local output = lr.full({2},7,"float64")
local where = lr.array({false,true})
local values = lr.errstate({divide="raise"},lr.true_divide,{1.,6.},{0.,2.},{where=where,out=output})
assert(rawequal(values,output) and lr.array_equal(output,{7.,3.}))
lr.seterr(previous)

assert(lr.geterrcall()==nil)
local events={}
local listener=function(message,flags) events[#events+1]={message,flags} end
assert(lr.seterrcall(listener)==nil and lr.geterrcall()==listener)
assert(not pcall(lr.seterrcall,{}))
assert(lr.geterrcall()==listener)
local result=lr.errstate({all="call"},lr.true_divide,{1.0,0.0},{0.0,0.0})
assert(result[1]==math.huge and result[2]~=result[2])
assert(#events==2 and events[1][1]=="divide by zero" and events[1][2]==9)
assert(events[2][1]=="invalid value" and events[2][2]==9)

local messages={}
local writer={write=function(self,message) messages[#messages+1]=message; return self end}
do
  local scope <close> = lr.errstate({divide="log"})
  assert(lr.seterrcall(writer)==listener)
  lr.true_divide({1.0},{0.0})
end
assert(lr.geterrcall()==listener and messages[1]:find("Warning: divide by zero",1,true))
local stderr=io.stderr
io.stderr=writer
lr.errstate({invalid="print"},lr.sqrt,{-1.0})
io.stderr=stderr
assert(messages[2]:find("Warning: invalid value",1,true))
assert(lr.seterrcall(nil)==listener and lr.geterrcall()==nil)
assert(not pcall(lr.errstate,{divide="call"},lr.true_divide,{1.0},{0.0}))

local signed = lr.array({-128,2},"int8")
local divisor = lr.array({-1,0},"int8")
local ok_floor, floor_message = pcall(lr.errstate,{all="raise"},function()
  return signed // divisor
end)
assert(not ok_floor and floor_message:find("divide by zero",1,true))
local ok_over, overflow_message = pcall(lr.errstate,{all="ignore",over="raise"},function()
  return signed // divisor
end)
assert(not ok_over and overflow_message:find("overflow",1,true))
local mod = lr.errstate({all="ignore",over="raise"},function()
  return signed % divisor
end)
assert(lr.array_equal(mod,{0,0}))
local positive = lr.array({2},"uint8")
assert(not pcall(lr.errstate,{divide="raise"},lr.remainder,positive,lr.array({0},"uint8")))
assert(not pcall(lr.errstate,{divide="raise"},function() return lr.array({1.0}) / 0.0 end))

local largest_half = lr.array({65504}, "float16")
local overflow_half = pcall(lr.errstate, {over = "raise"}, lr.add,
    largest_half, lr.array({16}, "float16"))
assert(not overflow_half)
local tiny = lr.array({2^-24}, "float16")
assert(lr.errstate({under = "raise"}, lr.add, tiny, tiny)[1] == 2^-23)
assert(not pcall(lr.errstate, {under = "raise"}, lr.multiply, tiny,
    lr.array({0.5}, "float16")))
assert(not pcall(lr.errstate, {over = "raise"}, lr.add,
    lr.array({65520}, "float64"), largest_half, {dtype = "float16"}))

local numerator = lr.array({8,1}, "uint8")
local denominator = lr.array({3,0}, "uint8")
local quotient = lr.full({2}, 7, "uint8")
local remainder = lr.full({2}, 9, "uint8")
local ok_divmod = pcall(lr.errstate, {divide = "raise"}, lr.divmod,
    numerator, denominator, {out = {quotient, remainder}})
assert(not ok_divmod)
assert(lr.array_equal(quotient, {2,0}) and lr.array_equal(remainder, {2,0}))
local q, r = lr.errstate({divide = "raise"}, lr.ufunc("divmod"),
    numerator, denominator, {out = {quotient, remainder}, where = lr.array({true,false})})
assert(rawequal(q,quotient) and rawequal(r,remainder))
assert(not pcall(lr.errstate, {divide = "raise"}, lr.fmod, numerator, denominator))
