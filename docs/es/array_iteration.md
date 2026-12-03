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
