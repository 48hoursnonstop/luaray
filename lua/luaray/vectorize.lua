local function callable(value)
  if type(value) == "function" then return true end
  local mt = getmetatable(value)
  return type(mt) == "table" and type(mt.__call) == "function"
end

local function list_size(values, name)
  if type(values) ~= "table" then error(name .. " must be a list", 4) end
  local size = #values
  for index in pairs(values) do
    if math.type(index) ~= "integer" or index < 1 or index > size then
      error(name .. " must be a contiguous list", 4)
    end
  end
  for i = 1, size do
    if rawget(values, i) == nil then error(name .. " must be a contiguous list", 4) end
  end
  return size
end

local function parse_options(lr, options)
  if options == nil then return nil, {} end
  if type(options) ~= "table" then error("vectorize options must be a table", 3) end
  for key in pairs(options) do
    if key ~= "otypes" and key ~= "excluded" then error("unknown vectorize option", 3) end
  end
  local dtypes
  if options.otypes ~= nil then
    local entries = type(options.otypes) == "table" and options.otypes or {options.otypes}
    if list_size(entries, "otypes") == 0 then error("otypes must specify at least one dtype", 3) end
    dtypes = {}
    for i, spec in ipairs(entries) do dtypes[i] = lr.dtype(spec) end
  end
  local excluded = {}
  if options.excluded ~= nil then
    list_size(options.excluded, "excluded")
    for _, index in ipairs(options.excluded) do
      if math.type(index) ~= "integer" or index < 1 then
        error("excluded positions must be positive integers", 3)
      end
      excluded[index] = true
    end
  end
  return dtypes, excluded
end

local function scalar(value)
  if value == nil or type(value) == "table" or type(value) == "function"
      or type(value) == "userdata" and value.ndim and value.ndim ~= 0 then
    error("vectorized functions must return scalar values", 4)
  end
  return value
end

local function infer_dtypes(lr, values)
  if values.n == 0 then error("vectorized function returned no values", 3) end
  local dtypes = {}
  for i = 1, values.n do
    local dtype = lr.dtype(lr.asanyarray(scalar(values[i])).dtype)
    if dtype.kind == "U" or dtype.kind == "S" then dtype = lr.dtype(dtype.kind)
    elseif dtype.kind == "M" then dtype = lr.dtype("datetime64")
    elseif dtype.kind == "m" then dtype = lr.dtype("timedelta64") end
    dtypes[i] = dtype
  end
  return dtypes
end

local function storage(lr, count, dtypes)
  local outputs = {}
  for i, dtype in ipairs(dtypes) do
    local temporal = dtype.kind == "M" or dtype.kind == "m"
    local dynamic = dtype.itemsize == 0 or temporal and lr.datetime_data(dtype) == "generic"
    outputs[i] = {dtype = dtype, dynamic = dynamic,
                  values = dynamic and {} or lr.empty({count}, dtype)}
  end
  return outputs
end

local function store(lr, target, index, value)
  value = scalar(value)
  if target.dynamic and type(value) == "userdata" and value.ndim == 0 then
    local kind = target.dtype.kind
    if kind == "S" or kind == "U" then value = lr.astype(value, target.dtype):item()
    else value = value:item() end
  end
  target.values[index] = value
end

return function(lr)
  function lr.vectorize(callback, options)
    if not callable(callback) then error("vectorize requires a callable", 2) end
    local explicit, excluded = parse_options(lr, options)

    return function(...)
      local arguments = table.pack(...)
      local varying, positions = {}, {}
      for i = 1, arguments.n do
        if not excluded[i] then
          varying[#varying + 1] = lr.asanyarray(arguments[i])
          positions[#positions + 1] = i
        end
      end
      local iter = #varying > 0 and lr.broadcast(table.unpack(varying)) or nil
      local count, shape = iter and iter.size or 1, iter and iter.shape or {}
      if count == 0 then
        if not explicit then error("vectorize needs otypes for empty inputs", 2) end
        local result = {}
        for i, dtype in ipairs(explicit) do result[i] = lr.empty(shape, dtype) end
        return table.unpack(result)
      end
      local outputs = explicit and storage(lr, count, explicit) or nil
      for index = 1, count do
        if iter then
          local values = iter:next()
          for i, position in ipairs(positions) do arguments[position] = values[i] end
        end
        local returned = table.pack(callback(table.unpack(arguments, 1, arguments.n)))
        if not outputs then outputs = storage(lr, count, infer_dtypes(lr, returned)) end
        if #outputs ~= returned.n then
          error("vectorized function returned a different number of values", 2)
        end
        for i, target in ipairs(outputs) do store(lr, target, index, returned[i]) end
      end
      local result = {}
      for i, target in ipairs(outputs) do
        local values = target.dynamic and lr.array(target.values, target.dtype) or target.values
        result[i] = lr.reshape(values, shape)
      end
      return table.unpack(result)
    end
  end
end
