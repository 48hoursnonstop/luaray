local text_input = require("luaray.text_input")

return function(lr)
  local missing_options = {
    dtype=true, comments=true, delimiter=true, skip_header=true, skip_footer=true, max_rows=true,
    usecols=true, ndmin=true, unpack=true, missing_values=true, filling_values=true,
    loose=true, invalid_raise=true, autostrip=true
  }

  local function is_space(char)
    return char == 0x20 or (char >= 9 and char <= 13) or
        (char >= 0x1c and char <= 0x1f) or char == 0x85 or char == 0xa0 or char == 0x1680 or
        (char >= 0x2000 and char <= 0x200a) or char == 0x2028 or char == 0x2029 or
        char == 0x202f or char == 0x205f or char == 0x3000
  end

  local function split_whitespace(line)
    local fields, first = {}, nil
    for position, char in utf8.codes(line) do
      if is_space(char) then
        if first then fields[#fields + 1] = line:sub(first, position - 1) end
        first = nil
      elseif not first then
        first = position
      end
    end
    if first then fields[#fields + 1] = line:sub(first) end
    if #fields > 0 then return fields end
  end

  local function strip_field(token)
    if not token:find("[\128-\255]") then
      return token:match("^[%s\28-\31]*(.-)[%s\28-\31]*$")
    end
    local first, last
    for position, char in utf8.codes(token) do
      if not is_space(char) then
        first = first or position
        last = position
      end
    end
    if first == nil then return "" end
    return token:sub(first, (utf8.offset(token, 2, last) or #token + 1) - 1)
  end

  local function text_float(token, untrimmed)
    if not untrimmed then token = strip_field(token) end
    token = token:lower()
    local literal = token:gsub("^[+-]", "")
    local negative = token:sub(1, 1) == "-"
    if literal == "nan" then
      local nan = math.abs(0 / 0)
      return negative and -nan or nan
    end
    if literal == "inf" or literal == "infinity" then
      return negative and -math.huge or math.huge
    end
    if literal:find("[^%d.e_+-]") then return nil end
    local value = tonumber((token:gsub("(%d)_(%f[%d])", "%1")))
    if value == 0 and negative then return -0.0 end
    return value
  end

  local function text_complex(token)
    token = strip_field(token):lower()
    if token:sub(1, 1) == "(" and token:sub(-1) == ")" then
      token = strip_field(token:sub(2, -2))
    end
    if token:sub(-1) ~= "j" then
      local real = text_float(token, true)
      if real ~= nil then return lr.complex(real, 0) end
      return nil
    end

    local parts = token:sub(1, -2)
    local separator = parts:find("[+-]", 2)
    while separator and parts:sub(separator - 1, separator - 1) == "e" do
      separator = parts:find("[+-]", separator + 1)
    end
    local real, imaginary = 0, parts
    if separator then
      real = text_float(parts:sub(1, separator - 1), true)
      imaginary = parts:sub(separator)
    end
    if imaginary == "+" or imaginary == "" then
      imaginary = 1
    elseif imaginary == "-" then
      imaginary = -1
    else
      imaginary = text_float(imaginary, true)
    end
    if real ~= nil and imaginary ~= nil then return lr.complex(real, imaginary) end
  end

  local function text_integer(token, wide)
    if wide then
      token = strip_field(token):gsub("(%d)_(%f[%d])", "%1")
      return token:match("^[+-]?%d+$")
    end
    local number = text_float(token)
    if number == nil or number ~= number then return nil end
    if math.abs(number) == math.huge then error("integer field is infinite", 3) end
    local integer = math.modf(number)
    return string.format("%.0f", integer)
  end

  local function text_boolean(token)
    local name = token:lower()
    if name == "true" then return true end
    if name == "false" then return false end
  end

  local function integer_field(token, minimum, maximum)
    if token:match("^%-0+$") then token = "0" end
    return text_input.check_decimal(token, minimum, maximum)
  end

  local function field_operations(dtype)
    if dtype.kind == "f" then
      return text_float, function(fill)
        if fill == nil then return math.abs(0 / 0) end
        return fill
      end
    end
    if dtype.kind == "b" then
      return text_boolean, function(fill)
        return fill ~= nil and fill ~= false and fill ~= 0
      end
    end
    if dtype.kind == "c" then
      return text_complex, function(fill)
        if fill == nil then return lr.complex(math.abs(0 / 0), 0) end
        if type(fill) == "string" then
          local value = text_complex(fill)
          if value == nil then error("invalid complex filling value", 3) end
          return value
        end
        return fill
      end
    end
    if dtype.kind == "S" then
      return function(token)
        return text_input.byte_string(token, 0, true)
      end, function(fill)
        if fill == nil then return "???" end
        local value = tostring(fill)
        if value:find("[\128-\255]") then error("byte string fill must be ASCII", 3) end
        return value
      end
    end
    if dtype.kind == "U" then
      return function(token) return token end
    end
    local min = dtype.kind == "i" and text_input.signed_min[dtype.itemsize] or nil
    local max = (dtype.kind == "i" and text_input.signed_max or text_input.unsigned_max)[dtype.itemsize]
    return function(token)
      local value = text_integer(token, dtype.itemsize == 8)
      if value ~= nil then return integer_field(value, min, max) end
    end, function(fill)
      if fill == nil then fill = -1 end
      if type(fill) == "number" then
        if fill ~= fill or math.abs(fill) == math.huge then
          error("integer filling value must be finite", 3)
        end
        fill = math.modf(fill)
        fill = math.type(fill) == "integer" and tostring(fill) or string.format("%.0f", fill)
      end
      return integer_field(fill, min, max)
    end
  end

  local function missing_settings(input)
    if input == nil then input = {} end
    if type(input) ~= "table" then error("genfromtxt options must be a table", 3) end
    for key in pairs(input) do
      if not missing_options[key] then error("unsupported genfromtxt option " .. tostring(key), 3) end
    end
    local dtype = lr.dtype(input.dtype)
    local strings = dtype.kind == "S" or dtype.kind == "U"
    local supported = strings or dtype.kind == "c" and dtype.itemsize <= 16 or
        dtype.kind:match("^[biuf]$") and dtype.itemsize <= 8
    if not supported then
      error("genfromtxt requires a supported boolean, numeric or string dtype", 3)
    end
    local delimiter, widths = input.delimiter, nil
    if type(delimiter) == "number" then
      local width = text_input.nonnegative(delimiter, 0, "delimiter width")
      if width > 0 then widths = width end
      delimiter = nil
    elseif type(delimiter) == "table" then
      widths = {}
      for i, width in ipairs(text_input.sequence(delimiter, "delimiter widths")) do
        widths[i] = text_input.nonnegative(width, 0, "field width")
      end
      delimiter = nil
    end
    if delimiter ~= nil and (type(delimiter) ~= "string" or delimiter:find("[\r\n]")) then
      error("delimiter must be a string without newlines or fixed field widths", 3)
    end
    if delimiter == "" then delimiter = nil end
    local comments = input.comments
    if comments == nil then comments = "#" end
    if comments ~= false and (type(comments) ~= "string" or comments == "") then
      error("genfromtxt comments must be one nonempty marker or false", 3)
    end
    local selected = text_input.columns_option(input.usecols)
    if selected and #selected == 0 then selected = nil end
    local max_rows = text_input.nonnegative(input.max_rows, math.maxinteger, "max_rows")
    local skip_footer = text_input.nonnegative(input.skip_footer, 0, "skip_footer")
    if skip_footer > 0 and input.max_rows ~= nil then
      error("skip_footer cannot be combined with max_rows", 3)
    end
    local ndmin = text_input.nonnegative(input.ndmin, 0, "ndmin")
    if max_rows == 0 then error("max_rows must be at least one", 3) end
    if ndmin > 2 then error("ndmin must be at most two", 3) end
    for _, name in ipairs({"unpack", "loose", "invalid_raise", "autostrip"}) do
      if input[name] ~= nil and type(input[name]) ~= "boolean" then
        error(name .. " must be boolean", 3)
      end
    end
    local missing = input.missing_values
    local common_missing = {[""]=true}
    if type(missing) == "string" then
      for marker in (missing .. ","):gmatch("(.-),") do common_missing[marker] = true end
      missing = nil
    elseif missing ~= nil then
      for _, marker in ipairs(text_input.sequence(missing, "missing_values")) do
        if type(marker) ~= "string" then error("missing_values entries must be strings", 3) end
      end
    end
    local fills = input.filling_values
    local function check_fill(value)
      if type(value) == "number" then return end
      if strings and type(value) == "string" then return end
      if dtype.kind == "b" and type(value) == "boolean" then return end
      if dtype.kind == "c" then
        if type(value) == "string" or (lr.isscalar(value) and lr.iscomplexobj(value)) then return end
      end
      if (dtype.kind == "i" or dtype.kind == "u") and type(value) == "string" then return end
      error("filling value must match the requested dtype", 3)
    end
    if type(fills) == "table" then
      for _, value in ipairs(text_input.sequence(fills, "filling_values")) do check_fill(value) end
    elseif fills ~= nil then
      check_fill(fills)
    end
    return {
      dtype=dtype, delimiter=delimiter, widths=widths, comments=comments and {comments} or {},
      selected=selected, ndmin=ndmin, skip=text_input.nonnegative(input.skip_header, 0, "skip_header"),
      unpack=input.unpack, max=max_rows, skip_footer=skip_footer, strip_line=true, loose=input.loose ~= false,
      invalid_raise=input.invalid_raise ~= false, missing=missing, common_missing=common_missing,
      autostrip=input.autostrip, split_whitespace=split_whitespace,
      fills=fills
    }
  end

  local function project(fields, projection, selected)
    if not selected then
      if #fields == #projection then return fields end
      return nil
    end
    local result = {}
    for i, index in ipairs(projection) do
      -- Negative columns are normalized against the first row, then
      -- any remaining negative offsets index each individual row.
      if index <= 0 then index = #fields + index end
      if fields[index] == nil then return nil end
      result[i] = fields[index]
    end
    return result
  end

  local function load_missing(lines, config)
    local rows, values, line_number = 0, {}, 0
    local projection, first_line
    local parse, cast_fill = field_operations(config.dtype)

    local function append(fields, number)
      for i, token in ipairs(fields) do
        if config.autostrip then token = strip_field(token) end
        local value = parse(token)
        if value == nil then
          local marker = strip_field(token)
          if not config.loose and not (config.common_missing[marker] or
              (config.missing and marker == config.missing[i])) then
            error("cannot convert field on input line " .. number, 3)
          end
          local fills = config.fills
          if type(fills) == "table" then fills = fills[i] end
          value = cast_fill(fills)
        end
        values[#values + 1] = value
      end
      rows = rows + 1
    end

    local function invalid_row(number)
      local message = "unexpected column count on input line " .. number
      if config.invalid_raise then error(message, 3) end
      warn(message)
    end

    local footer = config.skip_footer
    local pending, cursor, invalid = {}, 1, {}
    while rows < config.max do
      local line = lines()
      if line == nil then break end
      if type(line) ~= "string" then error("genfromtxt requires text lines", 3) end
      line_number = line_number + 1
      local fields = line_number > config.skip and text_input.read_fields(line, config)
      if fields then
        if not projection then
          first_line = line_number
          projection = {}
          local columns = config.selected and #config.selected or #fields
          for i = 1, columns do
            local index = config.selected and config.selected[i] or i
            if index < 0 then index = #fields + index + 1 end
            projection[i] = index
          end
        end
        fields = project(fields, projection, config.selected)
        if not fields then
          if footer == 0 then invalid_row(line_number)
          else invalid[#invalid + 1] = line_number end
        elseif footer == 0 then
          append(fields, line_number)
        elseif #pending < footer then
          pending[#pending + 1] = {fields, line_number}
        else
          append(table.unpack(pending[cursor]))
          pending[cursor] = {fields, line_number}
          cursor = cursor % footer + 1
        end
      end
    end

    -- NumPy counts parsed records for the cutoff, but uses physical
    -- line offsets from the first data row to classify malformed rows.
    local cutoff = rows + #pending + #invalid - footer
    for _, number in ipairs(invalid) do
      if number - first_line + 1 > cutoff then
        footer = footer - 1
      else
        invalid_row(number)
      end
    end
    for _ = 1, #pending - math.max(footer, 0) do
      append(table.unpack(pending[cursor]))
      cursor = cursor % #pending + 1
    end
    local columns = projection and #projection or 1
    local dtype = config.dtype
    local kind = dtype.kind
    local result
    if #values > 0 and (kind == "i" or kind == "u") then
      result = lr.fromstring(table.concat(values, " "), {dtype=dtype, sep=" "})
    else
      if #values == 0 and (kind == "S" or kind == "U") and dtype.itemsize == 0 then
        dtype = lr.dtype(kind .. "1")
      end
      result = lr.array(values, dtype)
    end
    if rows == 0 then
      if config.ndmin == 2 then result = result:reshape({0, 1}) end
    elseif config.ndmin == 2 or (rows > 1 and columns > 1) then
      result = result:reshape({rows, columns})
    elseif rows == 1 and columns == 1 and config.ndmin == 0 then
      result = result:reshape({})
    end
    if config.unpack and result.ndim == 2 then result = result:transpose() end
    return result
  end

  function lr.genfromtxt(source, input_options)
    return text_input.read_text(source, load_missing, missing_settings(input_options), "genfromtxt")
  end
end
