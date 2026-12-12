-- Generalized ufuncs contract trailing dimensions in the C product kernel.
-- Move explicitly named core axes to those positions as views, retaining
-- the order of the batch axes. NumPy applies output order before remapping.
local signatures = {
  matmul = "(n?,k),(k,m?)->(n?,m?)", matvec = "(m,n),(n)->(m)",
  vecmat = "(n),(n,m)->(m)", vecdot = "(n),(n)->()",
}
local options = {axis=true, axes=true, keepdims=true, dtype=true, casting=true,
                 order=true, out=true, signature=true, sig=true}

local function axis_list(axes, count)
  if count == 1 and type(axes) == "number" then axes = {axes} end
  if type(axes) ~= "table" or #axes ~= count then
    error("expected "..count.." core axes")
  end
  local tail = {}
  for i=1,count do
    if math.type(axes[i]) ~= "integer" or axes[i] == 0 then
      error("core axes must be nonzero integers")
    end
    tail[i] = i - count - 1
  end
  return axes, tail
end

return function(lr)
  -- Matrix products have the same homogeneous numeric loops as multiply.
  -- Date and duration multiplication loops do not apply to contractions.
  local types = {}
  for _,sig in ipairs(lr._ufunc_info("multiply").types) do
    if sig:sub(1,1) == sig:sub(2,2) and sig:sub(1,1) == sig:sub(-1) then
      types[#types+1] = sig
    end
  end
  local function resolve(dtypes, opts)
    local result = lr._ufunc_resolve_dtypes("multiply", dtypes, opts)
    local dt = result[3]
    if not dt.kind:match("^[biufc]$") or result[1] ~= dt or result[2] ~= dt then
      error("no numeric matrix product loop for these operands")
    end
    return result
  end
  local function info(name)
    if signatures[name] then
      return {name=name, __name__=name, signature=signatures[name],
              nin=2, nout=1, nargs=3, types=types, ntypes=#types}
    end
  end

  local function remap(x, axes, count, reverse)
    local source, tail = axis_list(axes, count)
    if count == 0 then return x end
    if reverse then return lr.moveaxis(x, tail, source) end
    return lr.moveaxis(x, source, tail)
  end

  local function product(name, native, a, b, opts)
    for key in pairs(opts) do
      if not options[key] then error("unknown "..name.." option "..tostring(key)) end
    end
    if opts.axis ~= nil and opts.axes ~= nil then error("choose axis or axes") end
    if name ~= "vecdot" and (opts.axis ~= nil or opts.keepdims ~= nil) then
      error("only vecdot accepts axis or keepdims")
    end
    if opts.keepdims ~= nil and type(opts.keepdims) ~= "boolean" then
      error("keepdims must be boolean")
    end
    local order = opts.order
    if order == nil then order = "K" end
    if type(order) ~= "string" or not order:match("^[KkCcFfAa]$") then
      error("order must be K, C, F or A")
    end
    order = order:upper()
    a, b = lr.asanyarray(a), lr.asanyarray(b)
    local left = (name == "matvec" or (name == "matmul" and a.ndim ~= 1)) and 2 or 1
    local right = (name == "vecmat" or (name == "matmul" and b.ndim ~= 1)) and 2 or 1
    local nout = opts.keepdims and 1 or left + right - 2
    local axes = opts.axes
    if opts.axis ~= nil then
      axes = {opts.axis, opts.axis, opts.keepdims and opts.axis or {}}
    end
    local dest_axes
    if axes ~= nil then
      if type(axes) ~= "table" or (#axes ~= 3 and not (name=="vecdot" and #axes==2)) then
        error("axes must specify both inputs and the output")
      end
      a, b = remap(a, axes[1], left), remap(b, axes[2], right)
      dest_axes = axes[3]
      if dest_axes ~= nil then axis_list(dest_axes,nout) end
    end

    local out = opts.out
    if out ~= nil and (type(out) ~= "userdata" or not out.ndim) then
      error("out must be an ndarray")
    end
    if opts.dtype ~= nil and (opts.sig ~= nil or opts.signature ~= nil) then
      error("choose dtype or signature")
    end
    local cfg = {casting=opts.casting, signature=opts.signature, sig=opts.sig}
    if opts.dtype ~= nil then cfg.signature = {opts.dtype,opts.dtype,opts.dtype} end
    local dt = resolve({a.dtype,b.dtype,out and out.dtype},cfg)[3]
    if order == "A" then
      order = a.flags.f_contiguous and b.flags.f_contiguous and "F" or "C"
    end
    if lr.dtype(a.dtype) ~= dt then a = lr.astype(a,dt) end
    if lr.dtype(b.dtype) ~= dt then b = lr.astype(b,dt) end

    if out then
      local target = out
      if dest_axes ~= nil then target = remap(out, dest_axes, nout) end
      if opts.keepdims then
        if target.shape[target.ndim] ~= 1 then error("expected a singleton output axis") end
        target = lr.squeeze(target,-1)
      end
      if opts.casting == "unsafe" and not lr.can_cast(dt,target.dtype,"same_kind") then
        local temp = lr.empty(target.shape,dt)
        native(a,b,temp)
        lr.copyto(target,temp,"unsafe")
      else
        native(a,b,target)
      end
      return out
    end

    local result
    if opts.keepdims and a.ndim == 1 and b.ndim == 1 then
      -- Preserve the computation dtype even when a scalar would lose bits.
      result = lr.empty({1},dt)
      native(a,b,lr.squeeze(result,-1))
    else
      result = native(a,b)
      if opts.keepdims then result = lr.expand_dims(result,-1) end
    end
    if nout == 0 and math.max(a.ndim-left,b.ndim-right) == 0 then return result end
    -- Both flags can hold for a single non-unit axis. asfortranarray
    -- would then preserve the C strides on singleton axes.
    if order == "F" and result.ndim > 1 and result.size > 1
        and result.flags.c_contiguous and result.flags.f_contiguous then
      result = lr.copy(result, order)
    elseif order == "F" then result = lr.asfortranarray(result)
    elseif order == "C" then result = lr.ascontiguousarray(result) end
    if dest_axes ~= nil then result = remap(result, dest_axes, nout, true) end
    -- A remapped output still owns the product, including singleton strides.
    -- Construct the same dense layout instead of returning a borrowed view.
    if not result.flags.owndata then
      local owned = lr.ndarray(result.shape,{dtype=dt,strides=result.strides})
      lr.copyto(owned,result,"no")
      return owned
    end
    return result
  end

  for name in pairs(signatures) do
    local native = lr[name]
    lr[name] = function(a,b,opts,...)
      if select("#",...) ~= 0 then error("expected two operands and optional product options") end
      if type(opts) ~= "table" then return native(a,b,opts) end
      local first = next(opts)
      if not first or (first == "out" and not next(opts,first)) then
        return native(a,b,opts)
      end
      return product(name,native,a,b,opts)
    end
  end
  return info, resolve
end
