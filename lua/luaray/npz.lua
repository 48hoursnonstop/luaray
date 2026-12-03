local zip = require("luaray.zip")

local function member_specs(lr, data)
  if data == nil then return {} end
  if type(data) ~= "table" then error("savez expects a table of arrays", 3) end
  local numeric_count, max_index, names = 0, 0, {}
  for key in pairs(data) do
    if math.type(key) == "integer" and key > 0 then
      numeric_count, max_index = numeric_count + 1, math.max(max_index, key)
    elseif type(key) == "string" then
      if #key > 0xFFFF - 4 or key:find("\0", 1, true) or not utf8.len(key) then
        error("invalid NPZ member name", 3)
      end
      names[#names + 1] = key
    else
      error("NPZ member keys must be names or positive integer positions", 3)
    end
  end
  if numeric_count ~= max_index then error("NPZ positional arrays must be contiguous", 3) end
  local members = {}
  for i = 1, max_index do
    local key = "arr_" .. (i - 1)
    if data[key] ~= nil then error("duplicate NPZ member " .. key, 3) end
    members[i] = {name = key .. ".npy", array = lr.asanyarray(data[i])}
  end
  table.sort(names)
  for _, key in ipairs(names) do
    members[#members + 1] = {name = key .. ".npy", array = lr.asanyarray(data[key])}
  end
  return members
end

return function(lr, npy)
  local states = setmetatable({}, {__mode = "k"})
  local methods = {}
  function methods:get(name, default)
    local state = states[self]
    if not state.file then error("NPZ archive is closed", 2) end
    local entry = state.members[name]
    if not entry then return default end
    local contents = zip.read(state.file, entry)
    if contents:sub(1, #npy.magic) == npy.magic then
      return npy.from_bytes(contents, state.header_limit)
    end
    return contents
  end
  function methods:close()
    local state = states[self]
    local file = state.file
    state.file = nil
    if file and state.owned then return file:close() end
    return true
  end
  local metatable = {
    __name = "luaray.npz",
    __close = methods.close,
    __gc = function(archive) pcall(methods.close, archive) end,
    __len = function(archive) return #states[archive].files end,
    __index = function(archive, key)
      if key == "files" then
        local names = {}
        for i, name in ipairs(states[archive].files) do names[i] = name end
        return names
      end
      if methods[key] then return methods[key] end
      return methods.get(archive, key)
    end,
    __pairs = function(archive)
      local names, index = states[archive].files, 0
      return function()
        index = index + 1
        local name = names[index]
        if name ~= nil then return name, methods.get(archive, name) end
      end
    end,
    __newindex = function() error("NPZ archives are read-only", 2) end,
  }

  local function archive(file, offset, owned, limit)
    local directory = zip.directory(file, offset)
    local names, members = {}, {}
    for i, entry in ipairs(directory) do
      local name = entry.name
      if name:sub(-4) == ".npy" then name = name:sub(1, -5) end
      names[i], members[name] = name, entry
    end
    for _, entry in ipairs(directory) do members[entry.name] = entry end
    local result = setmetatable({}, metatable)
    states[result] = {file = file, owned = owned, files = names, members = members,
                      header_limit = limit}
    return result
  end

  local function save_archive(file, data, compress)
    local members = member_specs(lr, data)
    local handle, owned = npy.open_file(file, "wb", ".npz")
    local ok, result = pcall(zip.write, handle, members, function(member)
      return npy.encode(member.array)
    end, compress)
    local closed, message = true
    if owned then closed, message = handle:close() end
    if not ok then error(result, 0) end
    if not closed then error(message, 2) end
  end

  function lr.savez(file, data)
    return save_archive(file, data, false)
  end

  function lr.savez_compressed(file, data)
    return save_archive(file, data, true)
  end

  function lr.load(file, options)
    local limit = npy.load_limit(options)
    local mode = options and options.mmap_mode
    if mode ~= nil and mode ~= "r" and mode ~= "r+" and mode ~= "c" then
      error('mmap_mode must be "r", "r+" or "c"', 2)
    end
    local handle, owned
    if mode == "r+" and type(file) == "string" then
      local ok, opened = pcall(npy.open_file,file,"r+b")
      if ok then handle,owned=opened,true end
    end
    if not handle then handle,owned=npy.open_file(file,"rb") end
    local ok, result = pcall(function()
      local offset = handle:seek()
      -- A caller-owned stream can have read-ahead from before a mapped write.
      if offset and not owned then assert(handle:flush()) end
      local prefix = handle:read(4) or ""
      if zip.has_magic(prefix) then
        if not offset then error("NPZ input must be seekable", 2) end
        return archive(handle, offset, owned, limit)
      end
      if mode then
        local filename = type(file) == "string" and file or nil
        return npy.read_mapping(handle,limit,prefix,mode,filename)
      end
      return npy.read_file(handle, limit, prefix)
    end)
    local closed, message = true
    if owned and (not ok or getmetatable(result) ~= metatable) then
      closed, message = handle:close()
    end
    if not ok then error(result, 0) end
    if not closed then error(message, 2) end
    return result
  end
end
