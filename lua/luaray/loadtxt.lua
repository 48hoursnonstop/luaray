return function(lr)
  local signed_min = {[1]="128",[2]="32768",[4]="2147483648",[8]="9223372036854775808"}
  local signed_max = {[1]="127",[2]="32767",[4]="2147483647",[8]="9223372036854775807"}
  local unsigned_max = {[1]="255",[2]="65535",[4]="4294967295",[8]="18446744073709551615"}
  local options = {
    dtype=true, comments=true, delimiter=true, skiprows=true, max_rows=true,
    usecols=true, ndmin=true, unpack=true, quotechar=true, converters=true
  }

  local function sequence(value, name)
    if type(value) ~= "table" then error(name.." must be a sequence", 3) end
    local count = rawlen(value)
    for key in next, value do
      if math.type(key) ~= "integer" or key < 1 or key > count then
        error(name.." must be a dense sequence", 3)
      end
    end
    for i = 1, count do
      if rawget(value, i) == nil then error(name.." must be a dense sequence", 3) end
    end
    return value
  end

  local function nonnegative(value, fallback, label)
    if value == nil then return fallback end
    if math.type(value) ~= "integer" or value < 0 then
      error(label.." must be a nonnegative integer", 3)
    end
    return value
  end

  local function character(value, label)
    if value ~= nil and (type(value) ~= "string" or utf8.len(value) ~= 1 or
        value == "\n" or value == "\r" or value == "\0") then
      error(label.." must be one non-newline character", 3)
    end
    return value
  end

  local function columns_option(selected)
    if math.type(selected) == "integer" then selected = {selected} end
    if selected ~= nil then
      for _, axis in ipairs(sequence(selected, "usecols")) do
        if math.type(axis) ~= "integer" or axis == 0 then
          error("columns must be nonzero integers", 3)
        end
      end
    end
    return selected
  end

  local function settings(input)
    if input == nil then input = {} end
    if type(input) ~= "table" then error("loadtxt options must be a table", 3) end
    for key in pairs(input) do
      if not options[key] then error("unsupported loadtxt option", 3) end
    end
    local dtype = lr.dtype(input.dtype)
    if not dtype.kind:match("^[biufcSUMm]$") then error("unsupported loadtxt dtype", 3) end
    local delimiter = character(input.delimiter, "delimiter")
    local quote = character(input.quotechar, "quotechar")
    local comments = input.comments
    if comments == nil then comments = "#" end
    if comments == false then comments = {} end
    if type(comments) == "string" then comments = {comments} end
    for _, marker in ipairs(sequence(comments, "comments")) do
      if type(marker) ~= "string" or #marker == 0 then
        error("comment markers must be nonempty strings", 3)
      end
      if marker == delimiter then error("delimiter and comment marker must differ", 3) end
      if marker == quote then error("quote and comment marker must differ", 3) end
    end
    if quote and (quote == delimiter or #comments > 1 or
        (#comments == 1 and utf8.len(comments[1]) ~= 1)) then
      error("quoted fields require distinct single-character delimiters and comments", 3)
    end
    local selected = columns_option(input.usecols)
    local ndmin = nonnegative(input.ndmin, 0, "ndmin")
    if ndmin > 2 then error("ndmin must be at most two", 3) end
    if input.unpack ~= nil and type(input.unpack) ~= "boolean" then
      error("unpack must be boolean", 3)
    end
    local converters = input.converters
    if converters ~= nil and type(converters) ~= "function" and type(converters) ~= "table" then
      error("converters must be a function or a table keyed by column", 3)
    end
    return {
      dtype=dtype, delimiter=delimiter, comments=comments, quote=quote, selected=selected, ndmin=ndmin,
      converters=converters,
      unpack=input.unpack, skip=nonnegative(input.skiprows, 0, "skiprows"),
      max=nonnegative(input.max_rows, math.maxinteger, "max_rows")
    }
  end

  local function strip_line_end(line)
    local stop = line:find("\r?\n$") or line:find("\r$")
    if stop then return line:sub(1, stop - 1), line:sub(stop) end
    return line, ""
  end

  local function read_fields(line, config)
    line = strip_line_end(line)
    local stop = #line + 1
    for _, marker in ipairs(config.comments) do
      local at = line:find(marker, 1, true)
      if at and at < stop then stop = at end
    end
    line = line:sub(1, stop - 1)
    if line:find("[\r\n]") then error("unquoted newline inside an input line", 3) end
    if config.strip_line then line = line:match("^ *(.-) *$") end
    if line == "" or (not config.delimiter and line:match("^%s*$")) then return nil end
    local fields = {}
    if config.delimiter == nil then
      for field in line:gmatch("%S+") do fields[#fields + 1] = field end
    else
      local start = 1
      while true do
        local first, last = line:find(config.delimiter, start, true)
        local field = line:sub(start, first and first - 1 or #line)
        fields[#fields + 1] = field
        if not first then break end
        start = last + 1
      end
    end
    return fields
  end

  local function quoted_prefix(line, ending, start, quote, read_line)
    local segments = {}
    local width = #quote
    while true do
      local at, after = line:find(quote, start, true)
      if not at then
        segments[#segments + 1] = line:sub(start)..ending
        local next_line = read_line()
        if not next_line then return table.concat(segments), "", 1 end
        line, ending = strip_line_end(next_line)
        start = 1
      else
        segments[#segments + 1] = line:sub(start, at - 1)
        start = after + 1
        if line:sub(start, start + width - 1) ~= quote then
          return table.concat(segments), line, start, ending
        end
        segments[#segments + 1] = quote
        start = start + width
      end
    end
  end

  local function read_quoted_fields(line, config, read_line)
    local ending
    line, ending = strip_line_end(line)
    local fields, start = {}, 1
    local quote, delimiter, comment = config.quote, config.delimiter, config.comments[1]
    while true do
      if not delimiter then
        local spaces = line:match("^[ \t\v\f]*", start)
        start = start + #spaces
        if start > #line or (comment and line:sub(start, start + #comment - 1) == comment) then break end
      end
      local quoted = line:sub(start, start + #quote - 1) == quote
      local prefix = ""
      if quoted then
        prefix, line, start, ending = quoted_prefix(line, ending, start + #quote, quote, read_line)
      end
      local at, after
      if delimiter then
        at, after = line:find(delimiter, start, true)
      else
        at, after = line:find("[ \t\v\f]", start)
      end
      local comment_at = comment and line:find(comment, start, true)
      if comment_at and (not at or comment_at < at) then at, after = comment_at, nil end
      local suffix = line:sub(start, at and at - 1 or #line)
      if suffix:find("[\r\n]") then error("unquoted newline inside an input line", 3) end
      if quoted or #fields > 0 or after or suffix ~= "" then
        fields[#fields + 1] = prefix..suffix
      end
      if not after then break end
      start = after + 1
    end
    if #fields > 0 then return fields end
  end

  local function check_decimal(token, minimum, maximum)
    local sign, digits = token:match("^([+-]?)(%d+)$")
    if not digits or (sign == "-" and not minimum) then
      error("invalid integer field in loadtxt input", 3)
    end
    digits = digits:gsub("^0+", "")
    local bound = sign == "-" and minimum or maximum
    if #digits > #bound or (#digits == #bound and digits > bound) then
      error("integer field is outside the requested dtype", 3)
    end
    if digits == "" then return "0" end
    return sign == "-" and "-"..digits or digits
  end

  local function column_converters(converters, selected, columns)
    local callbacks = {}
    if type(converters) == "function" then
      for i = 1, columns do callbacks[i] = converters end
    elseif converters then
      for key, callback in pairs(converters) do
        if math.type(key) ~= "integer" or key == 0 then
          error("converter columns must be nonzero integers", 3)
        end
        local index
        if selected then
          for i, field in ipairs(selected) do
            if key == field then
              index = i
              break
            end
          end
        else
          index = key < 0 and columns + key + 1 or key
          if index < 1 or index > columns then error("converter column is out of bounds", 3) end
        end
        if index then
          if type(callback) ~= "function" then error("column converters must be functions", 3) end
          callbacks[index] = callback
        end
      end
    end
    return callbacks
  end

  local function byte_string(token, width)
    local bytes = {}
    for _, codepoint in utf8.codes(token) do
      if width > 0 and #bytes == width then break end
      if codepoint > 255 then error("byte string fields require Latin-1 characters", 3) end
      bytes[#bytes + 1] = string.char(codepoint)
    end
    return table.concat(bytes)
  end

  local function load(lines, config)
    local dtype = config.dtype
    local text = dtype.kind == "S" or dtype.kind == "U"
    local unsized_text = text and dtype.itemsize == 0
    if unsized_text and not dtype.isnative then
      dtype = lr.dtype((dtype.str:gsub("0$", "1")))
    end
    local datetime = dtype.kind == "M"
    local duration = dtype.kind == "m"
    local check_integer = dtype.kind == "i" or dtype.kind == "u" or dtype.kind == "b" or duration
    local width = dtype.kind == "b" and 8 or dtype.itemsize
    local minimum = dtype.kind ~= "u" and signed_min[width] or nil
    local maximum = dtype.kind == "u" and unsigned_max[width] or signed_max[width]
    local rows, line_number, columns = 0, 0, config.selected and #config.selected or nil
    local values, pieces, replacements = {}, {}, {}
    local callbacks
    local function read_line()
      local line = lines()
      if line == nil then return end
      if type(line) ~= "string" then error("loadtxt requires text lines", 3) end
      line_number = line_number + 1
      return line
    end
    local function flush()
      if #values == 0 then return end
      local parsed
      if text or datetime then
        parsed = lr.array(values, dtype)
      else
        parsed = lr.fromstring(table.concat(values, " "), {dtype=dtype, sep=" "})
        if parsed.size ~= #values then error("invalid numeric field in loadtxt input", 3) end
        for index, value in pairs(replacements) do parsed:set(value, index) end
      end
      pieces[#pieces + 1] = parsed
      values = {}
      replacements = {}
    end
    while rows < config.max do
      local line = read_line()
      if line == nil then break end
      if line_number > config.skip then
        local fields
        if config.quote then
          fields = read_quoted_fields(line, config, read_line)
        else
          fields = read_fields(line, config)
        end
        if fields then
          columns = columns or #fields
          if not callbacks then callbacks = column_converters(config.converters, config.selected, columns) end
          if not config.selected and #fields ~= columns then
            error("column count changed on input line "..line_number, 3)
          end
          for i = 1, columns do
            local field = config.selected and config.selected[i] or i
            if field < 0 then field = #fields + field + 1 end
            local token = fields[field]
            if not token then error("missing column on input line "..line_number, 3) end
            local callback = callbacks[i]
            if callback then
              token = callback(token)
              if token == nil then
                if dtype.kind == "f" then token = "nan"
                elseif dtype.kind == "c" then token = "nan+nanj"
                elseif dtype.kind == "b" then token = false
                elseif datetime or duration then token = "NaT"
                else error("converter returned nil for this dtype", 3) end
              elseif dtype.kind == "b" and type(token) == "string" then
                token = token ~= ""
              end
            end
            if type(token) ~= "string" and not text and not datetime then
              if check_integer and dtype.kind ~= "b" and type(token) == "number" then
                local integral = math.modf(token)
                check_decimal(math.type(integral) == "integer" and tostring(integral) or
                    string.format("%.0f", integral), minimum, maximum)
              end
              replacements[#values + 1] = token
              token = "0"
            elseif dtype.kind == "S" and type(token) == "string" then
              token = byte_string(token, dtype.itemsize)
            elseif not text and not datetime then
              token = token:match("^%s*(.-)%s*$")
              if token == "" or token:find("%s") then
                error("invalid numeric field on input line "..line_number, 3)
              end
            end
            if duration and token:lower() == "nat" then
              token = "-9223372036854775808"
            elseif check_integer then
              token = check_decimal(token, minimum, maximum)
            elseif dtype.kind == "c" then
              token = token:match("^%(([^()]+)%)$") or token
              if token == "j" or token == "J" or token:match("[+-][jJ]$") then
                error("complex fields require an explicit imaginary coefficient", 3)
              end
            end
            values[#values + 1] = token
          end
          rows = rows + 1
          if #values >= 4096 then flush() end
        end
      end
    end
    flush()
    columns = columns or 1
    local array
    if #pieces == 0 then
      if unsized_text then dtype = lr.dtype(dtype.kind.."1") end
      array = lr.empty({0}, dtype)
    elseif #pieces == 1 then
      array = pieces[1]
    elseif datetime and not dtype.str:find("[", 1, true) then
      array = lr.concatenate(pieces)
    else
      array = lr.concatenate(pieces, {dtype=dtype})
    end
    if config.ndmin < 2 then
      if rows == 1 and columns == 1 and config.ndmin == 0 then return array:reshape({}) end
      if rows == 1 or columns == 1 then return array end
    end
    if array.size == 0 then
      array = lr.empty({rows, columns}, lr.dtype(array.dtype))
    else
      array = array:reshape({rows, columns})
    end
    return config.unpack and array:transpose() or array
  end

  local function text_file_lines(file)
    local read = file:lines("L")
    local pending, start
    return function()
      if not pending then
        local chunk = read()
        if not chunk then return end
        pending = chunk:gsub("\r\n", "\n"):gsub("\r", "\n")
        start = 1
      end
      local stop = pending:find("\n", start, true) or #pending
      local line = pending:sub(start, stop)
      start = stop + 1
      if start > #pending then pending = nil end
      return line
    end
  end

  local function read_text(source, parse, config, name)
    if type(source) == "string" then
      local file <close> = assert(io.open(source, "rb"))
      return parse(text_file_lines(file), config)
    end
    if io.type(source) == "file" then return parse(source:lines("L"), config) end
    if type(source) == "function" then return parse(source, config) end
    if type(source) == "table" then
      local lines, index = sequence(source, "input lines"), 0
      return parse(function()
        index = index + 1
        return rawget(lines, index)
      end, config)
    end
    error(name .. " requires a path, file, line iterator or sequence of lines", 3)
  end

  function lr.loadtxt(source, input_options)
    return read_text(source, load, settings(input_options), "loadtxt")
  end

  local missing_options = {
    dtype=true, comments=true, delimiter=true, skip_header=true, max_rows=true,
    usecols=true, ndmin=true, unpack=true, missing_values=true, filling_values=true,
    loose=true, invalid_raise=true
  }

  local function text_float(token)
    token = token:match("^%s*(.-)%s*$"):lower()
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

  local function text_integer(token, wide)
    if wide then
      token = token:match("^%s*(.-)%s*$"):gsub("(%d)_(%f[%d])", "%1")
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
    return check_decimal(token, minimum, maximum)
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
    local min = dtype.kind == "i" and signed_min[dtype.itemsize] or nil
    local max = (dtype.kind == "i" and signed_max or unsigned_max)[dtype.itemsize]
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
    if not dtype.kind:match("^[biuf]$") or dtype.itemsize > 8 then
      error("genfromtxt requires a supported boolean, integer or floating dtype", 3)
    end
    local delimiter = input.delimiter
    if delimiter ~= nil and (type(delimiter) ~= "string" or delimiter:find("[\r\n]")) then
      error("genfromtxt delimiter must be a string without newlines", 3)
    end
    if delimiter == "" then delimiter = nil end
    local comments = input.comments
    if comments == nil then comments = "#" end
    if comments ~= false and (type(comments) ~= "string" or comments == "") then
      error("genfromtxt comments must be one nonempty marker or false", 3)
    end
    local selected = columns_option(input.usecols)
    if selected and #selected == 0 then selected = nil end
    local max_rows = nonnegative(input.max_rows, math.maxinteger, "max_rows")
    local ndmin = nonnegative(input.ndmin, 0, "ndmin")
    if max_rows == 0 then error("max_rows must be at least one", 3) end
    if ndmin > 2 then error("ndmin must be at most two", 3) end
    for _, name in ipairs({"unpack", "loose", "invalid_raise"}) do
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
      for _, marker in ipairs(sequence(missing, "missing_values")) do
        if type(marker) ~= "string" then error("missing_values entries must be strings", 3) end
      end
    end
    local fills = input.filling_values
    local function check_fill(value)
      if type(value) == "number" then return end
      if dtype.kind == "b" and type(value) == "boolean" then return end
      if (dtype.kind == "i" or dtype.kind == "u") and type(value) == "string" then return end
      error("filling value must match the requested dtype", 3)
    end
    if type(fills) == "table" then
      for _, value in ipairs(sequence(fills, "filling_values")) do check_fill(value) end
    elseif fills ~= nil then
      check_fill(fills)
    end
    return {
      dtype=dtype, delimiter=delimiter, comments=comments and {comments} or {},
      selected=selected, ndmin=ndmin, skip=nonnegative(input.skip_header, 0, "skip_header"),
      unpack=input.unpack, max=max_rows, strip_line=true, loose=input.loose ~= false,
      invalid_raise=input.invalid_raise ~= false, missing=missing, common_missing=common_missing,
      fills=fills
    }
  end

  local function load_missing(lines, config)
    local rows, values, line_number = 0, {}, 0
    local projection, columns
    local parse, cast_fill = field_operations(config.dtype)
    while rows < config.max do
      local line = lines()
      if line == nil then break end
      if type(line) ~= "string" then error("genfromtxt requires text lines", 3) end
      line_number = line_number + 1
      local fields = line_number > config.skip and read_fields(line, config)
      if fields then
        if columns == nil then
          projection = {}
          columns = config.selected and #config.selected or #fields
          for i = 1, columns do
            local index = config.selected and config.selected[i] or i
            if index < 0 then index = #fields + index + 1 end
            projection[i] = index
          end
        end
        local valid = config.selected ~= nil or #fields == columns
        for _, index in ipairs(projection) do
          if fields[index] == nil then
            valid = false
            break
          end
        end
        if valid then
          for i, index in ipairs(projection) do
            local token = fields[index]
            local value = parse(token)
            if value == nil then
              local marker = token:match("^%s*(.-)%s*$")
              if not config.loose and not (config.common_missing[marker] or
                  (config.missing and marker == config.missing[i])) then
                error("cannot convert field on input line " .. line_number, 3)
              end
              local fills = config.fills
              if type(fills) == "table" then fills = fills[i] end
              value = cast_fill(fills)
            end
            values[#values + 1] = value
          end
          rows = rows + 1
        else
          local message = "unexpected column count on input line " .. line_number
          if config.invalid_raise then error(message, 3) end
          warn(message)
        end
      end
    end
    local kind = config.dtype.kind
    local result
    if #values > 0 and (kind == "i" or kind == "u") then
      result = lr.fromstring(table.concat(values, " "), {dtype=config.dtype, sep=" "})
    else
      result = lr.array(values, config.dtype)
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
    return read_text(source, load_missing, missing_settings(input_options), "genfromtxt")
  end
end
