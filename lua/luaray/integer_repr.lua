local alphabet = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

local function integer_digits(bits, base)
  local digits = {}
  if bits < 0 then
    -- Lua integers are signed. Divide the original unsigned pattern before
    -- using normal integer arithmetic for the remaining quotient.
    local high = bits >> 32
    local low = ((high % base) << 32) | (bits & 0xFFFFFFFF)
    digits[1] = low % base
    bits = ((high // base) << 32) | (low // base)
  end
  while bits ~= 0 do
    digits[#digits + 1] = bits % base
    bits = bits // base
  end
  return digits
end

local function float_digits(value, base)
  local whole = math.floor(value)
  if math.type(whole) == "integer" then return integer_digits(whole, base) end

  local bits = string.unpack("I8", string.pack("d", value))
  local exponent = ((bits >> 52) & 0x7FF) - 1023 - 52
  local significand = (bits & 0xFFFFFFFFFFFFF) | (1 << 52)
  local digits = integer_digits(significand, base)
  for _ = 1, exponent do
    local carry = 0
    for i = 1, #digits do
      local doubled = 2 * digits[i] + carry
      digits[i], carry = doubled % base, doubled // base
    end
    if carry ~= 0 then digits[#digits + 1] = carry end
  end
  return digits
end

local function encode(digits)
  local text = {}
  for i = #digits, 1, -1 do
    local position = digits[i] + 1
    text[#text + 1] = alphabet:sub(position, position)
  end
  return table.concat(text)
end

local function input(lr, value, allow_real)
  if type(value) == "userdata" and value.ndim == 0 then
    local dtype = lr.dtype(value.dtype)
    if dtype.kind == "u" or dtype.kind == "i" then
      local format = dtype.kind == "i" and "i" or "I"
      local bits = string.unpack(format .. dtype.itemsize, value:tobytes())
      return bits, dtype.kind == "i" and bits < 0
    end
    if allow_real and (dtype.kind == "b" or dtype.kind == "f") then value = value:item() end
  end
  if type(value) == "boolean" then return value and 1 or 0, false end
  if math.type(value) == "integer" then return value, value < 0 end
  if allow_real and type(value) == "number" and value == value and math.abs(value) < math.huge then
    return value, value < 0
  end
  error(allow_real and "base_repr requires a finite real scalar"
                   or "binary_repr requires an integer scalar", 3)
end

return function(lr)
  function lr.base_repr(value, base, padding)
    if base == nil then base = 2 end
    if padding == nil then padding = 0 end
    if math.type(base) ~= "integer" or base < 2 or base > 36 then
      error("base must be an integer between 2 and 36", 2)
    end
    if math.type(padding) ~= "integer" then error("padding must be an integer", 2) end
    local bits, negative = input(lr, value, true)
    local magnitude = negative and -bits or bits
    local digits = math.type(bits) == "integer" and integer_digits(magnitude, base)
                   or float_digits(magnitude, base)
    local text = (negative and "-" or "") .. ("0"):rep(padding) .. encode(digits)
    return text == "" and padding == 0 and "0" or text
  end

  function lr.binary_repr(value, width)
    if width ~= nil and math.type(width) ~= "integer" then
      error("width must be an integer", 2)
    end
    local bits, negative = input(lr, value, false)
    if bits == 0 then return ("0"):rep((width == nil or width == 0) and 1 or width) end
    if negative and width ~= nil then
      local required = #integer_digits(~bits, 2) + 1
      if width < required then error("width cannot hold the signed integer", 2) end
      local mask = width >= 64 and -1 or (1 << width) - 1
      return ("1"):rep(math.max(width - 64, 0)) .. encode(integer_digits(bits & mask, 2))
    end
    local text = encode(integer_digits(negative and -bits or bits, 2))
    if width and #text > width then error("width cannot hold the integer", 2) end
    return (negative and "-" or "") .. ("0"):rep(width and width - #text or 0) .. text
  end
end
