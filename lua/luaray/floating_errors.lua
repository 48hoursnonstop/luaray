local defaults = {divide = "warn", over = "warn", under = "ignore", invalid = "warn"}
local modes = {ignore = true, warn = true, raise = true, call = true, print = true, log = true}
local conditions = {
  {"divide", "divide by zero", 1},
  {"over", "overflow", 2},
  {"under", "underflow", 4},
  {"invalid", "invalid value", 8},
}
local operations = {
  "true_divide", "add", "subtract", "multiply", "power", "float_power",
  "floor_divide", "remainder", "fmod", "divmod", "negative",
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
    if not modes[mode] then
      error("floating-point mode must be ignore, warn, raise, call, print or log", 3)
    end
  end
  local next_state = {}
  for category, value in pairs(previous) do
    next_state[category] = options[category] or options.all or value
  end
  return next_state
end

return function(lr)
  local capture, configure_operators = lr._capture_fp_status, lr._configure_fp_operators
  lr._capture_fp_status, lr._configure_fp_operators = nil, nil
  local states = setmetatable({}, {__mode = "k"})
  local handlers = setmetatable({}, {__mode = "k"})

  function lr.geterrcall()
    return handlers[coroutine.running()]
  end

  function lr.seterrcall(handler)
    local kind = type(handler)
    if handler ~= nil and kind ~= "function" and
        not ((kind == "table" or kind == "userdata") and type(handler.write) == "function") then
      error("floating-point handler must be a function or an object with a write method", 2)
    end
    local thread = coroutine.running()
    local previous = handlers[thread]
    handlers[thread] = handler
    return previous
  end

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
      local mt = getmetatable(callback)
      if type(mt) ~= "table" or type(mt.__call) ~= "function" then
        error("errstate callback must be callable", 2)
      end
    end
    local thread = coroutine.running()
    local previous, previous_handler = states[thread], handlers[thread]
    local previous_buffer = lr.getbufsize()
    states[thread] = configuration(previous or defaults, options)
    local closed = false
    local scope = setmetatable({}, {
      __metatable = false,
      __close = function()
        if not closed then
          states[thread], handlers[thread], closed = previous, previous_handler, true
          lr.setbufsize(previous_buffer)
        end
      end,
    })
    if callback == nil then return scope end
    local guard <close> = scope
    return callback(...)
  end

  local function report(mode, detail, name, flags, thread)
    local message = detail .. " encountered in " .. name
    if mode == "raise" then error(message, 3) end
    if mode == "warn" then warn(message)
    elseif mode == "print" then assert(io.stderr:write("Warning: " .. message .. "\n"))
    elseif mode == "call" then
      local handler = handlers[thread]
      if type(handler) ~= "function" then error("floating-point call mode needs a function", 3) end
      handler(detail, flags)
    elseif mode == "log" then
      local handler = handlers[thread]
      local kind = type(handler)
      if (kind ~= "table" and kind ~= "userdata") or type(handler.write) ~= "function" then
        error("floating-point log mode needs an object with a write method", 3)
      end
      handler:write("Warning: " .. message .. "\n")
    end
  end

  local function finish(state, thread, name, flags, ...)
    if flags ~= 0 then
      for _, condition in ipairs(conditions) do
        local mode = state[condition[1]]
        if mode ~= "ignore" and flags & condition[3] ~= 0 then
          report(mode, condition[2], name, flags, thread)
        end
      end
    end
    return ...
  end

  local wrappers = {}
  local function checked(name, execute)
    return function(...)
      local thread = coroutine.running()
      local state = states[thread] or defaults
      return finish(state, thread, name, capture(execute, ...))
    end
  end

  configure_operators(checked)
  for _, name in ipairs(operations) do
    local execute = lr[name]
    wrappers[execute] = wrappers[execute] or checked(name, execute)
  end
  for name, execute in pairs(lr) do
    if wrappers[execute] then lr[name] = wrappers[execute] end
  end
end
