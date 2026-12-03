---
docs_examples: true
---

# Sumación de Einstein

`lr.einsum(subscripts, operands..., options)` evalúa una contracción de
tensores. Cada letra identifica un eje. Los ejes cuyas etiquetas no
aparecen en la salida se suman. Cuando se omite la salida, las etiquetas
que aparecen una sola vez se conservan en orden alfabético.

```lua
local lr = require("luaray")
local a = lr.array({{1, 2}, {3, 4}})
local b = lr.array({{5, 6}, {7, 8}})
local product = lr.einsum("ij,jk->ik", a, b)
assert(lr.array_equal(product, {{19, 22}, {43, 50}}))
assert(lr.einsum("ii", a) == 5)
```

Las etiquetas repetidas dentro de un operando seleccionan su diagonal y
requieren ejes de igual longitud. Los puntos suspensivos representan ejes
sin nombre que se alinean desde la derecha para el broadcasting. Inclúyelos
en la salida si representan uno o más ejes. Una permutación o diagonal de
un solo operando y sin sumas devuelve una vista si se omite `out`.

```lua
local diagonal = lr.einsum("ii->i", a)
assert(lr.shares_memory(diagonal, a))
local batch = lr.stack({a, b})
assert(lr.array_equal(lr.einsum("...ij,jk->...ik", batch, b), lr.matmul(batch, b)))
```

Usa `dtype` para elegir el tipo del cálculo, `casting` para fijar la regla
de conversión y `order` para seleccionar el orden de memoria. Por defecto,
la conversión es segura y se conserva el orden de memoria. Pasa un ndarray
modificable como `out` para guardar el resultado ahí. Si se omite el dtype
de cálculo, el dtype de salida participa en la promoción. Por defecto se usa una
contracción nativa directa y los subíndices se pasan como cadena.

## Planificar el orden de contracción

`lr.einsum_path(subscripts, operands..., options)` devuelve una ruta y
una tabla de costes estimados. Cada paso usa posiciones desde 1 en la
lista actual de operandos. Retira los operandos seleccionados y añade
al final el resultado de su contracción antes de interpretar el
siguiente paso.

```lua
local x = lr.ones({15, 4})
local y = lr.ones({4, 7})
local z = lr.ones({7, 3})
local path, costs = lr.einsum_path("ij,jk,kl->il", x, y, z)
assert(path[1] == "einsum_path")
assert(path[2][1] == 2 and path[2][2] == 3)
assert(costs.optimized_flops == 529)
assert(costs.largest_intermediate == 45)
```

El planificador usa `optimize = "greedy"` por defecto. Puedes pasar
`false` para una sola contracción, `"optimal"` para una búsqueda exhaustiva
de hasta siete operandos o `{"greedy", max_elements}` para limitar el
tamaño de los intermedios durante la búsqueda. Si el presupuesto deja la
búsqueda sin pares válidos, los operandos restantes se contraen en un
solo paso. También puedes pasar una ruta explícita como `optimize` para
validarla y calcular sus costes. El informe incluye `naive_flops`,
`optimized_flops`, `naive_scaling`, `optimized_scaling`,
`largest_intermediate`, `speedup` y los costes por paso en `steps`.

Pasa `{optimize = path}` a `lr.einsum` para reutilizar una ruta. También
puedes pasar `true`, el nombre del optimizador o un par de optimizador y
presupuesto. `out` recibe el resultado del último paso.

```lua
local output = lr.einsum("ij,jk,kl->il", x, y, z, {optimize = path})
assert(output.shape[1] == 15 and output.shape[2] == 3)
assert(output:tolist()[1][1] == 28)
```

## Validación

Aprobaron **1 041 casos / 33 943 comprobaciones** con NumPy 2.5.5. Las pruebas cubren la forma directa con cadenas, etiquetas repetidas e implícitas, broadcasting con puntos suspensivos, vistas modificables, conversiones, contracciones vacías y tolerancias de redondeo. El planificador se comparó con NumPy 2.5.5 en 708 casos y 15 058 comprobaciones. LuaRay devuelve una tabla con el informe numérico. La ejecución mediante rutas pasó 236 casos y 1 307 comprobaciones. Las contracciones usan el motor de ejes y strides de LuaRay. NumPy puede usar multiplicación matricial para pasos binarios; el orden de redondeo y el layout con `order = "K"` pueden variar. Queda pendiente la notación de listas.
