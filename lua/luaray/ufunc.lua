local aliases = {
  abs = "absolute", divide = "true_divide", mod = "remainder", conj = "conjugate",
  bitwise_invert = "invert", bitwise_not = "invert",
  bitwise_left_shift = "left_shift", bitwise_right_shift = "right_shift",
  deg2rad = "radians", rad2deg = "degrees", acos = "arccos", asin = "arcsin",
  atan = "arctan", atan2 = "arctan2", acosh = "arccosh", asinh = "arcsinh", atanh = "arctanh",
}

local identities = {
  add = 0, multiply = 1, hypot = 0, gcd = 0,
  bitwise_and = -1, bitwise_or = 0, bitwise_xor = 0,
  logical_and = true, logical_or = false, logical_xor = false,
  logaddexp = -math.huge, logaddexp2 = -math.huge,
}

local reductions = {add = "sum", multiply = "prod", minimum = "min", maximum = "max"}
local native_reduce = {logical_and = true, logical_or = true, logical_xor = true,
                       bitwise_and = true, bitwise_or = true, bitwise_xor = true,
                       gcd = true, lcm = true}
local ordered = {add = true, multiply = true, minimum = true, maximum = true,
                 fmin = true, fmax = true}

local function copy(source)
  local result = {}
  for key, value in pairs(source) do result[key] = value end
  return result
end

return function(lr)
  local states = setmetatable({}, {__mode = "k"})
  local registry = setmetatable({}, {__mode = "v"})
  local methods = {}
  local product_info, product_dtypes = require("luaray.products")(lr)

  function methods:outer(first, second, ...)
    local a, b = lr.asanyarray(first), lr.asanyarray(second)
    local trailing, leading = a.shape, {}
    for i = 1, a.ndim do leading[i] = 1 end
    for i, length in ipairs(b.shape) do
      trailing[a.ndim + i] = 1
      leading[a.ndim + i] = length
    end
    return self(lr.reshape(a, trailing), lr.reshape(b, leading), ...)
  end

  function methods:reduce(input, options)
    local opts
    if options == nil or type(options) == "number" or options == false then
      opts = {axis = options}
    elseif type(options) == "table" then
      opts = copy(options)
    else
      error("ufunc reduce expects an axis or options table", 2)
    end
    if opts.axis == nil then opts.axis = 1
    elseif opts.axis == false then opts.axis = nil end
    local name = states[self].info.name
    local array = lr.asanyarray(input)
    if (name == "lcm" or states[self].fold) and opts.where == true then opts.where = nil end
    if native_reduce[name] or states[self].fold then return lr._ufunc_reduce(name, array, next(opts) and opts or nil) end
    if opts.dtype ~= nil and (name == "minimum" or name == "maximum") then
      array = lr.astype(array, opts.dtype)
      opts.dtype = nil
    end
    return lr[reductions[name]](array, next(opts) and opts or nil)
  end

  function methods:accumulate(input, ...)
    return lr._ufunc_accumulate(states[self].info.name, lr.asanyarray(input), ...)
  end

  function methods:reduceat(input, indices, ...)
    return lr._ufunc_reduceat(states[self].info.name, lr.asanyarray(input), indices, ...)
  end

  function methods:resolve_dtypes(dtypes, options)
    local info = states[self].info
    if info.signature then return product_dtypes(dtypes, options) end
    return lr._ufunc_resolve_dtypes(info.name, dtypes, options)
  end

  function methods:at(target, selectors, ...)
    return lr._ufunc_at(states[self].info.name, target, selectors, ...)
  end

  local metatable = {
    __name = "luaray.ufunc",
    __call = function(self, ...) return states[self].execute(...) end,
    __tostring = function(self) return "ufunc(" .. states[self].info.name .. ")" end,
    __newindex = function() error("ufunc descriptors are read-only", 2) end,
    __index = function(self, key)
      local info = states[self].info
      if key == "types" then return copy(info.types) end
      if key == "identity" then return identities[info.name] end
      if info.signature and (key == "outer" or key == "at") then return nil end
      if key == "outer" and info.nin ~= 2 then return nil end
      if key == "reduce" and not (reductions[info.name] or native_reduce[info.name] or states[self].fold) then return nil end
      if (key == "accumulate" or key == "reduceat") and not (ordered[info.name] or native_reduce[info.name] or states[self].scan) then return nil end
      if key == "at" and (info.nout ~= 1 or info.nin < 1 or info.nin > 2) then return nil end
      return info[key] or methods[key]
    end,
  }

  function lr.ufunc(name)
    if type(name) ~= "string" then error("ufunc requires an operation name", 2) end
    name = aliases[name] or name
    local existing = registry[name]
    if existing then return existing end
    local execute = lr[name]
    local info = product_info(name) or lr._ufunc_info(name)
    if type(execute) ~= "function" or info == nil then
      error("unknown native ufunc '" .. name .. "'", 2)
    end
    local result = setmetatable({}, metatable)
    states[result] = {execute = execute, info = info, fold = info.fold, scan = info.scan}
    info.fold, info.scan = nil, nil
    registry[name] = result
    return result
  end
end
