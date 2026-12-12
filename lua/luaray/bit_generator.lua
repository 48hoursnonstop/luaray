return function(lr)
  local random = lr.random
  local default_rng = random.default_rng
  local philox = random._philox
  random._philox = nil
  local sfc64 = random._sfc64
  random._sfc64 = nil
  local pcg64dxsm = random._pcg64dxsm
  local register_factory = random._set_bit_generator_factory
  random._set_bit_generator_factory = nil
  random._pcg64dxsm = nil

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
    __name = "luaray.random.BitGenerator",
    __metatable = false,
    __index = function(self, key)
      if key == "state" then return generators[self]:_pcg64_state() end
      if key == "seed_seq" then return seed_sequence(generators[self]) end
      if (key == "advance" or key == "jumped") and generators[self]._algorithm == "SFC64" then return nil end
      return methods[key]
    end,
    __newindex = function(self, key, value)
      if key ~= "state" then error("bit generator fields are read-only", 2) end
      generators[self]:_pcg64_set_state(value)
    end,
  }

  register_factory(function(generator)
    local bitgen = setmetatable({}, metatable)
    generators[bitgen] = generator
    return bitgen
  end)

  local function new_bit_generator(factory, name, seed, ...)
    if select("#", ...) ~= 0 then error(name .. " accepts at most one seed", 3) end
    if generators[seed] or type(seed) == "userdata" then
      error(name .. " requires seed entropy or a SeedSequence", 3)
    end
    return factory(seed).bit_generator
  end

  function random.PCG64(seed, ...)
    return new_bit_generator(default_rng, "PCG64", seed, ...)
  end

  function random.PCG64DXSM(seed, ...)
    return new_bit_generator(pcg64dxsm, "PCG64DXSM", seed, ...)
  end

  function random.SFC64(seed, ...)
    return new_bit_generator(sfc64, "SFC64", seed, ...)
  end

  function random.Philox(seed, options, ...)
    if select("#", ...) ~= 0 or (options ~= nil and type(options) ~= "table") then
      error("Philox expects an optional seed and options table", 2)
    end
    if generators[seed] or type(seed) == "userdata" then error("invalid Philox seed", 2) end
    options = options or {}
    for key in pairs(options) do
      if key ~= "counter" and key ~= "key" then error("unknown Philox option", 2) end
    end
    return philox(seed,options.counter,options.key).bit_generator
  end

  function random.Generator(bitgen)
    local generator = generators[bitgen]
    if not generator then error("Generator requires a bit generator", 2) end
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
    local state = self.state
    local factory = state.bit_generator == "PCG64DXSM" and pcg64dxsm or default_rng
    if state.bit_generator == "Philox" then factory = philox end
    local generator = factory()
    local jumped = generator.bit_generator
    jumped.state = state
    generator:_pcg64_jump(jumps)
    return jumped
  end

  function methods:spawn(count)
    local children = generators[self]:spawn(count)
    for i, child in ipairs(children) do children[i] = child.bit_generator end
    return children
  end
end
