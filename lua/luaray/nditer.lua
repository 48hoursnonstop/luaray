return function(lr)
  local iterator=lr._iterator
  lr._iterator=nil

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

  function lr.nditer(input,options)
    if input==nil then error('nditer requires operands',2) end
    if options==nil then options={} end
    if type(options)~='table' then error('nditer options must be a table',2) end
    for key in pairs(options) do
      if key~='order' and key~='flags' and key~='op_flags' then error('unsupported nditer option',2) end
    end
    local inputs=type(input)=='table' and sequence(input,'operands') or {input}
    if #inputs<1 or #inputs>64 then error('nditer requires one to 64 operands',2) end
    local flags=sequence(options.flags==nil and {} or options.flags,'iterator flags')
    local op_flags=permissions(options.op_flags,#inputs)
    local order=options.order==nil and 'K' or options.order
    if type(order)~='string' then error('nditer order must be a string',2) end
    local arrays={}
    for i,operand in ipairs(inputs) do
      local array=type(operand)=='userdata' and operand.ndim~=nil
      for _,flag in ipairs(op_flags[i]) do
        if not array and (flag=='readwrite' or flag=='writeonly') then
          error('writable iterator operands require ndarrays',2)
        end
      end
      arrays[i]=lr.asanyarray(operand)
    end
    return iterator(arrays,order:upper(),flags,op_flags)
  end
end
