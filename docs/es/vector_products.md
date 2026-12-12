---
docs_examples: true
---

# Productos de matrices y vectores

`lr.matvec(a, b)` contrae una matriz con un vector. Las últimas dos
dimensiones de `a` son las filas y las columnas. La última dimensión de
`b` debe coincidir con las columnas. Los ejes iniciales admiten broadcasting.

```lua
local lr = require("luaray")
local matrix = lr.array({{1, 2}, {3, 4}})
local result = lr.matvec(matrix, {2, 1})
assert(result[1] == 4 and result[2] == 10)
local repeats = lr.empty({3, 2}, "float64")
assert(rawequal(lr.matvec(matrix, {2, 1}, {out = repeats}), repeats))
assert(repeats[3][2] == 10)
```

`lr.vecmat(a, b)` contrae la última dimensión de un vector con la
penúltima de una matriz. `lr.vecdot(a, b)` contrae la última dimensión de
ambas entradas. Las dos conjugan la primera entrada con dtypes complejos.
`lr.vdot(a, b)` también conjuga la primera entrada y aplana ambos arrays en
orden C antes de la contracción.

```lua
local a = lr.array({lr.complex(1, 2)})
local b = lr.array({lr.complex(3, 4)})
assert(lr.vecdot(a, b) == lr.complex(11, -2))
assert(lr.vdot(a:reshape({1, 1}), b) == lr.complex(11, -2))
```

## Elegir los ejes del producto

`lr.matmul(a, b)` multiplica matrices y acepta un vector a cada lado.
Dos vectores producen un escalar. Para lotes de matrices, los ejes
iniciales se combinan mediante broadcasting. Por defecto, los últimos
ejes forman cada vector o matriz.

Usa `axes` para indicar los ejes de la entrada izquierda, la entrada
derecha y la salida, en ese orden. Por ejemplo, con dos listas de vectores
fila puedes calcular el producto punto de cada par. Aquí el primer eje
del producto en la matriz derecha es el de las columnas. El cálculo equivale
a multiplicar por su transpuesta.

```lua
local lr = require("luaray")
local product = lr.ufunc("matmul")
assert(product.signature == "(n?,k),(k,m?)->(n?,m?)")
local loop = product:resolve_dtypes({"int16", "float32"})
assert(loop[3] == lr.types.float32)

local a = lr.array({{1, 2, 3}, {4, 5, 6}}, "int16")
local b = lr.array({{3, 1, 0}, {0, 1, 3}}, "int16")
local c = product(a, b, {axes = {{1, 2}, {2, 1}, {1, 2}}, dtype = "float64"})
assert(lr.array_equal(c, {{5, 11}, {17, 23}}))
```

En `vecdot`, `axis` indica el mismo eje para ambos vectores. Usa
`keepdims = true` para conservar ese eje con longitud uno. En el ejemplo,
cada columna produce un producto punto. Usa `axes` si cada entrada
guarda los vectores en un eje distinto.

```lua
local lr = require("luaray")
local a = lr.array({{1, 2, 3}, {4, 5, 6}})
local b = lr.array({{3, 1, 0}, {0, 1, 3}})
local columns = lr.vecdot(a, b, {axis = 1, keepdims = true})
assert(lr.array_equal(columns, {{3, 7, 18}}))
```

## Controlar tipos y almacenamiento

Las cuatro operaciones aceptan `dtype` o una firma de cálculo `signature`
como `"dd->d"`. Elige una opción. La regla de conversión predeterminada
es `casting = "same_kind"`. La opción `order` admite `"K"`, `"C"`, `"F"`
o `"A"` antes de permutar los ejes de salida. Puedes pasar el destino
directamente o mediante `out`. Las dimensiones del producto deben
coincidir y los ejes iniciales pueden ampliar el lote por broadcasting.
La función devuelve el array suministrado aunque se solape con una entrada.

`lr.ufunc` permite consultar las cuatro firmas y 18 combinaciones de tipos
numéricos homogéneos. Los arrays de objetos de Python quedan fuera de este
conjunto. Estas operaciones generalizadas carecen de métodos elemento a
elemento como `outer` o `at`.

### Dimensiones de longitud uno

Una salida de forma `(1, 1, 5)` puede ser contigua en ambos órdenes. Si otra
biblioteca necesita una disposición concreta, comprueba `strides`. Cada
paso indica la distancia en bytes entre elementos consecutivos de un eje.
En un eje de longitud uno esa distancia puede cambiar sin mover los valores.

```lua
local lr = require("luaray")
local matrix = lr.ones({1, 1, 5, 4}, "int16")
local vector = lr.ones({1, 1, 4}, "int16")
local c = lr.matvec(matrix, vector, {order="C"})
local f = lr.matvec(matrix, vector, {order="F"})
assert(lr.array_equal(c, f))
assert(table.concat(c.strides, ",") == "10,10,2")
assert(table.concat(f.strides, ",") == "2,2,2")
```

Con `order="A"`, si ambas entradas son contiguas en orden Fortran, el
resultado usa ese orden. Si pasas `out`, el destino conserva sus pasos.

## Validación

Aprobaron **2 326 casos / 25 300 comprobaciones** con NumPy 2.5.5. Las pruebas comparan conjugación tipada, broadcasting de lotes, salidas con strides y solapamiento, contracciones vacías, productos escalares y entradas de 64 dimensiones. El corpus anterior de álgebra lineal también se ejecutó sobre el código nuevo.

De 2.153 casos adicionales, 2.151 coincidieron directamente con NumPy
2.5.5 y 2.6.0rc1. En dos casos complejos de `vecmat`, el resultado de NumPy
cambió al cambiar solo el orden de la salida a Fortran. LuaRay coincidió
con los valores en orden C y con una contracción independiente mediante
`einsum` que conjuga la entrada izquierda. Las pruebas también verifican los
strides de la salida en orden Fortran.
