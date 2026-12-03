-- Single-disk ZIP archives. Directory offsets are relative to the ZIP base.
local zip = {}
local core = require("luaray_core")
local local_signature, central_signature, end_signature = "PK\003\004", "PK\001\002", "PK\005\006"
local local_fields = "<I2I2I2I2I2I4I4I4I2I2"
local central_fields = "<I2I2I2I2I2I2I4I4I4I2I2I2I2I2I4I4"
local end_fields = "<I2I2I2I2I4I4I2"
local local_size = 4 + string.packsize(local_fields)
local central_size = 4 + string.packsize(central_fields)
local end_size = 4 + string.packsize(end_fields)
local max_u16, max_u32 = 0xFFFF, 0xFFFFFFFF

local function region(file, offset, bytes)
  assert(file:seek("set", offset))
  local data, message = file:read(bytes)
  if not data or #data ~= bytes then error(message or "truncated ZIP archive", 3) end
  return data
end

function zip.has_magic(prefix)
  return prefix == local_signature or prefix == end_signature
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
  if count == max_u16 or length == max_u32 or offset == max_u32 then
    error("ZIP64 central directories are unsupported", 2)
  end
  local stop_directory = tail_offset + found - 1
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
    if volume ~= 0 or name_len == 0 or pos > stop_directory - skip
        or packed == max_u32 or size == max_u32 or local_offset == max_u32
        or local_offset > first - base - local_size or base + local_offset < start then
      error("invalid or unsupported ZIP member metadata", 2)
    end
    local name = region(file, pos + central_size, name_len)
    if name:find("\0", 1, true) then error("ZIP member name contains a NUL byte", 2) end
    entries[i] = {
      name = name, offset = base + local_offset, boundary = first,
      flags = flags, method = method, crc = crc, packed = packed, size = size,
    }
    pos = pos + skip
  end
  if pos ~= stop_directory then error("ZIP directory size does not match entries", 2) end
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
  -- NumPy forces ZIP64 on local headers even for tiny arrays. The directory
  -- contains the actual sizes in this case. Bit 3 indicates a data descriptor.
  if flags & 8 == 0 and (crc ~= entry.crc or (packed ~= max_u32 and packed ~= entry.packed)
      or (size ~= max_u32 and size ~= entry.size)) then
    error("ZIP local size or CRC disagrees with the directory", 2)
  end
  local data = region(file, entry.offset + header_bytes, entry.packed)
  if entry.method == 8 then data = table.concat(core._zip_inflate(data, entry.size)) end
  if core._zip_crc32(data) ~= entry.crc then
    error("ZIP member CRC-32 mismatch", 2)
  end
  return data
end

function zip.write(file, members, payload, compress)
  if #members >= max_u16 then error("too many members for a ZIP32 archive", 2) end
  local directory, offset, directory_bytes = {}, 0, 0
  local needed, utf8_flag, method, time, date = 20, 0x800, compress and 8 or 0, 0, 33
  for _, member in ipairs(members) do
    local header, bytes = payload(member)
    local name = member.name
    local size = #header + #bytes
    if size >= max_u32 then error("ZIP32 member is too large", 2) end
    local crc = core._zip_crc32(header, bytes)
    if compress then
      header, bytes = "", table.concat(core._zip_deflate(header, bytes))
    end
    local packed = #header + #bytes
    local entry_bytes = local_size + #name + packed
    if offset >= max_u32 - entry_bytes then
      error("ZIP32 member or archive is too large", 2)
    end
    local head = local_signature .. string.pack(local_fields, needed, utf8_flag, method,
                 time, date, crc, packed, size, #name, 0)
    assert(file:write(head, name, header, bytes))
    local record = central_signature .. string.pack(central_fields, 0x314, needed,
                   utf8_flag, method, time, date, crc, packed, size, #name, 0, 0,
                   0, 0, 0, offset) .. name
    directory[#directory + 1] = record
    directory_bytes = directory_bytes + #record
    offset = offset + entry_bytes
  end
  if directory_bytes >= max_u32 then error("ZIP32 central directory is too large", 2) end
  for _, record in ipairs(directory) do assert(file:write(record)) end
  local ending = end_signature .. string.pack(end_fields, 0, 0, #members, #members,
                                               directory_bytes, offset, 0)
  assert(file:write(ending))
end

return zip
