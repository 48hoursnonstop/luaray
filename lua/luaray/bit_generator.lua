return function(lr)
  local random = lr.random
  local default_rng = random.default_rng
  local register_factory = random._set_bit_generator_factory
  random._set_bit_generator_factory = nil

  local generators = setmetatable({}, {__mode = "k"})
  local methods = {}
  local function seed_sequence(generator)
    local entropy, key, spawned = generator:_seed_identity()
    if key == nil then return entropy end
    local sequence = random.SeedSequence(entropy, {
      spawn_key = key, n_children_spawned = spawned
    })
    generator:_attach_seed(sequence)
    return sequence
  end

  local metatable = {
    __name = "luaray.random.PCG64",
    __metatable = false,
    __index = function(self, key)
      if key == "state" then return generators[self]:_pcg64_state() end
      if key == "seed_seq" then return seed_sequence(generators[self]) end
      return methods[key]
    end,
    __newindex = function(self, key, value)
      if key ~= "state" then error("PCG64 fields are read-only", 2) end
      generators[self]:_pcg64_set_state(value)
    end,
  }

  register_factory(function(generator)
    local bitgen = setmetatable({}, metatable)
    generators[bitgen] = generator
    return bitgen
  end)

  function random.PCG64(seed, ...)
    if select("#", ...) ~= 0 then error("PCG64 accepts at most one seed", 2) end
    if generators[seed] or type(seed) == "userdata" then
      error("PCG64 requires seed entropy or a SeedSequence", 2)
    end
    return default_rng(seed).bit_generator
  end

  function random.Generator(bitgen)
    local generator = generators[bitgen]
    if not generator then error("Generator requires a PCG64 bit generator", 2) end
    return generator
  end

  function random.default_rng(seed, ...)
    if select("#", ...) ~= 0 then error("default_rng accepts at most one seed", 2) end
    return generators[seed] or default_rng(seed)
  end

  function methods:random_raw(size, output)
    return generators[self]:_random_raw(size, output)
  end

  function methods:raw_hex()
    return generators[self]:raw_hex()
  end

  function methods:advance(delta)
    generators[self]:_pcg64_advance(delta)
    return self
  end

  function methods:jumped(jumps)
    local generator = default_rng()
    local jumped = generator.bit_generator
    jumped.state = self.state
    generator:_pcg64_jump(jumps)
    return jumped
  end

  function methods:spawn(count)
    local children = generators[self]:spawn(count)
    for i, child in ipairs(children) do children[i] = child.bit_generator end
    return children
  end
end
