local signed_min = {[1]="128",[2]="32768",[4]="2147483648",[8]="9223372036854775808"}
local signed_max = {[1]="127",[2]="32767",[4]="2147483647",[8]="9223372036854775807"}
local unsigned_max = {[1]="255",[2]="65535",[4]="4294967295",[8]="18446744073709551615"}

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

local function strip_line_end(line)
  local stop = line:find("\r?\n$") or line:find("\r$")
  if stop then return line:sub(1, stop - 1), line:sub(stop) end
  return line, ""
end

local function width_fields(line, widths)
  if line == "" then return nil end
  local positions = {}
  for position in utf8.codes(line) do positions[#positions + 1] = position end
  positions[#positions + 1] = #line + 1
  local fields = {}
  if type(widths) == "number" then
    for index = 1, #positions - 1, widths do
      local last = index + math.min(widths, #positions - index)
      fields[#fields + 1] = line:sub(positions[index], positions[last] - 1)
    end
  else
    local index = 1
    for i, width in ipairs(widths) do
      local last = index + math.min(width, #positions - index)
      fields[i] = line:sub(positions[index], positions[last] - 1)
      index = last
    end
  end
  if #fields > 0 then return fields end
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
  if config.widths then return width_fields(line, config.widths) end
  if config.strip_line then line = line:match("^ *(.-) *$") end
  if line == "" or (not config.delimiter and line:match("^%s*$")) then return nil end
  local fields = {}
  if config.delimiter == nil then
    if config.split_whitespace then return config.split_whitespace(line) end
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

local function byte_string(token, width, allow_failure)
  local bytes = {}
  for _, codepoint in utf8.codes(token) do
    if width > 0 and #bytes == width then break end
    if codepoint > 255 then
      if allow_failure then return nil end
      error("byte string fields require Latin-1 characters", 3)
    end
    bytes[#bytes + 1] = string.char(codepoint)
  end
  return table.concat(bytes)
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

return {
  signed_min = signed_min,
  signed_max = signed_max,
  unsigned_max = unsigned_max,
  sequence = sequence,
  nonnegative = nonnegative,
  columns_option = columns_option,
  strip_line_end = strip_line_end,
  read_fields = read_fields,
  check_decimal = check_decimal,
  byte_string = byte_string,
  read_text = read_text,
}
