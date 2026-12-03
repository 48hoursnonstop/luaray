local dtype_kinds = {
  bool = "bool",
  int8 = "signed integer", int16 = "signed integer",
  int32 = "signed integer", int64 = "signed integer",
  uint8 = "unsigned integer", uint16 = "unsigned integer",
  uint32 = "unsigned integer", uint64 = "unsigned integer",
  float32 = "real floating", float64 = "real floating",
  complex64 = "complex floating", complex128 = "complex floating",
}

local kinds = {
  bool = true, ["signed integer"] = true, ["unsigned integer"] = true,
  integral = true, ["real floating"] = true, ["complex floating"] = true,
  numeric = true,
}

local function read_options(options, with_kind)
  if options == nil then return nil end
  if type(options) ~= "table" then error("inspection options must be a table", 3) end
  for name, value in pairs(options) do
    if name == "device" then
      if value ~= "cpu" then error("the inspection device must be 'cpu'", 3) end
    elseif not (with_kind and name == "kind") then
      error("unknown inspection option " .. tostring(name), 3)
    end
  end
  return options.kind
end

local function matches(kind, group)
  return kind == group or kind == "numeric" and group ~= "bool"
      or kind == "integral" and (group == "signed integer" or group == "unsigned integer")
end

return function(lr)
  local methods = {}

  function methods:capabilities()
    return {["boolean indexing"] = true, ["data-dependent shapes"] = true,
            ["max dimensions"] = lr._max_dimensions}
  end

  function methods:default_device()
    return "cpu"
  end

  function methods:devices()
    return {"cpu"}
  end

  function methods:default_dtypes(options)
    read_options(options, false)
    return {["real floating"] = lr.dtype("float64"), ["complex floating"] = lr.dtype("complex128"),
            integral = lr.dtype("intp"), indexing = lr.dtype("intp")}
  end

  function methods:dtypes(options)
    local kind = read_options(options, true)
    local result = {}
    if kind == nil then
      for name in pairs(dtype_kinds) do result[name] = lr.dtype(name) end
      return result
    end
    local filters = type(kind) == "table" and kind or {kind}
    local count = #filters
    for index in pairs(filters) do
      if math.type(index) ~= "integer" or index < 1 or index > count then
        error("dtype kinds must be an ordered list", 2)
      end
    end
    for i = 1, count do
      local filter = filters[i]
      if not kinds[filter] then error("unsupported dtype kind " .. tostring(filter), 2) end
      for name, group in pairs(dtype_kinds) do
        if matches(filter, group) then result[name] = lr.dtype(name) end
      end
    end
    return result
  end

  lr.__array_namespace_info__ = function()
    return setmetatable({}, {__index = methods})
  end
end
