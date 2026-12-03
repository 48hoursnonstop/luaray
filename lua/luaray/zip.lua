-- Single-disk ZIP archives, including ZIP64. See PKWARE APPNOTE 4.3 and 4.5.
local zip = {}
local core = require("luaray_core")
local local_signature, central_signature, end_signature = "PK\003\004", "PK\001\002", "PK\005\006"
local local_fields = "<I2I2I2I2I2I4I4I4I2I2"
local central_fields = "<I2I2I2I2I2I2I4I4I4I2I2I2I2I2I4I4"
local end_fields = "<I2I2I2I2I4I4I2"
local end64_signature, locator_signature = "PK\006\006", "PK\006\007"
local end64_fields = "<I8I2I2I4I4I8I8I8I8"
local locator_fields = "<I4I8I4"
local local_size = 4 + string.packsize(local_fields)
local central_size = 4 + string.packsize(central_fields)
local end_size = 4 + string.packsize(end_fields)
local end64_size = 4 + string.packsize(end64_fields)
local locator_size = 4 + string.packsize(locator_fields)
local max_u16, max_u32 = 0xFFFF, 0xFFFFFFFF

local function region(file, offset, bytes)
  assert(file:seek("set", offset))
  local data, message = file:read(bytes)
  if not data or #data ~= bytes then error(message or "truncated ZIP archive", 3) end
  return data
end

function zip.has_magic(prefix)
  return prefix == local_signature or prefix == end_signature or prefix == end64_signature
end

local function extra64(data, size, packed, offset, volume)
  local pos = 1
  while pos <= #data do
    if pos > #data - 3 then error("truncated ZIP extra field", 3) end
    local kind, length, first = string.unpack("<I2I2", data, pos)
    if length > #data - first + 1 then error("truncated ZIP extra field", 3) end
    if kind == 1 then
      local function take(width)
        if width > first + length - pos then error("truncated ZIP64 extra field", 3) end
        local value
        value, pos = string.unpack(width == 8 and "<I8" or "<I4", data, pos)
        if value < 0 then error("ZIP64 value exceeds native range", 3) end
        return value
      end
      pos = first
      if size == max_u32 then size = take(8) end
      if packed == max_u32 then packed = take(8) end
      if offset == max_u32 then offset = take(8) end
      if volume == max_u16 then volume = take(4) end
      return size, packed, offset, volume
    end
    pos = first + length
  end
  error("required ZIP64 extra field was not found", 3)
end

local function directory64(file, start, offset)
  local locator_pos = offset - locator_size
  if locator_pos < start then return nil end
  local locator = region(file, locator_pos, locator_size)
  if locator:sub(1, 4) ~= locator_signature then return nil end
  local disk, declared, disks = string.unpack(locator_fields, locator, 5)
  if disk ~= 0 or disks ~= 1 then error("multi-disk ZIP64 archives are unsupported", 3) end
  if declared < 0 then error("ZIP64 end offset exceeds native range", 3) end

  local function locate(pos)
    if pos < start or pos > locator_pos - end64_size then return nil end
    local data = region(file, pos, end64_size)
    if data:sub(1, 4) ~= end64_signature then return nil end
    local length = string.unpack("<I8", data, 5)
    if length ~= locator_pos - pos - 12 then return nil end
    return data, pos
  end
  local data, pos = locate(locator_pos - end64_size)
  if not data then data, pos = locate(declared) end
  if not data and declared <= locator_pos - start then
    data, pos = locate(start + declared)
  end
  if not data then error("ZIP64 end of directory record was not found", 3) end
  local _, _, _, this_disk, source_disk, on_disk, count, bytes, directory_offset =
      string.unpack(end64_fields, data, 5)
  if this_disk ~= 0 or source_disk ~= 0 or on_disk ~= count then
    error("multi-disk ZIP64 archives are unsupported", 3)
  end
  if count < 0 or bytes < 0 or directory_offset < 0 or bytes > pos
      or directory_offset > pos - bytes or declared ~= directory_offset + bytes then
    error("invalid ZIP64 directory bounds", 3)
  end
  return pos, count, bytes, directory_offset
end

function zip.directory(file, start)
  local stop = assert(file:seek("end"))
  local tail_offset = math.max(start, stop - end_size - max_u16)
  local tail = region(file, tail_offset, stop - tail_offset)
  local found
  for index in tail:gmatch("()" .. end_signature) do
    if index + end_size - 1 <= #tail then
      local comment = string.unpack("<I2", tail, index + end_size - 2)
      if index + end_size - 1 + comment == #tail then found = index end
    end
  end
  if not found then error("ZIP end of directory record was not found", 2) end
  local disk, source, count_on_disk, count, length, offset =
      string.unpack(end_fields, tail, found + 4)
  if disk ~= 0 or source ~= 0 or count_on_disk ~= count then
    error("multi-disk ZIP archives are unsupported", 2)
  end
  local stop_directory = tail_offset + found - 1
  local extended, count64, length64, offset64 = directory64(file, start, stop_directory)
  if extended then
    stop_directory, count, length, offset = extended, count64, length64, offset64
  elseif length == max_u32 or offset == max_u32 then
    error("required ZIP64 locator was not found", 2)
  end
  local first = stop_directory - length
  local base = first - offset
  if first < start or base < 0 or first < base or count > length // central_size then
    error("invalid ZIP central directory bounds", 2)
  end
  local entries, pos = {}, first
  for i = 1, count do
    if pos > stop_directory - central_size then error("truncated ZIP central directory", 2) end
    local head = region(file, pos, central_size)
    if head:sub(1, 4) ~= central_signature then error("invalid ZIP directory entry", 2) end
    local _, _, flags, method, _, _, crc, packed, size, name_len, extra_len,
          comment_len, volume, _, _, local_offset = string.unpack(central_fields, head, 5)
    local skip = central_size + name_len + extra_len + comment_len
    if name_len == 0 or pos > stop_directory - skip then
      error("invalid ZIP member metadata", 2)
    end
    local name_offset = pos + central_size
    local name = region(file, name_offset, name_len)
    if size == max_u32 or packed == max_u32 or local_offset == max_u32 or volume == max_u16 then
      size, packed, local_offset, volume = extra64(region(file, name_offset + name_len, extra_len),
                                                   size, packed, local_offset, volume)
    end
    if volume ~= 0 or local_offset > first - base - local_size or base + local_offset < start then
      error("invalid ZIP member location", 2)
    end
    if name:find("\0", 1, true) then error("ZIP member name contains a NUL byte", 2) end
    entries[i] = {
      name = name, offset = base + local_offset, boundary = first,
      flags = flags, method = method, crc = crc, packed = packed, size = size,
    }
    pos = pos + skip
  end
  if pos ~= stop_directory then error("ZIP directory size does not match entries", 2) end
  local ordered = {}
  for i, entry in ipairs(entries) do ordered[i] = entry end
  table.sort(ordered, function(a, b) return a.offset < b.offset end)
  local boundary = first
  for i = #ordered, 1, -1 do
    local entry, next_entry = ordered[i], ordered[i + 1]
    if next_entry and entry.offset < next_entry.offset then boundary = next_entry.offset end
    entry.boundary = boundary
  end
  return entries
end

function zip.read(file, entry)
  if entry.flags & 1 ~= 0 then error("encrypted ZIP members are unsupported", 2) end
  if entry.method ~= 0 and entry.method ~= 8 then
    error("ZIP member uses an unsupported compression method", 2)
  end
  if entry.method == 0 and entry.packed ~= entry.size then
    error("invalid stored ZIP member length", 2)
  end
  local head = region(file, entry.offset, local_size)
  if head:sub(1, 4) ~= local_signature then error("invalid ZIP local header", 2) end
  local _, flags, method, _, _, crc, packed, size, name_len, extra_len =
      string.unpack(local_fields, head, 5)
  local header_bytes = local_size + name_len + extra_len
  if flags ~= entry.flags or method ~= entry.method or name_len ~= #entry.name
      or entry.offset > entry.boundary - header_bytes
      or entry.packed > entry.boundary - entry.offset - header_bytes
      or region(file, entry.offset + local_size, name_len) ~= entry.name then
    error("ZIP local header disagrees with the directory", 2)
  end
  -- A streaming writer can save sizes and checksums in a data descriptor.
  if flags & 8 == 0 then
    if packed == max_u32 or size == max_u32 then
      local extra = region(file, entry.offset + local_size + name_len, extra_len)
      local size64, packed64 = extra64(extra, max_u32, max_u32)
      if (size ~= max_u32 and size ~= size64) or (packed ~= max_u32 and packed ~= packed64) then
        error("ZIP64 local size fields disagree", 2)
      end
      size, packed = size64, packed64
    end
    if crc ~= entry.crc or packed ~= entry.packed or size ~= entry.size then
      error("ZIP local size or CRC disagrees with the directory", 2)
    end
  end
  local data = region(file, entry.offset + header_bytes, entry.packed)
  if entry.method == 8 then data = table.concat(core._zip_inflate(data, entry.size)) end
  if core._zip_crc32(data) ~= entry.crc then
    error("ZIP member CRC-32 mismatch", 2)
  end
  return data
end

local function extended_field(bytes)
  if bytes == "" then return "" end
  return string.pack("<I2I2", 1, #bytes) .. bytes
end

function zip.write(file, members, payload, compress)
  local directory, offset, directory_bytes = {}, 0, 0
  local utf8_flag, method, time, date = 0x800, compress and 8 or 0, 0, 33
  for _, member in ipairs(members) do
    local header, bytes = payload(member)
    local name = member.name
    local size = #header + #bytes
    local crc = core._zip_crc32(header, bytes)
    if compress then
      header, bytes = "", table.concat(core._zip_deflate(header, bytes))
    end
    local packed = #header + #bytes
    local use64_sizes = size >= max_u32 or packed >= max_u32
    local use64_offset = offset >= max_u32
    local needed = (use64_sizes or use64_offset) and 45 or 20
    local local_extra = use64_sizes and extended_field(string.pack("<I8I8", size, packed)) or ""
    local entry_bytes = local_size + #name + packed + #local_extra
    if offset > math.maxinteger - entry_bytes then error("ZIP archive exceeds native range", 2) end
    local head = local_signature .. string.pack(local_fields, needed, utf8_flag, method,
                 time, date, crc, use64_sizes and max_u32 or packed,
                 use64_sizes and max_u32 or size, #name, #local_extra)
    assert(file:write(head, name, local_extra, header, bytes))
    local extra = extended_field((size >= max_u32 and string.pack("<I8", size) or "")
                                .. (packed >= max_u32 and string.pack("<I8", packed) or "")
                                .. (use64_offset and string.pack("<I8", offset) or ""))
    local record = central_signature .. string.pack(central_fields, 0x300 + needed, needed,
                   utf8_flag, method, time, date, crc, math.min(packed, max_u32),
                   math.min(size, max_u32), #name, #extra, 0, 0, 0, 0,
                   math.min(offset, max_u32)) .. name .. extra
    if directory_bytes > math.maxinteger - #record then
      error("ZIP directory exceeds native range", 2)
    end
    directory[#directory + 1] = record
    directory_bytes = directory_bytes + #record
    offset = offset + entry_bytes
  end
  if offset > math.maxinteger - directory_bytes then error("ZIP archive exceeds native range", 2) end
  for _, record in ipairs(directory) do assert(file:write(record)) end
  if directory_bytes >= max_u32 or offset >= max_u32 or #members >= max_u16 then
    local extended = end64_signature .. string.pack(end64_fields, end64_size - 12,
        45, 45, 0, 0, #members, #members, directory_bytes, offset)
    local locator = locator_signature .. string.pack(locator_fields, 0, offset + directory_bytes, 1)
    assert(file:write(extended, locator))
  end
  local count = math.min(#members, max_u16)
  local ending = end_signature .. string.pack(end_fields, 0, 0, count, count,
      math.min(directory_bytes, max_u32), math.min(offset, max_u32), 0)
  assert(file:write(ending))
end

return zip
