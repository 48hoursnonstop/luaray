local defaults = {
  edgeitems = 3, threshold = 1000, linewidth = 75, sign = "-",
}

local keys = {
  all = true, bool = true, int = true, int_kind = true,
  float = true, longfloat = true, float_kind = true,
  complexfloat = true, longcomplexfloat = true, complex_kind = true,
  numpystr = true, str_kind = true, datetime = true, timedelta = true,
}

local function copy(source)
  local result = {}
  for key, value in pairs(source) do result[key] = value end
  return result
end

local function read_options(input, base, rendering)
  if input == nil then return copy(base) end
  if type(input) ~= "table" then error("print options must be a table", 3) end
  local options = copy(base)
  if rendering then
    if input.linewidth ~= nil and input.max_line_width ~= nil then
      error("specify only one of linewidth and max_line_width", 3)
    end
  end
  for key, value in pairs(input) do
    local name = rendering and key == "max_line_width" and "linewidth" or key
    if name == "edgeitems" or name == "threshold" or name == "linewidth" then
      local unlimited = name == "threshold" and value == math.huge
      if not unlimited and (math.type(value) ~= "integer" or value < 0) then
        error(name .. " must be a nonnegative integer", 3)
      end
    elseif name == "sign" then
      if value ~= "-" and value ~= "+" and value ~= " " then
        error("sign must be '-', '+', or a space", 3)
      end
    elseif name == "formatter" then
      if value ~= false then
        if type(value) ~= "table" then error("formatter must be a table or false", 3) end
        value = copy(value)
        for kind, callback in pairs(value) do
          if not keys[kind] or type(callback) ~= "function" then
            error("formatter requires supported type names and function values", 3)
          end
        end
      end
    elseif rendering and (name == "separator" or name == "prefix" or name == "suffix") then
      if type(value) ~= "string" then error(name .. " must be a string", 3) end
    else
      error("unknown print option " .. tostring(key), 3)
    end
    options[name] = value
  end
  return options
end

local function text_width(text)
  return utf8.len(text) or #text
end

local function rstrip(text)
  return (text:gsub("%s+$", ""))
end

local function extend(lines, line, word, limit, indent)
  local split = {}
  if word:find("[\r\n]") then
    local normalized = word:gsub("\r\n", "\n"):gsub("\r", "\n")
    for part in (normalized .. "\n"):gmatch("(.-)\n") do
      split[#split + 1] = part
    end
    if normalized:sub(-1) == "\n" then split[#split] = nil end
  end
  local width = text_width(word)
  if #split > 0 then
    width = 0
    for _, part in ipairs(split) do width = math.max(width, text_width(part)) end
  end
  local line_width = text_width(line)
  if line_width > #indent and line_width + width > limit then
    lines[#lines + 1] = rstrip(line)
    line, line_width = indent, #indent
  end
  if #split == 0 then return line .. word end
  local hanging = (" "):rep(line_width)
  line = line .. split[1]
  for i = 2, #split do
    lines[#lines + 1] = rstrip(line)
    line = hanging .. split[i]
  end
  return line .. (" "):rep(width - text_width(split[#split]))
end

local function axis_limits(shape, edge, summarize)
  local axes = {}
  for axis, length in ipairs(shape) do
    if summarize and length - edge > edge then
      axes[axis] = {length = length, head = edge, tail = math.max(edge, 1), gap = true}
    else
      axes[axis] = {length = length, head = 0, tail = length}
    end
  end
  return axes
end

local function walk(axes, axis, visitor, include_omitted)
  local span = axes[axis]
  if include_omitted then
    for i = 1, span.length do visitor(i) end
    return
  end
  for i = 1, span.head do visitor(i) end
  if span.gap then visitor(false) end
  for i = span.length - span.tail + 1, span.length do visitor(i) end
end

local function layout(axes, index, format, options)
  local sep = options.separator or " "
  local row_sep = rstrip(sep)
  local function print_axis(axis, indent, width)
    if axis > #axes then return format(index) end
    local lines = {}
    if axis == #axes then
      local line = indent
      local col_limit = width - math.max(1, text_width(row_sep))
      local pending
      walk(axes, axis, function(i)
        if pending then
          line = extend(lines, line, pending, col_limit, indent) .. sep
        end
        index[axis] = i
        pending = i and format(index) or "..."
      end)
      line = extend(lines, line, pending, col_limit, indent)
      lines[#lines + 1] = line
      return "[" .. table.concat(lines, "\n"):sub(#indent + 1) .. "]"
    end
    walk(axes, axis, function(i)
      index[axis] = i
      lines[#lines + 1] = indent .. (i and print_axis(axis + 1, indent .. " ", width - 1) or "...")
    end)
    local separator = row_sep .. ("\n"):rep(#axes - axis)
    return "[" .. table.concat(lines, separator):sub(#indent + 1) .. "]"
  end
  local indent = (" "):rep(1 + text_width(options.prefix or ""))
  return print_axis(1, indent, options.linewidth - text_width(options.suffix or ""))
end

local special_escapes = { [9] = "\\t", [10] = "\\n", [13] = "\\r" }

local function string_repr(value, bytes)
  local quote = value:find("'", 1, true) and not value:find('"', 1, true) and '"' or "'"
  local parts = {bytes and "b" or "", quote}
  local function add(code, char)
    local escaped = special_escapes[code]
    if char == quote or char == "\\" then escaped = "\\" .. char
    elseif code < 32 or code == 127 or (bytes and code >= 128)
        or (code >= 128 and code <= 160) or code == 173 then
      escaped = escaped or ("\\x%02x"):format(code)
    elseif code >= 0x2000 and code <= 0x200F or code >= 0x2028 and code <= 0x202F
        or code >= 0x2060 and code <= 0x206F or code == 0x3000 or code == 0xFEFF then
      escaped = ("\\u%04x"):format(code)
    end
    parts[#parts + 1] = escaped or char
  end
  if bytes then
    for pos = 1, #value do add(value:byte(pos), value:sub(pos, pos)) end
  else
    for _, code in utf8.codes(value) do add(code, utf8.char(code)) end
  end
  parts[#parts + 1] = quote
  return table.concat(parts)
end

local groups = {
  b = {"bool"}, i = {"int", "int_kind"}, u = {"int", "int_kind"},
  S = {"numpystr", "str_kind"}, U = {"numpystr", "str_kind"},
  f = {"float", "float_kind"}, c = {"complexfloat", "complex_kind"},
  M = {"datetime"}, m = {"timedelta"},
}

local function formatter(lr, array, options, axes, index)
  local dtype = lr.dtype(array.dtype)
  local kind = dtype.kind
  local function at_index()
    return array:get(table.unpack(index, 1, #axes))
  end
  local function view()
    if #axes == 0 then return array end
    index[#axes + 1] = lr.ellipsis
    return array:get(table.unpack(index, 1, #axes + 1))
  end
  local group = groups[kind]
  if not group then error("unsupported print dtype " .. dtype.name, 3) end
  local custom = options.formatter
  if custom then
    local specific = dtype.char == "g" and "longfloat"
                     or dtype.char == "G" and "longcomplexfloat" or group[1]
    local callback = custom[specific] or custom[group[2]] or custom.all
    if callback then
      return function()
        local text = callback(at_index())
        if type(text) ~= "string" then error("formatter must return a string", 3) end
        return text
      end
    end
  end
  if kind == "b" then
    local yes = #axes == 0 and "True" or " True"
    return function() return at_index() and yes or "False" end
  end
  if kind == "U" or kind == "S" then
    return function() return string_repr(at_index(), kind == "S") end
  end
  local raw
  if kind == "i" or kind == "u" then
    if kind == "u" and dtype.itemsize == 8 then
      raw = function() return view():astype("U"):item() end
    else
      raw = function() return tostring(at_index()) end
    end
  elseif kind == "M" or kind == "m" then
    raw = function()
      local scalar = at_index()
      if scalar.isnat then return "'NaT'" end
      return kind == "M" and string_repr(tostring(scalar), false) or tostring(scalar.value)
    end
  else
    error("this dtype requires an explicit formatter", 3)
  end
  local width, negative = 0, false
  local function scan(axis)
    if axis > #axes then
      local word = raw()
      local minus = word:sub(1, 1) == "-"
      local plus = options.sign == "+" and (kind == "i" or kind == "u")
      width = math.max(width, text_width(word) + (plus and not minus and 1 or 0))
      negative = negative or minus
      return
    end
    walk(axes, axis, function(i)
      if i then index[axis] = i; scan(axis + 1) end
    end, options.edgeitems == 0)
  end
  scan(1)
  local leading_space = options.sign == " " and not negative and (kind == "i" or kind == "u")
  if leading_space then width = width + 1 end
  return function()
    local word = raw()
    if (kind == "i" or kind == "u") and word:sub(1, 1) ~= "-" then
      if options.sign == "+" then word = "+" .. word end
    end
    return (" "):rep(width - text_width(word)) .. word
  end
end

return function(lr)
  local contexts = setmetatable({}, {__mode = "k"})
  local function current()
    return contexts[coroutine.running()] or defaults
  end
  local function snapshot(options)
    local result = copy(options)
    if result.formatter then result.formatter = copy(result.formatter) end
    return result
  end
  lr.get_printoptions = function()
    return snapshot(current())
  end
  lr.set_printoptions = function(options)
    local updated = read_options(options, current(), false)
    if options == nil or options.formatter == nil then updated.formatter = nil end
    contexts[coroutine.running()] = updated
  end
  lr.printoptions = function(options, callback, ...)
    if type(callback) ~= "function" then error("printoptions requires a callback", 2) end
    local thread = coroutine.running()
    local before = contexts[thread]
    lr.set_printoptions(options)
    local result = table.pack(pcall(callback, ...))
    contexts[thread] = before
    if not result[1] then error(result[2], 0) end
    return table.unpack(result, 2, result.n)
  end
  lr.array2string = function(array, options)
    if type(array) ~= "userdata" or type(array.ndim) ~= "number" then
      error("array2string requires an ndarray", 2)
    end
    options = read_options(options, current(), true)
    if array.size == 0 then return "[]" end
    local axes = axis_limits(array.shape, options.edgeitems, array.size > options.threshold)
    local index = {}
    local format = formatter(lr, array, options, axes, index)
    return layout(axes, index, format, options)
  end
end
