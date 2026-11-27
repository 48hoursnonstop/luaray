return function(lr)
  local signed_min = {[1]="128",[2]="32768",[4]="2147483648",[8]="9223372036854775808"}
  local signed_max = {[1]="127",[2]="32767",[4]="2147483647",[8]="9223372036854775807"}
  local unsigned_max = {[1]="255",[2]="65535",[4]="4294967295",[8]="18446744073709551615"}
  local options = {
    dtype=true, comments=true, delimiter=true, skiprows=true, max_rows=true,
    usecols=true, ndmin=true, unpack=true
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

  local function settings(input)
    if input == nil then input = {} end
    if type(input) ~= "table" then error("loadtxt options must be a table", 3) end
    for key in pairs(input) do
      if not options[key] then error("unsupported loadtxt option", 3) end
    end
    local dtype = lr.dtype(input.dtype)
    if not dtype.kind:match("^[biufc]$") then error("loadtxt requires a numeric dtype", 3) end
    local delimiter = input.delimiter
    if delimiter ~= nil and (type(delimiter) ~= "string" or utf8.len(delimiter) ~= 1 or
        delimiter == "\n" or delimiter == "\r" or delimiter == "\0") then
      error("delimiter must be one non-newline character", 3)
    end
    local comments = input.comments
    if comments == nil then comments = "#" end
    if comments == false then comments = {} end
    if type(comments) == "string" then comments = {comments} end
    for _, marker in ipairs(sequence(comments, "comments")) do
      if type(marker) ~= "string" or #marker == 0 then
        error("comment markers must be nonempty strings", 3)
      end
      if marker == delimiter then error("delimiter and comment marker must differ", 3) end
    end
    local selected = input.usecols
    if math.type(selected) == "integer" then selected = {selected} end
    if selected ~= nil then
      for _, axis in ipairs(sequence(selected, "usecols")) do
        if math.type(axis) ~= "integer" or axis == 0 then
          error("columns must be nonzero integers", 3)
        end
      end
    end
    local ndmin = nonnegative(input.ndmin, 0, "ndmin")
    if ndmin > 2 then error("ndmin must be at most two", 3) end
    if input.unpack ~= nil and type(input.unpack) ~= "boolean" then
      error("unpack must be boolean", 3)
    end
    return {
      dtype=dtype, delimiter=delimiter, comments=comments, selected=selected, ndmin=ndmin,
      unpack=input.unpack, skip=nonnegative(input.skiprows, 0, "skiprows"),
      max=nonnegative(input.max_rows, math.maxinteger, "max_rows")
    }
  end

  local function read_fields(line, config)
    local stop = #line + 1
    for _, marker in ipairs(config.comments) do
      local at = line:find(marker, 1, true)
      if at and at < stop then stop = at end
    end
    line = line:sub(1, stop - 1)
    if line:match("^%s*$") then return nil end
    local fields = {}
    if config.delimiter == nil then
      for field in line:gmatch("%S+") do fields[#fields + 1] = field end
    else
      local start = 1
      while true do
        local first, last = line:find(config.delimiter, start, true)
        local field = line:sub(start, first and first - 1 or #line)
        fields[#fields + 1] = field:match("^%s*(.-)%s*$")
        if not first then break end
        start = last + 1
      end
    end
    return fields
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

  local function load(lines, config)
    local dtype = config.dtype
    local check_integer = dtype.kind == "i" or dtype.kind == "u" or dtype.kind == "b"
    local width = dtype.kind == "b" and 8 or dtype.itemsize
    local minimum = dtype.kind ~= "u" and signed_min[width] or nil
    local maximum = dtype.kind == "u" and unsigned_max[width] or signed_max[width]
    local rows, line_number, columns = 0, 0, config.selected and #config.selected or nil
    local values, pieces = {}, {}
    local function flush()
      if #values == 0 then return end
      local parsed = lr.fromstring(table.concat(values, " "), {dtype=dtype, sep=" "})
      if parsed.size ~= #values then error("invalid numeric field in loadtxt input", 3) end
      pieces[#pieces + 1] = parsed
      values = {}
    end
    while rows < config.max do
      local line = lines()
      if line == nil then break end
      if type(line) ~= "string" then error("loadtxt requires text lines", 3) end
      line_number = line_number + 1
      if line_number > config.skip then
        local fields = read_fields(line:gsub("[\r\n]+$", ""), config)
        if fields then
          columns = columns or #fields
          if not config.selected and #fields ~= columns then
            error("column count changed on input line "..line_number, 3)
          end
          for i = 1, columns do
            local field = config.selected and config.selected[i] or i
            if field < 0 then field = #fields + field + 1 end
            local token = fields[field]
            if not token then error("missing column on input line "..line_number, 3) end
            if token == "" or token:find("%s") then error("invalid numeric field on input line "..line_number, 3) end
            if check_integer then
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
    local array = #pieces == 0 and lr.empty({0},dtype) or
                  #pieces == 1 and pieces[1] or lr.concatenate(pieces)
    if config.ndmin < 2 then
      if rows == 1 and columns == 1 and config.ndmin == 0 then return array:reshape({}) end
      if rows == 1 or columns == 1 then return array end
    end
    if array.size == 0 then
      array = lr.empty({rows, columns}, dtype)
    else
      array = array:reshape({rows, columns})
    end
    return config.unpack and array:transpose() or array
  end

  function lr.loadtxt(source, input_options)
    local config = settings(input_options)
    if type(source) == "string" then
      local file <close> = assert(io.open(source, "rb"))
      return load(file:lines(), config)
    end
    if io.type(source) == "file" then return load(source:lines(), config) end
    if type(source) == "function" then return load(source, config) end
    if type(source) == "table" then
      local lines, index = sequence(source, "input lines"), 0
      return load(function()
        index = index + 1
        return rawget(lines, index)
      end, config)
    end
    error("loadtxt requires a path, file, line iterator or sequence of lines", 2)
  end
end
