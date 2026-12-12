-- NumPy 2.5.5 lib/_function_base_impl.py:sort_complex.
return function(lr)
  local minmax_arrays = lr._minmax_arrays
  lr._minmax_arrays = nil

  local function options_for(options, allowed)
    if options == nil then return {} end
    if type(options) ~= "table" then error("expected an options table", 3) end
    for key in pairs(options) do
      if not allowed[key] then error("unsupported option " .. tostring(key), 3) end
    end
    return options
  end

  local function pair(value, name)
    if type(value) ~= "table" or value[1] == nil or value[2] == nil then
      error(name .. " requires two entries", 3)
    end
    for key in pairs(value) do
      if key ~= 1 and key ~= 2 then error(name .. " requires two entries", 3) end
    end
    return value
  end

  local function prepare_output(target, source)
    if type(target) ~= "userdata" or target.ndim ~= source.ndim or not target.flags.writeable then
      error("minmax requires writable output arrays of the reduced shape", 3)
    end
    local shape = target.shape
    for axis, length in ipairs(source.shape) do
      if shape[axis] ~= length then error("wrong minmax output shape", 3) end
    end
    if target.dtype == source.dtype then return source end
    return lr.astype(source, target.dtype)
  end

  function lr.minmax(input, options)
    local opts = options_for(options, {axis=true, out=true, keepdims=true, initial=true, where=true})
    if opts.keepdims ~= nil and type(opts.keepdims) ~= "boolean" then
      error("keepdims must be boolean", 2)
    end
    local array = lr.asarray(input)
    local initial = opts.initial
    if initial ~= nil then
      if type(initial) == "table" then
        pair(initial, "initial")
      else
        initial = {initial, initial}
      end
      initial = lr.array(initial, array.dtype)
    end
    local mask = opts.where
    if type(mask) == "table" then mask = lr.array(mask, "bool") end
    local lower, upper = minmax_arrays(array, opts.axis, mask, initial, opts.keepdims)
    if opts.out ~= nil then
      local out = pair(opts.out, "out")
      -- Stage both conversions before writing, including when out aliases input.
      lower = prepare_output(out[1], lower)
      upper = prepare_output(out[2], upper)
      lr.copyto(out[1], lower, "no")
      lr.copyto(out[2], upper, "no")
      return out[1], out[2]
    end
    if lower.ndim == 0 then return lower:item(), upper:item() end
    return lower, upper
  end

  function lr.top_k(input, k, options)
    local opts = options_for(options, {axis=true, mode=true, sorted=true})
    if math.type(k) ~= "integer" or k < 0 then error("k must be a nonnegative integer", 2) end
    if opts.mode ~= nil and opts.mode ~= "largest" and opts.mode ~= "smallest" then
      error("mode must be 'largest' or 'smallest'", 2)
    end
    if opts.sorted ~= nil and type(opts.sorted) ~= "boolean" then error("sorted must be boolean", 2) end
    local array = lr.asarray(input)
    if opts.axis == false then array = array:ravel() end
    local axis = opts.axis or -1
    if math.type(axis) ~= "integer" then error("axis must be an integer or false", 2) end
    if axis < 0 then axis = array.ndim + axis + 1 end
    if axis < 1 or axis > array.ndim then error("axis out of range", 2) end
    local length = array.shape[axis]
    if array.size == 0 or k == 0 then
      local shape = array.shape
      shape[axis] = math.min(k, length)
      return lr.empty(shape, array.dtype), lr.empty(shape, "intp")
    end
    if k > length then error("k exceeds the axis length", 2) end
    local order = {axis=axis, descending=opts.mode ~= "smallest"}
    local indices = lr.argpartition(array, k, order)
    if k < length then
      local slices = {}
      for i = 1, axis - 1 do slices[i] = lr.slice() end
      slices[axis] = lr.slice(1, k + 1)
      indices = indices:get(table.unpack(slices))
    end
    local values = lr.take_along_axis(array, indices, axis)
    if opts.sorted ~= false then
      local ranks = lr.argsort(values, order)
      values = lr.take_along_axis(values, ranks, axis)
      indices = lr.take_along_axis(indices, ranks, axis)
    end
    return values, indices
  end

  function lr.sort_complex(input)
    local values=lr.sort(lr.asanyarray(input))
    local dtype=lr.dtype(values.dtype)
    if dtype.kind=='c' then return values end
    if dtype.char=='g' then return lr.astype(values,'complex256') end
    if dtype.char:match('^[bhBH]$') then return lr.astype(values,'complex64') end
    return lr.astype(values,'complex128')
  end
end
