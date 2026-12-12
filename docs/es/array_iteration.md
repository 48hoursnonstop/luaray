---
docs_examples: true
---

# Recorrer valores de un arreglo

`lr.ndenumerate(array)` produce una tabla independiente con la
coordenada indexada desde uno y su valor. Visita los elementos en orden
lógico C, con el último eje cambiando más rápido. El recorrido también
se aplica a vistas transpuestas e invertidas.

```lua
local lr = require("luaray")
local values = lr.array({{1, 2}, {3, 4}})
local total = 0
for coordinate, value in lr.ndenumerate(values) do
  total = total + coordinate[1] * value
end
assert(total == 17)
```

`lr.broadcast(a, b, ...)` recorre juntos arreglos con formas
compatibles. Cada paso devuelve una tabla con un valor por operando.
El iterador lee de vistas de broadcasting, así que los cambios en una
entrada se ven en las lecturas posteriores.

```lua
local product = lr.broadcast({1, 2}, {{3}, {4}})
assert(product.size == 4 and product.ndim == 2)
local values = {}
for pair in product do
  values[#values + 1] = pair[1] * pair[2]
end
assert(table.concat(values, ",") == "3,6,4,8")
product:reset()
assert(product.index == 0 and product:next()[1] == 1)
```

El iterador expone `shape`, `size`, `ndim` y `numiter` como propiedades
de solo lectura. `index` cuenta cuántas tuplas se han devuelto.
Tanto una llamada directa como `next()` avanzan el mismo iterador.
Usa `reset()` para volver al inicio.

## Validación

Aprobaron **583 casos / 14 350 comprobaciones** con NumPy 2.5.5. Las pruebas cubren vistas de broadcasting perezosas, iteración indexada desde uno, recorrido C con strides, conversión de escalares tipados, reinicio y fin del iterador.

Usa [nditer](nditer.md) para obtener vistas escribibles o recorrer el orden físico de la memoria.

## Aplicar una función Lua con broadcasting

`lr.vectorize(callback, opciones)` devuelve una función que aplica
broadcasting a sus entradas y llama al callback una vez por posición.
Cada resultado escalar se convierte en un array con la forma resultante
del broadcasting. Si el callback devuelve varios valores Lua, la
función produce varios arrays.

```lua
local lr = require("luaray")
local comparar = lr.vectorize(function(x, y)
  return x + y, x > y
end, {otypes = {"float64", "bool"}})
local suma, mayor = comparar({1, 2}, {{0}, {4}})
assert(lr.array_equal(suma, {{1, 2}, {5, 6}}))
assert(lr.array_equal(mayor, {{true, true}, {false, false}}))
```

`otypes` acepta un dtype o una lista con los dtypes de salida. Al omitirlo,
el primer resultado del callback determina cada dtype. Indica `otypes`
cuando el broadcasting produzca un array vacío. Los anchos explícitos de
texto se conservan. El callback recibe los mismos escalares que al indexar
un array de LuaRay. Usa `excluded = {2}` para pasar el segundo argumento
directamente al callback.

## Recorrer una vista plana

Usa `a.flat` o `lr.flatiter(a)` para crear un iterador sobre un ndarray.
El iterador conserva una referencia al array y lee directamente sus datos,
incluso cuando los pasos en memoria son negativos. El recorrido no necesita
una copia plana. `index` y `coords` indican la posición del siguiente
elemento y empiezan en 1. La longitud es siempre el total de elementos.

```lua
local lr = require("luaray")
local a = lr.array({{1, 2, 3}, {4, 5, 6}})
local view = lr.transpose(a)
local f = view.flat
assert(rawequal(f.base, view) and #f == 6)
assert(f:next() == 1 and f:next() == 4)
assert(f.index == 3 and table.concat(f.coords, ",") == "2,1")
local snapshot = f:copy()
assert(lr.array_equal(snapshot, {1, 4, 2, 5, 3, 6}))
f:reset()
local sum = 0
for value in f do sum = sum + value end
assert(sum == 21)
```

Usa `f:copy()` para obtener un array independiente de una dimensión.
Incluye todos los elementos y conserva la posición del iterador. Las
lecturas por índice entero y los cortes reinician el recorrido. Al terminar
el recorrido se cumple `f.index == #f + 1`.

## Escribir a través de una vista plana

Los índices positivos empiezan en 1 y los negativos cuentan desde el final.
Los cortes, los arrays de enteros y las máscaras booleanas de una dimensión
seleccionan varios elementos. Las escrituras modifican el array original.
Si faltan valores, la secuencia se repite. Usa `f:copy()` como origen para
reordenar datos solapados a partir de una copia. De lo contrario, un corte
puede leer un valor que acaba de modificar.

```lua
local lr = require("luaray")
local a = lr.array({{1, 2, 3}, {4, 5, 6}})
local f = a.flat
assert(f[-1] == 6)
assert(lr.array_equal(f[{6, 1, 6}], {6, 1, 6}))
f[lr.s(1, nil, 2)] = {9, 8}
assert(lr.array_equal(a, {{9, 2, 8}, {4, 9, 6}}))
a.flat = {1, 0}
assert(lr.array_equal(a, {{1, 0, 1}, {0, 1, 0}}))
```

`lr.iterable(x)` reconoce cadenas, tablas, funciones iteradoras de Lua,
iteradores planos y arrays con al menos un eje. Un array de dimensión
cero cuenta como escalar en esta prueba, pero su iterador plano devuelve
un valor. Esta comprobación no contempla objetos con protocolos de
iteración propios.
