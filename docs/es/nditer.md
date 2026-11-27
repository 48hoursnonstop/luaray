---
docs_examples: true
---

# Iterar con vistas ndarray

`lr.nditer(operands, options)` devuelve vistas de la memoria de los arrays.
Para un operando, pasa un ndarray o un escalar. Para varios, pasa una secuencia.
Si una tabla Lua representa los elementos de un solo array, conviértela antes
con `lr.array`.

```lua
local lr = require("luaray")
local a = lr.array({{1, 2}, {3, 4}}, "int64")
local totals = lr.zeros({2}, "int64")

local cells <close> = lr.nditer({a, totals}, {
  flags = {"reduce_ok"},
  op_flags = {{"readonly"}, {"readwrite"}}
})
for value, total in cells do
  total:set(total:item() + value:item())
end
assert(lr.array_equal(totals, {4, 6}))
```

Cada paso devuelve un ndarray de dimensión cero por operando. Si hay varios, Lua
devuelve las vistas como valores separados. `it.value` devuelve la vista actual
o una tabla de vistas. `it[1]` accede a la vista del primer operando. Usa
`view:item()` para leer un escalar y `view:set(value)` para escribirlo.

## Orden y bloques

El orden predeterminado `"K"` sigue los strides físicos cuando los operandos
lo permiten. Invierte un eje internamente cuando puede recorrer todos los arrays
en orden ascendente de memoria a lo largo de ese eje. `"C"` cambia primero el
último eje lógico y `"F"` el primero. `"A"` usa el orden F si todos los
operandos son contiguos en orden Fortran. En los demás casos usa C.

`flags = {"external_loop"}` devuelve bloques unidimensionales. Los ejes vecinos
se combinan si sus strides permiten recorrerlos como un solo bloque nativo.
Las vistas pueden tener strides positivos, negativos o cero.

```lua
local blocks <close> = lr.nditer(a, {order = "F", flags = {"external_loop"}})
local sums = {}
for column in blocks do
  sums[#sums + 1] = lr.sum(column)
end
assert(table.concat(sums, ",") == "4,6")
```

## Índices y vida de las vistas

- `multi_index` sigue las coordenadas lógicas. Lee o asigna una tabla de
  coordenadas mediante `it.multi_index`.
- `c_index` o `f_index` sigue el índice lógico plano en ese orden. Lee o asigna
  el índice mediante `it.index`. Puedes combinar cualquiera con `multi_index`.
- `it.iterindex` sigue el orden de recorrido. Asigna una posición para saltar
  a ella en un iterador escalar. Todos estos índices empiezan en **1**.
- `it.shape` devuelve la forma lógica del broadcasting con `multi_index`. En
  los demás casos devuelve las dimensiones agrupadas, de la interna a la
  externa. `it.ndim` cuenta esas dimensiones, `it.itersize` cuenta elementos
  por operando y `it.nop` cuenta operandos.
- La primera llamada a `it:next()` o al iterador de un bucle `for` devuelve
  el valor en la posición actual. Las siguientes avanzan antes de devolver un
  valor. `it:iternext()` avanza y devuelve si queda una posición. `it:reset()`
  reinicia. `it:copy()` copia el estado y comparte la memoria de los operandos.
- `it:close()` o una variable `<close>` de Lua 5.4 libera las referencias del
  iterador. Las vistas que ya devolvió mantienen viva su memoria. Mientras
  existan vistas, un redimensionamiento que deba reasignar esa memoria genera
  un error.

## Ver y proyectar el recorrido

`it.itviews` devuelve una vista por operando en un iterador sin buffers.
Los ejes van del más lento al más rápido según el orden del recorrido,
con las agrupaciones e inversiones de strides correspondientes. Las vistas
abarcan el recorrido actual desde su origen, con independencia del cursor.

Usa `it:remove_axis(axis)` para fijar un eje lógico en su primer elemento.
Crea un iterador sin buffers con `multi_index` para usar este método. Los
ejes se numeran desde 1 y los negativos cuentan desde el final. Al eliminar
un eje, el cursor se reinicia y el límite pasa al nuevo tamaño del recorrido.
El inicio del rango se conserva hasta ese nuevo límite.

```lua
local projection <close> = lr.nditer(a, {order = "F", flags = {"multi_index"}})
assert(lr.array_equal(projection.itviews[1], a:transpose()))
projection:remove_axis(2)
assert(lr.array_equal(projection.itviews[1], {1, 3}))
```

## Anidar iteradores por grupos de ejes

`lr.nested_iters(operands, axis_groups, options)` devuelve un iterador por
grupo. Al mover un iterador externo, sus iteradores internos se reinician
en la nueva posición. Numera los ejes desde 1 y asigna cada eje a un grupo.
Los ejes omitidos se quedan en el primer elemento. Un grupo vacío aporta
una posición.

La iteración anidada admite operandos con un origen accesible. Indica
`order`, `flags` u `op_flags` como en `lr.nditer`. `external_loop` y
`buffered` se aplican al iterador más interno.

```lua
local rows, entries = lr.nested_iters(a, {{1}, {2}})
local sums = {}
for _ in rows do
  local sum = 0
  for value in entries do sum = sum + value:item() end
  sums[#sums + 1] = sum
end
rows:close()
entries:close()
assert(table.concat(sums, ",") == "3,7")
```

Usa `readwrite` o `writeonly` para un destino anidado. Las vistas sin buffers
escriben directamente en el array original. Usa `reduce_ok` con un acumulador
`readwrite` que se expanda por broadcasting.

```lua
local output = lr.zeros({2, 2}, "int64")
local rows, entries = lr.nested_iters({a, output}, {{1}, {2}}, {
  op_flags = {{"readonly"}, {"writeonly"}}
})
for _ in rows do
  for value, destination in entries do
    destination:set(2 * value:item())
  end
end
rows:close()
entries:close()
assert(lr.array_equal(output, {{2, 4}, {6, 8}}))
```

Usa `op_dtypes`, `casting` y `buffersize` para configurar el buffer interno.
Al mover un iterador externo, el bloque interno activo se escribe antes
de leer los datos en la nueva posición.

```lua
local rows, blocks = lr.nested_iters(a, {{1}, {2}}, {
  flags = {"buffered", "external_loop"},
  op_dtypes = {"float64"},
  buffersize = 2
})
for _ in rows do
  local block = blocks:next()
  assert(block.dtype == "float64" and block.size == 2)
end
rows:close()
blocks:close()
```

## Iterar con buffers

Añade `buffered` para leer operandos por bloques. Con `op_dtypes` puedes
convertir los elementos al cargar cada bloque. `buffersize` indica el número
objetivo de elementos por bloque y su valor predeterminado es 8192.
Con `grow_inner`, un bloque que usa directamente los strides originales
puede superar ese tamaño. Cuando el diseño en memoria y el dtype lo permiten,
el bloque usa el almacenamiento original. Los bloques materializados
conservan sus valores al avanzar o cerrar el iterador.

```lua
local buffered <close> = lr.nditer(a, {
  flags = {"buffered", "external_loop"},
  op_dtypes = {"float64"},
  buffersize = 2
})
local total = 0
for block in buffered do
  assert(block.dtype == "float64" and block.size <= 2)
  total = total + lr.sum(block)
end
assert(total == 10)
```

Los bucles externos con buffers admiten `ranged`. Un iterador escalar con
buffers permite desplazarse mediante `iterindex` y leer sus índices lógicos.

Añade `contig` a los flags de un operando para exigir un stride positivo de un
elemento. El buffer agrupa los valores con stride irregular o repetidos por
broadcasting cuando hace falta. Añade `delay_bufalloc` para aplazar la carga
del primer buffer. Consulta `it.has_delayed_bufalloc` para comprobar si la
inicialización está pendiente y llama a `it:reset()` antes de leer o avanzar.

```lua
local delayed <close> = lr.nditer(a:transpose(), {
  flags = {"buffered", "external_loop", "delay_bufalloc"},
  op_flags = {"readonly", "contig"},
  order = "C"
})
assert(delayed.has_delayed_bufalloc)
delayed:reset()
assert(not delayed.has_delayed_bufalloc)
assert(delayed:next().flags.c_contiguous)
```

### Escribir a través de un buffer

Usa `readwrite` o `writeonly` para escribir por bloques. Una vista directa
escribe inmediatamente en el array subyacente. Un bloque materializado
escribe sus valores al salir del bloque, reiniciar o cerrar el iterador.
Rellena todos los elementos de un bloque `writeonly` antes de salir de él.
Las vistas materializadas conservan su almacenamiento después de escribir.

```lua
local output = lr.zeros({4}, "int16")
local writer <close> = lr.nditer(output, {
  flags = {"buffered", "external_loop"},
  op_flags = {"writeonly"},
  op_dtypes = {"float64"},
  casting = "unsafe",
  buffersize = 2
})
writer:next():fill(7)
writer:next():fill(9)
writer:close()
assert(lr.array_equal(output, {7, 7, 9, 9}))
```

### Reducir a lo largo de ejes

Un iterador con buffers y `reduce_ok` puede reducir en una sola celda
`readwrite`. Cada bloque del acumulador tiene stride cero y todas sus
posiciones apuntan a esa celda. Un operando escribible con una dimensión
de longitud uno también puede acumular a lo largo de ese eje. Si el
acumulador requiere conversión, el iterador conserva el dtype de trabajo
al visitar el mismo destino en bloques consecutivos.

```lua
local accumulator = lr.array(0, "int16")
local reduction <close> = lr.nditer({a, accumulator}, {
  flags = {"buffered", "external_loop", "reduce_ok"},
  op_flags = {{"readonly"}, {"readwrite"}},
  op_dtypes = {false, "float64"},
  casting = "unsafe",
  buffersize = 2
})
for values, total in reduction do
  total:fill(total:get(1) + lr.sum(values))
end
assert(accumulator:item() == 10)
```

Usa el mismo número de dimensiones en el acumulador y en la entrada
para seleccionar el eje explícitamente. Aquí la primera dimensión mide
uno, así que cada columna tiene su propia suma.

```lua
local columns = lr.zeros({1, 2}, "int64")
local reduce_columns <close> = lr.nditer({a, columns}, {
  flags = {"buffered", "reduce_ok"},
  op_flags = {{"readonly"}, {"readwrite"}}
})
for value, sum in reduce_columns do
  sum:set(sum:item() + value:item())
end
assert(lr.array_equal(columns, {{4, 6}}))
```

### Aplicar una máscara a la escritura

Marca un operando con `arraymask` y los destinos con `writemasked`. Un destino
materializado escribe donde la máscara booleana o `uint8` correspondiente
es distinta de cero. Consulta la máscara explícitamente al escribir mediante
una vista directa. La máscara se aplica al escribir, así que cada bloque
expone todas sus posiciones durante el recorrido.
La máscara de una reducción usa broadcasting a lo largo de cada eje reducido.

```lua
local output = lr.array({1, 2, 3, 4}, "int16")
local mask = lr.array({true, false, false, true}, "bool")
local selected <close> = lr.nditer({output, mask}, {
  flags = {"buffered", "external_loop"},
  op_flags = {{"readwrite", "writemasked"}, {"readonly", "arraymask"}},
  op_dtypes = {"float64", false},
  casting = "unsafe",
  buffersize = 2
})
for block in selected do
  block:fill(8)
end
assert(lr.array_equal(output, {8, 2, 3, 8}))
```

## Limitar el rango de recorrido

Con `flags = {"ranged"}`, asigna `it.iterrange = {first, stop}` para recorrer
una parte del iterador. Las posiciones empiezan en 1 y el extremo final se
excluye. Dos extremos iguales crean un rango vacío. Reiniciar o copiar el
iterador conserva el rango. Todo salto de posición debe quedar dentro de él.

```lua
local window <close> = lr.nditer(a, {flags = {"ranged"}, order = "C"})
window.iterrange = {2, 4}
local values = {}
for cell in window do
  values[#values + 1] = cell:item()
end
assert(table.concat(values, ",") == "2,3")
```

Llama a `it:remove_multi_index()` para dejar de seguir coordenadas y
reiniciar. Después, `it:enable_external_loop()` cambia un iterador compatible
de vistas escalares a bloques y lo vuelve a reiniciar. Los bloques sin
buffers requieren un recorrido completo con los índices desactivados.

## Mapear ejes y asignar salidas

Pasa un mapa por operando en `op_axes`. Cada mapa tiene una entrada por eje
lógico del iterador. Una entrada positiva señala un eje del operando. Una
negativa cuenta desde el final. El cero inserta un eje para broadcasting.
Usa `false` como mapa para alinear los ejes a la derecha. Los ejes omitidos del
operando se quedan en su primera posición. Usa `itershape` para fijar
dimensiones o pon `-1` en las que se deban inferir de los operandos.

Usa un operando `false` con `allocate` y un modo de escritura para crear un
array de salida. Obtenlo de `it.operands`. Su memoria sigue el orden del
iterador y el mapa puede permutar sus ejes. `op_dtypes` recibe un dtype por
operando. Usa `false` para el valor predeterminado. Si una salida carece de
dtype, recibe el dtype común de las entradas legibles.

```lua
local mapped <close> = lr.nditer({a, false}, {
  op_axes = {{1, 2}, {2, 1}},
  op_flags = {{"readonly"}, {"writeonly", "allocate"}},
  op_dtypes = {false, "float64"}
})
for value, destination in mapped do
  destination:set(value:item())
end
assert(lr.array_equal(mapped.operands[2], {{1, 3}, {2, 4}}))
```

Las salidas asignadas arrancan sin inicializar. Para reducir sobre una,
inicialízala mediante `it.operands` y usa `readwrite` con `reduce_ok`.

## Convertir operandos de solo lectura

Añade `nbo` para pedir el orden de bytes nativo en un operando existente.
Unicode de ancho fijo puede requerir un buffer o una copia completa del
operando. Las conversiones preservan las cadenas al leer y escribir.

Indica el dtype solicitado con `op_dtypes`. Añade `copy` a los flags de un
operando de solo lectura para permitir una copia temporal cuando el dtype
o la alineación lo requieran. Un escalar de solo lectura se puede convertir
directamente. Usa `casting` para elegir la regla. El valor predeterminado
es `"safe"`.

```lua
local samples = lr.array({1, 2}, "int16")
local converted <close> = lr.nditer(samples, {
  op_dtypes = {"float64"}, op_flags = {"readonly", "copy"}
})
assert(converted.dtypes[1].str == "<f8")
assert(converted:next():item() == 1)
assert(samples.dtype == "int16")
```

Usa `common_dtype` en `flags` para promover los operandos a un descriptor común.
Los arrays que requieran conversión necesitan permiso de copia. Si se crea
un temporal, `it.operands` expone ese array y la iteración devuelve vistas
de solo lectura sobre él.

## Escribir mediante un operando convertido

Usa `updateifcopy` con `readwrite` o `writeonly` para permitir un temporal
escribible. La regla de conversión debe permitir devolver los datos al dtype
original. Con `readwrite` también debe permitir la lectura hacia el temporal.

```lua
local original = lr.array({1, 2}, "int16")
do
  local writable <close> = lr.nditer(original, {
    op_dtypes = {"float64"}, casting = "unsafe",
    op_flags = {"readwrite", "updateifcopy"}
  })
  for cell in writable do cell:set(cell:item() + 2.75) end
  assert(lr.array_equal(original, {1, 2}))
end
assert(lr.array_equal(original, {3, 4}))
```

Mientras exista el temporal, el original es de solo lectura. Al cerrar el
iterador se restauran los permisos y se aplican los cambios. Las copias del
iterador comparten la escritura diferida y el primer cierre la resuelve.
`readwrite` inicializa el temporal con los datos originales. Con `writeonly`,
inicializa las celdas que vayas a usar. Si una conversión falla al cerrar, se
restauran los permisos y los arrays originales quedan intactos. Usa
`<close>` o `close()` para recibir errores de escritura diferida.

## Proteger operandos solapados

Usa `copy_if_overlap` en `flags` si un operando escribible puede compartir
memoria con otro operando legible. Un temporal conserva la entrada original
durante el recorrido y aplica los cambios al cerrar el iterador.

```lua
local values = lr.arange(5)
local left = values:get(lr.slice(1, -1))
local right = values:get(lr.slice(2, nil))
do
  local overlap <close> = lr.nditer({left, right}, {
    flags = {"copy_if_overlap"}, op_flags = {{"readonly"}, {"writeonly"}}
  })
  for input, output in overlap do output:set(input:item() + 10) end
end
assert(lr.array_equal(values, {0, 10, 11, 12, 13}))
```

Si dos vistas son idénticas y sus celdas son distintas, ambas pueden usar
`overlap_assume_elementwise`. Usa ese flag solo cuando cada operación termine
de leer la celda actual antes de escribirla. Si LuaRay no puede demostrar que
las vistas están separadas a partir de su disposición, usa un temporal.

## Permisos y límites

Pasa `op_flags` como una lista compartida o una lista por operando. Cada operando
usa uno de `readonly` (predeterminado), `readwrite` o `writeonly`. Los operandos
escribibles deben ser ndarrays. Para reducir con visitas repetidas a la misma
celda física, usa `readwrite` con `reduce_ok`. `no_broadcast` exige una forma
idéntica y `aligned` exige almacenamiento alineado. Se admiten `nbo`,
`nosubtype` y `refs_ok` para los descriptores nativos de LuaRay.

Usa `zerosize_ok` para operandos vacíos. Los índices y los bloques son
mutuamente excluyentes. Un iterador admite hasta 64 operandos.

## Validación

Aprobaron 1 405 casos y 90 012 comprobaciones con NumPy 2.5.5. Se verificaron
el orden de los ejes, la agrupación de dimensiones, arrays de rango 64,
bloques con strides, vistas tipadas y escrituras en la memoria original.
Las regresiones C y Lua también cubren la búsqueda por índice, las copias,
los permisos y la vida de las vistas.

El mapeo de ejes y la asignación aprobaron otros 732 casos y 61 455 comprobaciones.
Incluyeron salidas transpuestas, inferencia de dtype, formas inválidas y reducciones.

Las pruebas de rangos y cambios de recorrido aprobaron 894 casos y 18 760
comprobaciones. En 270 casos, el recorrido original con índices y rangos de
NumPy 2.5.5 difirió del tramo correspondiente de su recorrido completo.
Esos casos usan como referencia el recorrido completo ejecutado por separado.
Las diferencias originales se registran por separado.

La conversión de solo lectura aprobó 883 casos y 25 849 comprobaciones. Se
verificaron alineación, promoción, anchos de texto, permisos y disposición de temporales.

La escritura diferida aprobó 459 casos y 16 171 comprobaciones. Las regresiones
directas cubren el cierre, la recolección, las copias y las conversiones fallidas.

Las pruebas de solapamiento aprobaron 300 casos y 5 092 comprobaciones con
vistas desplazadas, invertidas, alternas, transpuestas e idénticas.
