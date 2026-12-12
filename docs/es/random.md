---
docs_examples: true
---
# Generadores aleatorios

Crea un generador PCG64 con `lr.random.default_rng(seed)`. Cada generador
mantiene su propio estado. Usa la misma semilla y repite las llamadas para
reproducir la secuencia en la misma versión de LuaRay. Los métodos del
generador usan la sintaxis `:` de Lua.

```lua
local lr = require("luaray")
local rng = lr.random.default_rng(42)
local samples = rng:random({2, 3})
local replay = lr.random.default_rng(42)
assert(lr.array_equal(samples, replay:random({2, 3})))
```

Usa un entero Lua no negativo o una lista de esos enteros como semilla.
LuaRay separa cada entero en palabras de 32 bits cuando hace falta
y mezcla toda la secuencia. El generador conserva una copia de la
entropía para sus hijos.

```lua
local mixed = lr.random.default_rng({0, 5, 4294967297, 7, 2})
assert(mixed:raw_hex() == "ec9d7381db6e94d4")
```

## Muestreo de Poisson

`rng:poisson(lam, size)` acepta valores finitos de `lam` entre 0 y
`1e12`, inclusive. Para reproducir secuencias, usa NumPy 2.5.5 como
referencia. NumPy 2.6.0rc1 cambia el cálculo de probabilidades para
medias grandes, lo que también puede alterar `negative_binomial`.

## Crear generadores hijos

`rng:spawn(count)` devuelve una lista Lua de generadores independientes
con el algoritmo de origen. Las llamadas sucesivas toman claves de hijo consecutivas
y cada hijo puede crear sus propios generadores. Crear hijos conserva
la posición de muestreo del padre. Usa `rng:reseed(seed)` para empezar
un árbol y una secuencia nuevos.

```lua
local parent = lr.random.default_rng(42)
local children = parent:spawn(2)
assert(children[1]:raw_hex() == "eaafbebf7f55d256")
assert(children[2]:raw_hex() == "77ad79cb131f4097")
assert(parent:raw_hex() == lr.random.default_rng(42):raw_hex())
```

## Construir una SeedSequence

`lr.random.SeedSequence(entropy, options)` expone el pool de entropía
y genera palabras de estado reproducibles. Acepta un entero de semilla,
una lista de enteros no negativos o entropía del sistema operativo
si omites el argumento. Las opciones incluyen `pool_size`,
`spawn_key` y `n_children_spawned`. `:generate_state(count, dtype)`
devuelve palabras uint32 por defecto y también admite `"uint64"`.
`:spawn(count)` amplía la clave y devuelve secuencias hijas.

```lua
local seq = lr.random.SeedSequence(42)
assert(lr.array_equal(seq:generate_state(4),
    {3444837047, 2669555309, 2046530742, 3581440988}))
local child = seq:spawn(1)[1]
assert(child.spawn_key[1] == 0)
```

Pasa una SeedSequence a `lr.random.default_rng` o `rng:reseed` para
usar su pool actual. Los generadores construidos a partir de una
misma secuencia empiezan en la misma posición de muestreo y
comparten su contador de hijos. Si pasas un generador a
`default_rng`, recuperas ese mismo generador.

```lua
local seq = lr.random.SeedSequence(42)
local rng = lr.random.default_rng(seq)
assert(rng:raw_hex() == lr.random.default_rng(42):raw_hex())
seq:spawn(1)
assert(rng:spawn(1)[1]:raw_hex() == "77ad79cb131f4097")
assert(seq.n_children_spawned == 2)
```

## Obtener valores crudos de PCG64

`lr.random.PCG64(seed)` crea un generador de bits. Usa
`lr.random.Generator(bits)` o `lr.random.default_rng(bits)`
para muestrear de la misma secuencia. Cada secuencia de
LuaRay tiene un objeto generador, disponible mediante ambos
constructores. `rng.bit_generator` devuelve el generador de bits.

`bits:random_raw(size, output)` devuelve un ndarray uint64.
Al omitir el tamaño, devuelve un array de rango cero que conserva
los 64 bits. Pasa `false` como segundo argumento para descartar
las muestras pedidas. Los valores crudos conservan la palabra
uint32 almacenada para el muestreo float32.

```lua
local bits = lr.random.PCG64(42)
local rng = lr.random.Generator(bits)
assert(rng.bit_generator == bits)
local raw = bits:random_raw({2, 3})
assert(raw.dtype == "uint64" and raw.size == 6)
```

Lee y asigna `bits.state` para guardar y restaurar la secuencia.
Los campos anidados `state.state` y `state.inc` son cadenas
hexadecimales de 32 dígitos que conservan los 128 bits. La tabla
también contiene `bit_generator`, `has_uint32` y `uinteger`
para representar la muestra almacenada.

`:advance(delta)` admite un entero Lua con signo o una cadena
hexadecimal como `"0x10000000000000000"`. Un signo menos retrocede
esa distancia. Avanzar restablece la palabra uint32 almacenada.

```lua
local bits = lr.random.PCG64(42)
local saved = bits.state
local word = bits:raw_hex()
bits.state = saved
assert(bits:raw_hex() == word)
bits:advance(-1)
assert(bits:raw_hex() == word)
```

Usa `bits:jumped(jumps)` para crear un generador de bits avanzado por
la distancia de salto de PCG64. El valor predeterminado es un salto.
El método acepta los mismos formatos enteros y hexadecimales que
`:advance()`. Conserva la posición de muestreo y la palabra
almacenada del generador original.

Usa `bits.seed_seq` para consultar la SeedSequence asociada. Su
contador refleja los hijos creados desde cualquiera de los dos
objetos. Leer la propiedad conserva el estado numérico y la palabra
almacenada del generador de bits.

```lua
local bits = lr.random.PCG64(42)
local seq = bits.seed_seq
bits:spawn(2)
assert(seq.entropy == 42 and seq.n_children_spawned == 2)
```

### PCG64DXSM

`lr.random.PCG64DXSM(seed)` selecciona la función de salida DXSM y
un multiplicador de 64 bits para avanzar. Ambas clases aceptan los
mismos formatos de semilla y ofrecen los métodos de esta sección.
Los saltos y las secuencias hijas conservan el algoritmo de origen.
Restaura cada estado en un generador de la clase correspondiente.

```lua
local bits = lr.random.PCG64DXSM(42)
assert(bits.state.bit_generator == "PCG64DXSM")
assert(bits:raw_hex() == "ab1c50338e63481d")
```

## Usar SFC64

`lr.random.SFC64(seed)` selecciona el generador Small Fast Chaotic. Una
semilla o una `SeedSequence` inicializa tres palabras y un contador. Después
se ejecutan doce pasos iniciales. Guarda el estado completo para reproducir
una secuencia que mezcle varios tipos de muestras.

```lua
local lr = require("luaray")
local bits = lr.random.SFC64(42)
local rng = lr.random.Generator(bits)
assert(bits:raw_hex() == "87a9e37f3ed2c19d")
rng:random(1, "float32")
local snapshot = bits.state
local sample = rng:random(5, "float32")
bits.state = snapshot
assert(lr.array_equal(sample, rng:random(5, "float32")))
```

La copia incluye el array `uint64` de cuatro palabras `state.state` y los
campos `has_uint32` y `uinteger` para los 32 bits reservados. Los cambios en
la copia solo afectan al generador cuando vuelves a asignarla. Usa
`bits:spawn(n)` para crear flujos hijos. SFC64 carece de avance directo y
saltos. Descartar datos con `bits:random_raw(n, false)` tarda un tiempo
proporcional a `n`.

## Reproducir una secuencia de Philox

Philox genera cuatro palabras de 64 bits por cada incremento del contador.
Guarda `bits.state` para retomar una secuencia a mitad de un bloque. El
estado también conserva la mitad pendiente de una palabra después de un
número impar de extracciones de 32 bits.

```lua
local bits = lr.random.Philox(42)
local rng = lr.random.Generator(bits)
rng:random(1, "float32")
local saved = bits.state
local draws = rng:random(7, "float32")
bits.state = saved
assert(lr.array_equal(draws, rng:random(7, "float32")))

local keyed = lr.random.Philox(nil, {key=9, counter=15})
assert(keyed:raw_hex() == "e6e7c0d9e4bc8aa1")
local next_block = lr.random.Philox(42):advance(1)
local control = lr.random.Philox(42)
control:random_raw(4, false)
assert(control:raw_hex() == next_block:raw_hex())
```

Para crear flujos hijos usa una semilla o una `SeedSequence`. Si pasas una
clave directa, la semilla debe ser nil. En ese modo `bits.seed_seq` vale nil
y `bits:spawn(n)` genera un error. Puedes fijar el contador inicial en ambos
modos. Las claves y los contadores aceptan enteros de Lua no negativos.
Para valores mayores usa un arreglo unidimensional de tipo `uint64` con la
palabra menos significativa primero. La clave ocupa dos palabras y el
contador ocupa cuatro.

`bits:advance(n)` desplaza el contador actual **n bloques** módulo 2²⁵⁶.
Descarta los valores pendientes incluso cuando n vale cero. Acepta un entero
con signo o un arreglo de cuatro palabras. `bits:jumped(n)` devuelve otro
flujo desplazado n × 2¹²⁸ bloques y conserva el flujo original. Por defecto
aplica un salto.

## Muestrear enteros en un intervalo

`integers(low, high, size, dtype, endpoint)` incluye `low` y excluye `high`
de forma predeterminada. Usa `endpoint = true` para incluir ambos extremos.
Pasa una tabla con la forma para obtener un ndarray u omite el tamaño para
obtener un escalar.

```lua
local dice = rng:integers(1, 7, {10}, "int32")
for _, face in ipairs(dice:tolist()) do
  assert(face >= 1 and face <= 6)
end
```

Busca `numpy.random.Generator` en el [inventario de API](api_inventory.md)
para consultar métodos de distribución y muestreo. La
[portabilidad numérica](portability.md) explica cómo los cálculos de punto
flotante afectan los valores generados.
