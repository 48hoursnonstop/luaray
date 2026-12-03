-- NumPy 2.5.5 lib/_format_impl.py, for fixed-width ndarray descriptors.
local empty_shape_view=require("luaray.layout_view")
return function(lr)
  local map_payload = lr._memmap_payload
  lr._memmap_payload = nil
  local magic=string.char(147)..'NUMPY'
  local length_formats={'<I2','<I4','<I4'}
  local header_limit=10000

  local function open_file(file,mode,extension)
    if type(file)~='string' then
      if io.type(file)~='file' then error('expected a path or an open file',3) end
      return file,false
    end
    if file:find('\0',1,true) then error('file path contains a NUL byte',3) end
    if extension and file:sub(-#extension)~=extension then file=file..extension end
    return assert(io.open(file,mode)),true
  end

  local function read_exact(file,count)
    local data,message=file:read(count)
    if not data or #data~=count then error(message or 'truncated NPY stream',3) end
    return data
  end

  local function read_header(header)
    local pos=1
    local function take(pattern)
      local first,last,value=header:find('^%s*'..pattern,pos)
      if not first then return nil end
      pos=last+1
      return value or true
    end
    local function invalid()
      error('invalid NPY array header',4)
    end
    local function expect(pattern)
      local value=take(pattern)
      if not value then invalid() end
      return value
    end
    local function quoted()
      local quote=expect("(['\"])")
      local closing=header:find(quote,pos,true)
      if not closing then invalid() end
      local value=header:sub(pos,closing-1)
      pos=closing+1
      return value
    end
    local function dimensions()
      expect('%(')
      local shape={}
      if take('%)') then return shape end
      while true do
        local extent=tonumber(expect('(%d+)'))
        if math.type(extent)~='integer' or #shape==64 then invalid() end
        shape[#shape+1]=extent
        if take(',') then
          if take('%)') then return shape end
        elseif #shape>1 then
          expect('%)')
          return shape
        else invalid() end
      end
    end

    local entries={}
    expect('{')
    while not take('}') do
      local key=quoted()
      if entries[key]~=nil then invalid() end
      expect(':')
      if key=='descr' then
        entries[key]=quoted()
      elseif key=='fortran_order' then
        if take('True') then entries[key]=true
        elseif take('False') then entries[key]=false
        else invalid() end
      elseif key=='shape' then
        entries[key]=dimensions()
      else invalid() end
      if not take(',') then
        expect('}')
        break
      end
    end
    if not take('$') or entries.descr==nil or entries.shape==nil or
        entries.fortran_order==nil then invalid() end
    return entries
  end

  local function option(options,name,other)
    if options==nil then return nil end
    if type(options)~='table' then error('expected an NPY options table',3) end
    for key in pairs(options) do
      if key~=name and key~=other then error('unknown NPY option',3) end
    end
    return options[name]
  end

  local function header_bytes(dtype,shape,f,version)
    local shape_text=table.concat(shape,', ')
    if #shape==1 then shape_text=shape_text..',' end
    local text=("{'descr': '%s', 'fortran_order': %s, 'shape': (%s), }")
        :format(dtype.str,f and 'True' or 'False',shape_text)
    if #shape>0 then
      text=text..(' '):rep(21-#tostring(f and shape[#shape] or shape[1]))
    end
    local length_format=length_formats[version]
    local prefix_size=#magic+2+string.packsize(length_format)
    local padding=64-((prefix_size+#text+1)%64)
    local payload=text..(' '):rep(padding)..'\n'
    if version==1 and #payload>65535 then error('NPY header exceeds format 1.0',3) end
    return magic..string.char(version,0)..string.pack(length_format,#payload)..payload
  end

  local function make_header(array,version)
    local f=array.flags.f_contiguous and not array.flags.c_contiguous
    return header_bytes(lr.dtype(array.dtype),array.shape,f,version),f
  end

  local function header_version(version)
    if version==nil then return 1 end
    if math.type(version)~='integer' or not length_formats[version] then
      error('NPY version must be 1, 2 or 3',3)
    end
    return version
  end

  function lr.save(file,input,options)
    local version=header_version(option(options,'version'))
    local array=lr.asanyarray(input)
    local header,fortran=make_header(array,version)
    local handle,owned=open_file(file,'wb','.npy')
    local ok,result=pcall(function()
      assert(handle:write(header))
      if fortran then lr.transpose(array):tofile(handle)
      else array:tofile(handle) end
    end)
    local closed,message=true
    if owned then closed,message=handle:close() end
    if not ok then error(result,0) end
    if not closed then error(message,2) end
  end

  local function loaded_shape(array,shape)
    if array.size==0 and #shape>1 then
      return empty_shape_view(lr,array,shape)
    end
    return lr.reshape(array,shape)
  end

  local function header_size_limit(limit)
    if limit==nil then limit=header_limit end
    if math.type(limit)~='integer' or limit<0 then
      error('NPY header limit must be a nonnegative Lua integer',2)
    end
    return limit
  end

  local function load_limit(options)
    return header_size_limit(option(options,'max_header_size','mmap_mode'))
  end

  local function describe(read, limit)
    local tag=read(#magic+2)
    if tag:sub(1,#magic)~=magic then error('expected an NPY array stream',3) end
    local major,minor=tag:byte(-2,-1)
    local fmt=length_formats[major]
    if not fmt or minor~=0 then error('unsupported NPY version',3) end
    local length=string.unpack(fmt,read(string.packsize(fmt)))
    if length>limit then error('NPY header exceeds the configured limit',3) end
    local header=read_header(read(length))
    local dtype=lr.dtype(header.descr)
    local shape=header.shape
    local count=1
    for _,extent in ipairs(shape) do
      if extent~=0 and count>math.maxinteger//extent then
        error('NPY array size exceeds native range',3)
      end
      count=count*extent
    end
    return dtype,shape,count,header.fortran_order
  end

  local function decode(read, read_flat, limit)
    local dtype,shape,count,fortran=describe(read,limit)
    local flat
    if dtype.itemsize==0 then
      flat=lr.ndarray({count},dtype)
    else
      flat=read_flat(dtype,count)
      if flat.size~=count then error('truncated NPY array payload',3) end
    end
    if fortran then
      local reversed={}
      for i=#shape,1,-1 do reversed[#reversed+1]=shape[i] end
      return lr.transpose(loaded_shape(flat,reversed))
    end
    return loaded_shape(flat,shape)
  end

  local function file_reader(handle, prefix)
    return function(count)
      if prefix then
        local tag=prefix..read_exact(handle,count-#prefix)
        prefix=nil
        return tag
      end
      return read_exact(handle,count)
    end
  end

  local function read_file(handle,limit,prefix)
    return decode(file_reader(handle,prefix),function(dtype,count)
      return lr.fromfile(handle,{dtype=dtype,count=count})
    end,limit)
  end

  local function read_mapping(handle,limit,prefix,mode,filename)
    local dtype,shape,count,fortran=describe(file_reader(handle,prefix),limit)
    local start=assert(handle:seek(),"NPY mapping requires a seekable file")
    if dtype.itemsize==0 then error("NPY mapping requires a nonzero dtype item size",3) end
    if count>(math.maxinteger-start)//dtype.itemsize then
      error("NPY mapped payload exceeds native range",3)
    end
    local finish=start+count*dtype.itemsize
    local mapped=map_payload(handle,{dtype=dtype,shape=shape,offset=start,
        order=fortran and "F" or "C",mode=mode},filename)
    assert(handle:seek("set",finish))
    assert(handle:flush())
    return mapped
  end

  local function mapping_shape(value,dtype)
    if math.type(value)=="integer" then value={value} end
    if type(value)~="table" or #value>64 then
      error("a native NPY shape is required to create a mapping",3)
    end
    local size=#value
    for key in pairs(value) do
      if math.type(key)~="integer" or key<1 or key>size then
        error("NPY shape must be a contiguous dimension list",3)
      end
    end
    local shape={}
    local max=lr.dtype("intp").itemsize==4 and 0x7fffffff or math.maxinteger
    local span=dtype.itemsize
    if span==0 or span>max then error("NPY mapping requires a nonzero native dtype item size",3) end
    for i=1,size do
      local extent=rawget(value,i)
      if math.type(extent)~="integer" or extent<0 then
        error("NPY shape dimensions must be nonnegative integers",3)
      end
      local stride_extent=math.max(1,extent)
      if span>max//stride_extent then error("NPY mapped shape exceeds native range",3) end
      span=span*stride_extent
      shape[i]=extent
    end
    return shape,span,max
  end

  function lr.open_memmap(filename,options)
    if type(filename)~="string" then error("open_memmap requires an NPY path",2) end
    if options==nil then options={} end
    if type(options)~="table" then error("expected an NPY mapping options table",2) end
    for key in pairs(options) do
      if key~="mode" and key~="dtype" and key~="shape" and key~="order" and
         key~="version" and key~="max_header_size" then
        error("unknown NPY mapping option",2)
      end
    end
    local mode=options.mode
    if mode==nil then mode="r+" end
    if mode~="w+" then
      if mode~="r" and mode~="r+" and mode~="c" then error("invalid NPY mapping mode",2) end
      local limit=header_size_limit(options.max_header_size)
      local file <close> = open_file(filename,mode=="r+" and "r+b" or "rb")
      return read_mapping(file,limit,nil,mode,filename)
    end
    local dtype=lr.dtype(options.dtype)
    local shape,span,max=mapping_shape(options.shape,dtype)
    local order=options.order
    if order==nil then order="C" end
    if type(order)=="string" then order=order:upper() end
    if order~="C" and order~="F" then error("NPY mapping order must be C or F",2) end
    local header=header_bytes(dtype,shape,order=="F",header_version(options.version))
    if span>max-#header then error("NPY mapped file exceeds native range",2) end
    local file <close> = open_file(filename,"w+b")
    assert(file:write(header))
    return map_payload(file,{mode="r+",dtype=dtype,shape=shape,order=order,offset=#header},
        filename,true)
  end

  local function from_bytes(contents, limit)
    local offset=0
    local function read(count)
      if count>#contents-offset then error('truncated NPY stream',3) end
      local first=offset+1
      offset=offset+count
      return contents:sub(first,offset)
    end
    return decode(read,function(dtype,count)
      if count>(#contents-offset)//dtype.itemsize then
        error('truncated NPY array payload',3)
      end
      return lr.ndarray({count},{dtype=dtype,buffer=contents,offset=offset}):copy()
    end,limit)
  end

  local function encode(array)
    local header,fortran=make_header(array,1)
    return header,(fortran and lr.transpose(array) or array):tobytes()
  end

  return {magic=magic,open_file=open_file,load_limit=load_limit,read_file=read_file,
          from_bytes=from_bytes,encode=encode,read_mapping=read_mapping}
end
