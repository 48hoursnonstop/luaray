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
