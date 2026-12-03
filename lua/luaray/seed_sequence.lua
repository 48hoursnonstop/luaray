local max_children = 1 << 32

local function snapshot(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = v end
  return copy
end

return function(lr)
  local random = lr.random
  local system_words, make_pool, generate = random._seed_system_words,
      random._seed_pool, random._seed_generate
  random._seed_system_words, random._seed_pool, random._seed_generate = nil, nil, nil
  local states = setmetatable({}, {__mode = "k"})
  local methods = {}
  local metatable = {
    __name = "luaray.random.SeedSequence",
    __metatable = false,
    __index = function(self, key)
      local state = states[self]
      if key == "entropy" or key == "spawn_key" then return snapshot(state[key]) end
      return methods[key] or state[key]
    end,
    __newindex = function() error("SeedSequence fields are read-only", 2) end,
  }

  local function create(entropy, key, pool_size, spawned)
    local sequence = setmetatable({}, metatable)
    states[sequence] = {
      entropy = entropy,
      spawn_key = key,
      n_children_spawned = spawned,
      pool_size = pool_size,
      pool = make_pool(entropy, key, pool_size),
    }
    return sequence
  end

  function random.SeedSequence(entropy, options)
    if options == nil then options = {} end
    if type(options) ~= "table" then error("SeedSequence options must be a table", 2) end
    for key in pairs(options) do
      if key ~= "spawn_key" and key ~= "pool_size" and key ~= "n_children_spawned" then
        error("unknown SeedSequence option", 2)
      end
    end
    local key = options.spawn_key
    if key == nil then key = {} end
    if type(key) ~= "table" then error("SeedSequence spawn_key must be a list", 2) end
    local pool_size = options.pool_size
    if pool_size == nil then pool_size = 4 end
    if math.type(pool_size) ~= "integer" or pool_size < 4 then
      error("SeedSequence pool_size must be an integer of at least four", 2)
    end
    local spawned = options.n_children_spawned
    if spawned == nil then spawned = 0 end
    if math.type(spawned) ~= "integer" or spawned < 0 or spawned > max_children then
      error("SeedSequence child counter is outside the uint32 key range", 2)
    end
    if entropy == nil then entropy = system_words(pool_size) end
    return create(snapshot(entropy), snapshot(key), pool_size, spawned)
  end

  function methods:generate_state(count, dtype)
    if math.type(count) ~= "integer" or count < 0 then
      error("generate_state requires a nonnegative integer count", 2)
    end
    return generate(states[self].pool, count, dtype)
  end

  function methods:spawn(count)
    local state = states[self]
    local spawned = state.n_children_spawned
    if math.type(count) ~= "integer" or count < 0 or count > max_children - spawned then
      error("SeedSequence spawn count exceeds the available uint32 keys", 2)
    end
    local children = {}
    for i = 1, count do
      local key = snapshot(state.spawn_key)
      key[#key + 1] = spawned + i - 1
      children[i] = create(state.entropy, key, state.pool_size, 0)
    end
    state.n_children_spawned = spawned + count
    return children
  end
end
