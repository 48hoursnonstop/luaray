-- The contraction cost model and candidate ordering follow NumPy 2.5.5
-- numpy/_core/einsumfunc.py. The public path has Lua operand positions.

local function positions(n)
  local result = {}
  for i = 1, n do result[i] = i end
  return result
end

local function keys(mask)
  local n = 0
  while mask ~= 0 do
    mask = mask & (mask - 1)
    n = n + 1
  end
  return n
end

local function size(labels, dims)
  local result = 1.0
  for axis, dim in ipairs(dims) do
    if labels & (1 << (axis - 1)) ~= 0 then
      if dim == 0 then return 0 end
      result = result * dim
    end
  end
  return result
end

local function flop_count(contracted, result, count, dims)
  return size(contracted, dims) * (math.max(1, count - 1) + (contracted ~= result and 1 or 0))
end

local function dimensions(arrays, maps)
  local inputs, dims = {}, {}
  for i, map in ipairs(maps) do
    local mask, operand = 0, {}
    local shape = arrays[i].shape
    for j, axis in ipairs(map) do
      local dim = shape[j]
      if operand[axis] and dim ~= operand[axis] then
        error("repeated einsum labels require equal dimensions", 3)
      end
      operand[axis] = dim
      local old = dims[axis]
      if old == nil or old == 1 then
        dims[axis] = dim
      elseif dim ~= 1 and dim ~= old then
        error("einsum label dimensions cannot broadcast", 3)
      end
      mask = mask | (1 << (axis - 1))
    end
    inputs[i] = mask
  end
  return inputs, dims
end

local function contract(inputs, output, selected)
  local remaining, kept, used = {}, output, 0
  local chosen = {}
  for _, i in ipairs(selected) do chosen[i] = true end
  for i, labels in ipairs(inputs) do
    if chosen[i] then
      used = used | labels
    else
      kept = kept | labels
      remaining[#remaining + 1] = labels
    end
  end
  local result = used & kept
  remaining[#remaining + 1] = result
  return remaining, result, used
end

local function candidate(inputs, output, dims, step, limit)
  local remaining, result, used = contract(inputs, output, step)
  local count = size(result, dims)
  if count > limit then return nil end
  local removed = size(inputs[step[1]], dims) + size(inputs[step[2]], dims) - count
  local flops = flop_count(used, result, 2, dims)
  return {step = step, remaining = remaining, removed = removed, flops = flops}
end

local function greedy(inputs, output, dims, limit)
  local _, result, used = contract(inputs, output, positions(#inputs))
  local naive = flop_count(used, result, #inputs, dims)
  local path, known, spent, from = {}, {}, 0, 2
  while #inputs > 1 do
    for i = 1, #inputs - 1 do
      for j = math.max(from, i + 1), #inputs do
        if inputs[i] & inputs[j] ~= 0 then
          local entry = candidate(inputs, output, dims, {i, j}, limit)
          if entry and spent + entry.flops <= naive then known[#known + 1] = entry end
        end
      end
    end
    if #known == 0 then
      for i = 1, #inputs - 1 do
        for j = i + 1, #inputs do
          local entry = candidate(inputs, output, dims, {i, j}, limit)
          if entry and spent + entry.flops <= naive then known[#known + 1] = entry end
        end
      end
    end
    local best
    for _, entry in ipairs(known) do
      if not best or entry.removed > best.removed
          or entry.removed == best.removed and entry.flops < best.flops then
        best = entry
      end
    end
    if not best then
      path[#path + 1] = positions(#inputs)
      break
    end
    local left, right = best.step[1], best.step[2]
    path[#path + 1] = best.step
    spent, inputs = spent + best.flops, best.remaining

    local retained = {}
    for _, entry in ipairs(known) do
      local i, j = entry.step[1], entry.step[2]
      if i ~= left and i ~= right and j ~= left and j ~= right then
        local x = i - (i > left and 1 or 0) - (i > right and 1 or 0)
        local y = j - (j > left and 1 or 0) - (j > right and 1 or 0)
        entry.step = {x, y}
        entry.remaining = contract(inputs, output, entry.step)
        retained[#retained + 1] = entry
      end
    end
    known, from = retained, #inputs
  end
  return path
end

local function optimal(inputs, output, dims, limit)
  if #inputs > 7 then error("optimal einsum planning supports at most seven operands", 3) end
  local best, best_cost, partial = {}, 0, {}
  local function search(remaining, cost)
    local depth = #partial
    if depth > #best or depth == #best and cost < best_cost then
      best, best_cost = {table.unpack(partial)}, cost
    end
    for i = 1, #remaining - 1 do
      for j = i + 1, #remaining do
        local entry = candidate(remaining, output, dims, {i, j}, limit)
        if entry then
          partial[depth + 1] = entry.step
          search(entry.remaining, cost + entry.flops)
          partial[depth + 1] = nil
        end
      end
    end
  end
  search(inputs, 0)
  if #best < #inputs - 1 then best[#best + 1] = positions(#inputs - #best) end
  return best
end

local function optimize_options(optimize, default_limit)
  local method, limit = optimize, default_limit
  if type(optimize) == "table" then
    if optimize[1] == "einsum_path" then return "explicit", limit end
    method, limit = optimize[1], optimize[2]
    if #optimize ~= 2 or type(limit) ~= "number" or limit ~= limit
        or limit == math.huge or limit == -math.huge then
      error("einsum optimizer memory limit must be a finite element count", 3)
    end
    limit = math.modf(limit)
  end
  if method == true then method = "greedy" end
  if method ~= false and method ~= "greedy" and method ~= "optimal" then
    error("unknown einsum optimizer", 3)
  end
  return method, limit
end

local function validate_step(step, n)
  if type(step) ~= "table" or #step == 0 then error("empty einsum contraction step", 3) end
  local seen = {}
  for i in pairs(step) do
    if math.type(i) ~= "integer" or i < 1 or i > #step then
      error("einsum contraction step must be a contiguous list", 3)
    end
  end
  for i = 1, #step do
    local index = step[i]
    if math.type(index) ~= "integer" or index < 1 or index > n or seen[index] then
      error("invalid operand position in einsum path", 3)
    end
    seen[index] = true
  end
end

return function(arrays, maps, ordered, output_rank, optimize)
  local inputs, dims = dimensions(arrays, maps)
  local output = (1 << output_rank) - 1
  local unique, limit = 0, size(output, dims)
  for _, map in ipairs(maps) do
    local count = 1.0
    for _, label in ipairs(map) do count = count * dims[label] end
    limit = math.max(limit, count)
  end
  for _, labels in ipairs(inputs) do unique = unique + keys(labels) end
  local method, memory_limit = optimize_options(optimize, limit)
  local steps
  if method == "explicit" then
    steps = {}
    for i in pairs(optimize) do
      if math.type(i) ~= "integer" or i < 1 or i > #optimize then
        error("explicit einsum path must be a contiguous list", 3)
      end
    end
    for i = 2, #optimize do
      if optimize[i] == nil then error("explicit einsum path must be a contiguous list", 3) end
      steps[i - 1] = optimize[i]
    end
  elseif method == false or #inputs <= 2 or output_rank == #ordered then
    steps = {positions(#inputs)}
  elseif method == "greedy" then
    steps = greedy(inputs, output, dims, memory_limit)
  else
    steps = optimal(inputs, output, dims, memory_limit)
  end

  local path, details, output_maps = {"einsum_path"}, {}, {}
  local flops, scaling, largest = 1, 0, 0
  for index, step in ipairs(steps) do
    validate_step(step, #inputs)
    local remaining, result, used = contract(inputs, output, step)
    local count = size(result, dims)
    local cost = flop_count(used, result, #step, dims)
    local rank = keys(used)
    local axes = {}
    for axis = 1, #ordered do
      if result & (1 << (axis - 1)) ~= 0 then axes[#axes + 1] = axis end
    end
    if index ~= #steps then
      table.sort(axes, function(a, b)
        if dims[a] ~= dims[b] then return dims[a] < dims[b] end
        return ordered[a] < ordered[b]
      end)
    end
    output_maps[index] = axes
    path[#path + 1] = {table.unpack(step)}
    details[#details + 1] = {flops = cost, scaling = rank, elements = count}
    flops, scaling, largest = flops + cost, math.max(scaling, rank), math.max(largest, count)
    inputs = remaining
  end
  if #steps == 0 or #inputs ~= 1 then error("einsum path must contract to a single operand", 3) end
  local naive = size((1 << #ordered) - 1, dims)
      * (math.max(1, #arrays - 1) + (unique > #ordered and 1 or 0))
  return path, {
    naive_flops = naive,
    optimized_flops = flops,
    naive_scaling = #ordered,
    optimized_scaling = scaling,
    largest_intermediate = largest,
    speedup = naive / flops,
    steps = details,
  }, output_maps
end
