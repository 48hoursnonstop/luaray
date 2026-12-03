return function(lr)
  local options = {fmt=true, delimiter=true, newline=true, header=true, footer=true, comments=true}

  local function settings(input)
    if input == nil then input = {} end
    if type(input) ~= "table" then error("savetxt options must be a table", 3) end
    for key, value in pairs(input) do
      if not options[key] then error("unsupported savetxt option", 3) end
      if key ~= "fmt" and type(value) ~= "string" then
        error(key.." must be a string", 3)
      end
    end
    return {
      fmt=input.fmt == nil and "%.18e" or input.fmt, delimiter=input.delimiter or " ",
      newline=input.newline or "\n", header=input.header or "", footer=input.footer or "",
      comments=input.comments or "# "
    }
  end

  local function compile(pattern)
    local fields, count, start = {}, 0, 1
    while true do
      local at = pattern:find("%", start, true)
      if not at then
        fields[#fields + 1] = pattern:sub(start)
        return fields, count
      end
      fields[#fields + 1] = pattern:sub(start, at - 1)
      if pattern:sub(at + 1, at + 1) == "%" then
        fields[#fields + 1] = "%"
        start = at + 2
      else
        local flags, width, precision, code, after = pattern:match(
          "^%%([ %+%-#0]*)(%d*)(%.?%d*)([diuoxXeEfFgGs])()", at)
        if not code or (precision ~= "" and precision:sub(1, 1) ~= ".") then
          error("invalid savetxt format at byte "..at, 3)
        end
        fields[#fields + 1] = {
          flags=flags, width=tonumber(width) or 0,
          precision=precision ~= "" and (tonumber(precision:sub(2)) or 0) or nil,
          code=code, pattern=pattern:sub(at, after - 1)
        }
        count = count + 1
        start = after
      end
    end
  end

  local function row_format(config, columns, complex)
    local delimiter = config.delimiter:gsub("%%", "%%%%")
    local fmt = config.fmt
    local pattern
    if type(fmt) == "table" then
      if rawlen(fmt) ~= columns then error("fmt must contain one format per column", 3) end
      for i = 1, columns do
        if type(rawget(fmt, i)) ~= "string" then error("column formats must be strings", 3) end
      end
      pattern = table.concat(fmt, delimiter)
    elseif type(fmt) == "string" then
      local _, count = compile(fmt)
      if count == 1 then
        if complex then fmt = " ("..fmt.."+"..fmt.."j)" end
        pattern = string.rep(fmt, columns, delimiter)
      else
        pattern = fmt
      end
    else
      error("fmt must be a string or a sequence of formats", 3)
    end
    local fields, count = compile(pattern)
    if count ~= columns * (complex and 2 or 1) then
      error("format count must match the number of values in a row", 3)
    end
    return fields
  end

  local function pad(format, prefix, digits, length, numeric)
    local gap = math.max(format.width - #prefix - length, 0)
    if format.flags:find("-", 1, true) then
      return prefix..digits..string.rep(" ", gap)
    end
    if numeric and format.flags:find("0", 1, true) then
      return prefix..string.rep("0", gap)..digits
    end
    return string.rep(" ", gap)..prefix..digits
  end

  local function integer_text(format, value, unsigned)
    local bits, magnitude
    local base = format.code
    if base == "d" or base == "i" then base = "u" end
    if unsigned then
      bits = unsigned
    elseif type(value) == "boolean" and base == "u" then
      bits = value and 1 or 0
    elseif math.type(value) == "integer" then
      bits = value
    elseif type(value) == "number" and base == "u" and math.abs(value) < math.huge then
      magnitude = math.modf(value)
    end
    if not bits and not magnitude then error("integer format requires a valid numeric value", 3) end
    local negative = not unsigned and (magnitude or bits) < 0
    local digits
    if magnitude then
      digits = string.format("%.0f", math.abs(magnitude))
    else
      digits = string.format("%"..base, negative and -bits or bits)
    end
    if format.precision and format.precision > #digits then
      digits = string.rep("0", format.precision - #digits)..digits
    end
    local sign = negative and "-" or format.flags:find("+", 1, true) and "+" or
        format.flags:find(" ", 1, true) and " " or ""
    if format.flags:find("#", 1, true) then
      if base == "o" then sign = sign.."0o"
      elseif base == "x" then sign = sign.."0x"
      elseif base == "X" then sign = sign.."0X" end
    end
    return pad(format, sign, digits, #digits, true)
  end

  local function field_text(format, value, unsigned)
    if format.code == "s" then
      local content
      if unsigned then
        content = string.format("%u", unsigned)
      elseif type(value) == "boolean" then
        content = value and "True" or "False"
      elseif type(value) == "number" and value ~= value then
        content = "nan"
      elseif type(value) == "userdata" and value.dtype then
        content = value:astype("U"):item()
      else
        content = tostring(value)
      end
      local length = utf8.len(content) or #content
      if format.precision and format.precision < length then
        local stop = utf8.offset(content, format.precision + 1)
        content = content:sub(1, (stop or format.precision + 1) - 1)
        length = format.precision
      end
      return pad(format, "", content, length, false)
    elseif format.code:match("[diuoxX]") then
      return integer_text(format, value, unsigned)
    end
    if type(value) == "userdata" and value.dtype then value = value:astype("float64"):item() end
    if type(value) == "boolean" then value = value and 1 or 0 end
    if type(value) ~= "number" then error("floating format requires a numeric value", 3) end
    if value ~= value then value = math.abs(value) end
    return string.format(format.pattern, value)
  end

  local function text_note(file, note, config)
    if note == "" then return end
    local expanded = note:gsub("\n", function() return "\n"..config.comments end)
    assert(file:write(config.comments, expanded, config.newline))
  end

  local function write_table(file, array, fields, config, complex)
    text_note(file, config.header, config)
    local width = array.ndim == 1 and 1 or array.shape[2]
    local arguments, chunks = {}, {}
    local uint64 = array.dtype == "uint64"
    for row = 1, array.shape[1] do
      local raw
      if uint64 then
        local view
        if array.ndim == 1 then view = array:get(lr.slice(row, row + 1))
        else view = array:get(row, lr.slice()) end
        raw = view:tobytes()
      end
      for column = 1, width do
        local value
        if array.ndim == 1 then value = array:get(row)
        else value = array:get(row, column) end
        if complex then
          arguments[2*column - 1], arguments[2*column] = value.real, value.imag
        else
          arguments[column] = value
        end
      end
      local index = 0
      for j, field in ipairs(fields) do
        if type(field) == "string" then
          chunks[j] = field
        else
          index = index + 1
          local unsigned = raw and string.unpack("I8", raw, (index - 1)*8 + 1)
          chunks[j] = field_text(field, arguments[index], unsigned)
        end
      end
      local line = table.concat(chunks)
      if complex then line = line:gsub("%+%-", "-") end
      assert(file:write(line, config.newline))
    end
    text_note(file, config.footer, config)
  end

  function lr.savetxt(destination, input, input_options)
    local config = settings(input_options)
    local array = lr.asanyarray(input)
    if array.ndim < 1 or array.ndim > 2 then error("savetxt requires a 1D or 2D array", 2) end
    local kind = lr.dtype(array.dtype).kind
    local complex = kind == "c"
    local columns = array.ndim == 1 and 1 or array.shape[2]
    local fields = row_format(config, columns, complex)
    if type(destination) == "string" then
      local staged <close> = assert(io.tmpfile())
      write_table(staged, array, fields, config, complex)
      assert(staged:seek("set"))
      local file <close> = assert(io.open(destination, "wb"))
      while true do
        local bytes = staged:read(65536)
        if not bytes then break end
        assert(file:write(bytes))
      end
      assert(file:flush())
    elseif io.type(destination) == "file" then
      write_table(destination, array, fields, config, complex)
    else
      error("savetxt requires a path or open file", 2)
    end
  end
end
