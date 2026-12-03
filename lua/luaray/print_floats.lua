local function width(text)
  return utf8.len(text) or #text
end

local function use_exponents(lr, data, suppress)
  local abs = lr.absolute(lr.extract(lr.not_equal(data, 0), data))
  if abs.size == 0 then return false end
  local upper = abs:get(lr.argmax(abs), lr.ellipsis):reshape({1})
  local cutoff = 10 ^ math.min(8, lr.finfo(data.dtype).precision)
  if lr.greater_equal(upper, cutoff)[1] then return true end
  if suppress then return false end
  local lower = abs:get(lr.argmin(abs), lr.ellipsis):reshape({1})
  return lr.less(lower, 0.0001)[1] or lr.greater(lr.true_divide(upper, lower), 1000)[1]
end

return function(lr, data, options)
  local finite = lr.extract(lr.isfinite(data), data)
  local scientific = use_exponents(lr, finite, options.suppress)
  local convert = scientific and lr.format_float_scientific or lr.format_float_positional
  local mode = options.floatmode
  local settings = {
    precision = mode ~= "unique" and options.precision or nil,
    unique = mode ~= "fixed", sign = options.sign == "+",
    trim = mode == "fixed" and "k" or ".",
  }
  local left, fraction, exponent = 0, 0, 0
  for i = 1, finite.size do
    local text = convert(finite:get(i, lr.ellipsis), settings)
    local head, rest = text:match("^(.-)%.(.*)$")
    assert(head, "float formatter omitted the decimal point")
    local digits, power = rest:match("^(%d*)e[+%-](%d+)$")
    left = math.max(left, #head)
    fraction = math.max(fraction, #(digits or rest))
    if power then exponent = math.max(exponent, #power) end
  end

  if options.sign == " " and not lr.any(lr.signbit(finite)) then
    left = left + 1
  end
  if scientific or mode == "fixed" or mode == "maxprec_equal" then
    settings.trim = "k"
    settings.precision = fraction
    settings.min_digits = fraction
  end
  if scientific then settings.exp_digits = exponent end

  local right = scientific and fraction + exponent + 2 or fraction
  local total_width = left + right + 1
  if finite.size ~= data.size then
    local signed_inf = options.sign ~= "-"
        or lr.any(lr.logical_and(lr.isinf(data), lr.less(data, 0)))
    total_width = math.max(total_width, width(options.nanstr),
                           width(options.infstr) + (signed_inf and 1 or 0))
    left = total_width - right - 1
  end

  return function(value)
    local text = convert(value, settings)
    local sign, special = text:match("^%s*([+%-]?)(%a+)%s*$")
    if special then
      local display
      if special == "nan" then
        display = (settings.sign and "+" or "") .. options.nanstr
      else
        display = sign .. options.infstr
      end
      return (" "):rep(math.max(0, total_width - width(display))) .. display
    end
    local point = assert(text:find(".", 1, true))
    local padding = (" "):rep(math.max(0, left - point + 1))
    local trailing = scientific and "" or (" "):rep(math.max(0, right - #text + point))
    return padding .. text .. trailing
  end
end
