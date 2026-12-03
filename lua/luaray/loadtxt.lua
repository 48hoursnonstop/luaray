local text_input = require("luaray.text_input")

return function(lr)
  local options = {
    dtype=true, comments=true, delimiter=true, skiprows=true, max_rows=true,
    usecols=true, ndmin=true, unpack=true, quotechar=true, converters=true
  }

  local function character(value, label)
    if value ~= nil and (type(value) ~= "string" or utf8.len(value) ~= 1 or
        value == "\n" or value == "\r" or value == "\0") then
      error(label.." must be one non-newline character", 3)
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
    if not dtype.kind:match("^[biufcSUMm]$") then error("unsupported loadtxt dtype", 3) end
    local delimiter = character(input.delimiter, "delimiter")
    local quote = character(input.quotechar, "quotechar")
    local comments = input.comments
    if comments == nil then comments = "#" end
    if comments == false then comments = {} end
    if type(comments) == "string" then comments = {comments} end
    for _, marker in ipairs(text_input.sequence(comments, "comments")) do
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
    local selected = text_input.columns_option(input.usecols)
    local ndmin = text_input.nonnegative(input.ndmin, 0, "ndmin")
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
      unpack=input.unpack, skip=text_input.nonnegative(input.skiprows, 0, "skiprows"),
      max=text_input.nonnegative(input.max_rows, math.maxinteger, "max_rows")
    }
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
        line, ending = text_input.strip_line_end(next_line)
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
    line, ending = text_input.strip_line_end(line)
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
    local minimum = dtype.kind ~= "u" and text_input.signed_min[width] or nil
    local maximum = dtype.kind == "u" and text_input.unsigned_max[width] or text_input.signed_max[width]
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
          fields = text_input.read_fields(line, config)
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
                text_input.check_decimal(math.type(integral) == "integer" and tostring(integral) or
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
              token = text_input.check_decimal(token, minimum, maximum)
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

  function lr.loadtxt(source, input_options)
    return text_input.read_text(source, load, settings(input_options), "loadtxt")
  end
end
