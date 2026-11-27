return function(lr)
  local iterator=lr._iterator
  local attach_nested=lr._nested_attach
  lr._iterator=nil
  lr._nested_attach=nil

  local function sequence(value,name)
    if type(value)~='table' then error(name..' must be a sequence',3) end
    local length=rawlen(value)
    for key in next,value do
      if math.type(key)~='integer' or key<1 or key>length then
        error(name..' must be a dense sequence',3)
      end
    end
    for i=1,length do
      if rawget(value,i)==nil then error(name..' must be a dense sequence',3) end
    end
    return value
  end

  local function permissions(input,count)
    if input==nil then input={'readonly'} end
    local flags=sequence(input,'op_flags')
    local per_operand=type(flags[1])=='table'
    if per_operand and #flags~=count then error('op_flags must match the number of operands',3) end
    local result={}
    for i=1,count do
      result[i]=per_operand and sequence(flags[i],'operand flags') or flags
    end
    return result
  end

  local function operand_axes(input,count)
    if input==nil then return nil end
    local maps=sequence(input,'op_axes')
    if #maps~=count then error('op_axes must match the number of operands',3) end
    local mapped=false
    for _,axes in ipairs(maps) do
      if axes~=false then
        sequence(axes,'operand axis mapping')
        mapped=true
      end
    end
    if not mapped then error('op_axes requires at least one explicit axis mapping',3) end
    return maps
  end

  function lr.nditer(input,options)
    if input==nil then error('nditer requires operands',2) end
    if options==nil then options={} end
    if type(options)~='table' then error('nditer options must be a table',2) end
    for key in pairs(options) do
      if key~='order' and key~='flags' and key~='op_flags' and key~='op_axes' and
          key~='itershape' and key~='op_dtypes' and key~='casting' and key~='buffersize' then
        error('unsupported nditer option',2)
      end
    end
    local inputs=type(input)=='table' and sequence(input,'operands') or {input}
    if #inputs<1 or #inputs>64 then error('nditer requires one to 64 operands',2) end
    local flags=sequence(options.flags==nil and {} or options.flags,'iterator flags')
    local use_common=false
    for _,flag in ipairs(flags) do if flag=='common_dtype' then use_common=true end end
    local op_flags=permissions(options.op_flags,#inputs)
    local maps=operand_axes(options.op_axes,#inputs)
    local shape=options.itershape
    if shape~=nil then
      sequence(shape,'itershape')
      for _,length in ipairs(shape) do
        if math.type(length)~='integer' then error('itershape requires integer dimensions',2) end
      end
    end
    local requested=options.op_dtypes
    if requested~=nil and #sequence(requested,'op_dtypes')~=#inputs then
      error('op_dtypes must match the number of operands',2)
    end
    local order=options.order==nil and 'K' or options.order
    if type(order)~='string' then error('nditer order must be a string',2) end
    local casting=options.casting==nil and 'safe' or options.casting
    if type(casting)~='string' then error('nditer casting must be a string',2) end
    local buffersize=options.buffersize==nil and 0 or options.buffersize
    if math.type(buffersize)~='integer' then error('nditer buffer size must be a Lua integer',2) end
    local arrays,dtypes,readable,missing,promote={},{},{},{},{}
    for i,operand in ipairs(inputs) do
      local array=type(operand)=='userdata' and operand.ndim~=nil
      local allocate,writeonly=false,false
      for _,flag in ipairs(op_flags[i]) do
        if flag=='allocate' then allocate=true end
        if flag=='writeonly' then writeonly=true end
      end
      local absent=operand==false and allocate
      if not array and not absent then
        for _,flag in ipairs(op_flags[i]) do
          if flag=='readwrite' or flag=='writeonly' then error('writable iterator operands require ndarrays',2) end
        end
      end
      local dtype=requested and requested[i] or false
      if dtype then dtype=lr.dtype(dtype) end
      if absent then
        arrays[i]=false
        if not dtype then missing[#missing+1]=i end
        if dtype and use_common then promote[#promote+1]=dtype end
      else
        arrays[i]=lr.asanyarray(operand)
        local effective=dtype or lr.dtype(arrays[i].dtype)
        if not writeonly then readable[#readable+1]=effective end
        if use_common then promote[#promote+1]=effective end
      end
      dtypes[i]=dtype
    end
    if use_common then
      if #promote==0 then error('cannot infer a common iterator dtype',2) end
      local common=lr.result_type(table.unpack(promote))
      for i=1,#inputs do dtypes[i]=common end
    elseif #missing>0 then
      if #readable==0 then error('cannot infer dtype for allocated iterator output',2) end
      local common=lr.result_type(table.unpack(readable))
      for _,i in ipairs(missing) do dtypes[i]=common end
    end
    return iterator(arrays,order:upper(),flags,op_flags,maps,shape,dtypes,casting,buffersize)
  end

  function lr.nested_iters(input,axis_groups,options)
    local groups=sequence(axis_groups,'nested axis groups')
    if #groups<2 or #groups>64 then error('provide two to 64 nested axis groups',2) end
    if options==nil then options={} end
    if type(options)~='table' then error('nested iterator options must be a table',2) end
    for key in pairs(options) do
      if key~='order' and key~='flags' and key~='op_flags' and key~='op_dtypes' and
          key~='casting' and key~='buffersize' then
        error('unsupported nested iterator option',2)
      end
    end
    if input==nil then error('nested iteration requires operands',2) end
    local operands=type(input)=='table' and sequence(input,'operands') or {input}
    if #operands<1 or #operands>64 then error('provide one to 64 operands',2) end
    local op_flags=permissions(options.op_flags,#operands)
    local write=false
    for i,mode in ipairs(op_flags) do
      for _,flag in ipairs(mode) do
        if flag=='readwrite' or flag=='writeonly' then
          if type(operands[i])~='userdata' or operands[i].ndim==nil then
            error('writable nested operands require ndarrays',2)
          end
          write=true
        elseif flag~='readonly' and flag~='aligned' and flag~='no_broadcast' and
            flag~='contig' and flag~='nbo' then
          error('unsupported nested operand flag',2)
        end
      end
    end
    local arrays={}
    for i,operand in ipairs(operands) do arrays[i]=lr.asanyarray(operand) end
    local flags=sequence(options.flags==nil and {} or options.flags,'iterator flags')
    local outer_flags,buffered={},false
    for _,flag in ipairs(flags) do
      if write and flag=='copy_if_overlap' then
        error('nested writable operands currently require direct storage',2)
      end
      if flag=='buffered' then buffered=true end
      if flag~='external_loop' and flag~='buffered' and flag~='grow_inner' and
          flag~='delay_bufalloc' then
        outer_flags[#outer_flags+1]=flag
      end
    end
    local outer_op_flags=op_flags
    if buffered then
      outer_op_flags={}
      for i,mode in ipairs(op_flags) do
        local outer_mode={}
        for _,flag in ipairs(mode) do
          if flag~='aligned' and flag~='contig' and flag~='nbo' then
            outer_mode[#outer_mode+1]=flag
          end
        end
        outer_op_flags[i]=outer_mode
      end
    end
    local seen,levels={},{}
    for level,group in ipairs(groups) do
      local mapping,maps={},{}
      for i,axis in ipairs(sequence(group,'nested axis group')) do
        if math.type(axis)~='integer' or axis<1 or axis>64 or seen[axis] then
          error('nested axes must be distinct positive integers',2)
        end
        mapping[i]=axis
        seen[axis]=true
      end
      for i=1,#arrays do maps[i]=mapping end
      local leaf=level==#groups
      levels[level]=lr.nditer(arrays,{
        order=options.order,
        flags=leaf and flags or outer_flags,
        op_flags=leaf and op_flags or outer_op_flags,
        op_dtypes=leaf and options.op_dtypes or nil,
        casting=leaf and options.casting or nil,
        buffersize=leaf and options.buffersize or nil,
        op_axes=maps
      })
    end
    attach_nested(levels)
    return table.unpack(levels)
  end
end
