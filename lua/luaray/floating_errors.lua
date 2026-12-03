local defaults = {divide = "warn", over = "warn", under = "ignore", invalid = "warn"}
local modes = {ignore = true, warn = true, raise = true}
local conditions = {
  {"divide", "divide by zero", 1},
  {"over", "overflow", 2},
  {"under", "underflow", 4},
  {"invalid", "invalid value", 8},
}
local operations = {
  "true_divide", "add", "subtract", "multiply", "power", "float_power",
  "reciprocal", "square", "sqrt", "exp", "exp2", "expm1", "log", "log2",
  "log10", "log1p", "logaddexp", "logaddexp2", "arcsin", "arccos",
  "arccosh", "arctanh", "sinh", "cosh", "ldexp",
}

local function configuration(previous, options)
  if options ~= nil and type(options) ~= "table" then
    error("floating-point settings must be a table", 3)
  end
  options = options or {}
  for category, mode in pairs(options) do
    if category ~= "all" and not defaults[category] then
      error("unknown floating-point error category", 3)
    end
    if not modes[mode] then error("floating-point mode must be ignore, warn or raise", 3) end
  end
  local next_state = {}
  for category, value in pairs(previous) do
    next_state[category] = options[category] or options.all or value
  end
  return next_state
end

return function(lr)
  local capture = lr._capture_fp_status
  lr._capture_fp_status = nil
  local states = setmetatable({}, {__mode = "k"})

  function lr.geterr()
    local snapshot = {}
    for name, mode in pairs(states[coroutine.running()] or defaults) do
      snapshot[name] = mode
    end
    return snapshot
  end

  function lr.seterr(options)
    local previous = lr.geterr()
    states[coroutine.running()] = configuration(previous, options)
    return previous
  end

  function lr.errstate(options, callback, ...)
    if callback ~= nil and type(callback) ~= "function" then
      error("errstate callback must be a function", 2)
    end
    local thread = coroutine.running()
    local previous = states[thread]
    states[thread] = configuration(previous or defaults, options)
    local closed = false
    local scope = setmetatable({}, {
      __metatable = false,
      __close = function()
        if not closed then states[thread], closed = previous, true end
      end,
    })
    if callback == nil then return scope end
    local guard <close> = scope
    return callback(...)
  end

  local wrappers = {}
  local function checked(name, execute)
    return function(...)
      local state = states[coroutine.running()] or defaults
      if state.divide == "ignore" and state.over == "ignore" and
          state.under == "ignore" and state.invalid == "ignore" then
        return execute(...)
      end
      local flags, result = capture(execute, ...)
      if flags ~= 0 then
        for _, condition in ipairs(conditions) do
          local mode = state[condition[1]]
          if mode ~= "ignore" and flags & condition[3] ~= 0 then
            local message = condition[2] .. " encountered in " .. name
            if mode == "raise" then error(message, 2) end
            warn(message)
          end
        end
      end
      return result
    end
  end

  for _, name in ipairs(operations) do
    local execute = lr[name]
    wrappers[execute] = wrappers[execute] or checked(name, execute)
  end
  for name, execute in pairs(lr) do
    if wrappers[execute] then lr[name] = wrappers[execute] end
  end
end
