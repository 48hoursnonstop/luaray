---
docs_examples: true
---
# Extracción y escritura a lo largo de un eje

## Seleccionar los mayores o menores valores

`lr.top_k(input, k, options)` devuelve los valores elegidos y sus índices
desde uno. Por defecto busca los mayores en el último eje. Usa
`axis = false` para aplanar la entrada, `mode = "smallest"` para obtener
los menores o `sorted = false` para omitir la ordenación final. Los NaN
quedan al final en ambos sentidos. El orden de los índices puede variar
cuando hay empates.

```lua
local lr = require("luaray")
local scores = lr.array({{2, 8, 4}, {6, 5, 1}})
local values, indices = lr.top_k(scores, 2)
assert(lr.array_equal(values, {{8, 4}, {6, 5}}))
assert(lr.array_equal(indices, {{2, 3}, {1, 2}}))
assert(lr.array_equal(lr.take_along_axis(scores, indices, 2), values))
```

## Calcular ambos extremos

`lr.minmax(input, options)` devuelve el mínimo y el máximo en un solo
recorrido. Por defecto reduce todas las dimensiones. Usa un entero o una
lista de ejes en `axis` y activa `keepdims = true` para conservarlos.
Si usas una máscara en `where`, pasa un valor o un par de extremos
iniciales en `initial`. Para guardar los resultados, pasa dos arrays de
escritura con la forma reducida en `out = {lower, upper}`. Los valores
NaN y NaT se propagan a ambos resultados.

```lua
local lr = require("luaray")
local low, high = lr.minmax({{3, 9, 5}, {7, 1, 8}}, {
  axis = 2, where = {true, false, true}, initial = {99, -99}
})
assert(lr.array_equal(low, {3, 7}))
assert(lr.array_equal(high, {5, 8}))
```

Ambas operaciones siguen la API preliminar de NumPy 2.6.0rc1. LuaRay
acepta una tabla de opciones y devuelve dos valores de Lua.

## Extraer y escribir

```lua
local lr = require('luaray')
local a = lr.array({{10,30,20},{60,40,50}}, 'int32')
local orden = lr.argsort(a, {axis=2})
local ordenado = lr.take_along_axis(a, orden, 2)
-- {{10,20,30},{40,50,60}}
lr.put_along_axis(a, {{2},{1}}, 99, 2)
-- a: {{10,99,20},{99,40,50}}
```

## Firmas

`lr.take_along_axis(input, indices [, axis])` devuelve un ndarray independiente.
El eje predeterminado es el último, como en NumPy desde 2.3. Un nil o false
explícito selecciona el recorrido aplanado. `lr.put_along_axis(input, indices,
values, axis)` exige el cuarto argumento, modifica la entrada y devuelve nil.
Son funciones del módulo, siguiendo la API pública de NumPy.

Ejes e índices positivos empiezan en **1**; los negativos cuentan desde el
final. Cero es inválido al recorrerlo. Se comprueban los límites; estas
funciones no tienen modos wrap/clip. [take](take.md) permite aplicar una lista
común de índices a todas las secciones de un eje.

Con eje explícito, entrada e índices deben tener el mismo rango. Las otras
dimensiones admiten broadcasting **en ambas direcciones**; el tamaño del eje
seleccionado sale de los índices. Una entrada `{3,4,1}` e índices `{1,2,5}`
producen `{3,2,5}` en el eje 2. Internamente se construyen índices enteros
ortogonales y se utiliza MapIter.

Los índices deben tener dtype entero. Se rechazan booleanos, flotantes,
complejos y cadenas aunque parezcan enteros. Las tablas Lua se infieren con
el constructor nativo. Para índices vacíos utiliza un ndarray de enteros
explícito: una tabla vacía conserva su dtype inferido habitual. Los enteros
sin signo del ancho de un puntero se convierten a intp antes de normalizar las
coordenadas. Para valores fuera del rango escalar Lua usa conversiones nativas.

## Valores, orden de memoria y solapamiento

Los valores de put se expanden por broadcasting a la forma indexada. Un ndarray
conserva su dtype y el iterador lo convierte; los valores Lua se empaquetan
antes en el dtype de destino. Un entero Lua fuera de rango falla; un ndarray
entero fuerte puede convertirse mediante las reglas unsafe. Las cadenas Lua
siguen los contratos S/U existentes; no se declara fidelidad total de los
tipos escalares ni las advertencias de Python.

El resultado conserva el orden elegido por el iterador. Índices Fortran pueden
producir una salida Fortran; el orden C resuelve conflictos entre operandos.
Se comparan valores, forma, dtype **y strides** con NumPy. La escritura respeta
ese orden, incluidos strides negativos y destinos repetidos.

Si los índices o valores comparten memoria con el destino, se protegen mediante
copias. Esto difiere del caso de take con out compatible y wrap/clip. Los índices
repetidos son válidos. Al convertir dtype, la ruta de indexación totalmente
avanzada utiliza buffers de hasta **8,192 elementos**: un fallo descarta el
buffer actual, pero mantiene los bloques ya escritos. Las pruebas cubren ambos
lados de ese límite.

## Aplanado y permisos de escritura

Un eje nil/false explícito sigue a `numpy.array(input.flat)` de NumPy 2.5.3. Una
entrada contigua C produce una vista plana compartida que conserva sus permisos.
Una entrada no contigua produce una **copia de solo lectura**. La extracción
funciona con ambas; put rechaza la segunda, incluidas vistas transpuestas o
invertidas no contiguas. También rechaza entradas contiguas de solo lectura.
Los índices del recorrido aplanado deben ser unidimensionales. Una entrada
escalar funciona con aplanado explícito; un eje ordinario no es válido.

## Verificación y límites

La auditoría original cubrió pruebas C, **85 comprobaciones Lua**, **2,061 casos de
extracción de NumPy 2.5.3 / 109,722 comprobaciones** y **3,599 casos de escritura /
430,929 comprobaciones**. Incluyen errores reales y estado posterior, broadcasting
multidimensional en ambas direcciones, memoria compartida, vacíos, escalares,
tablas y límites enteros. Se verifica el límite de 63/64 índices con NumPy.

Ejecuta `make full-test` para las regresiones C/Lua y `make reference-test` para
el corpus congelado externo. Ninguno requiere Python. Los generadores y
herramientas de sanitización originales siguen en el [paquete publicado](https://github.com/48hoursnonstop/luaray/releases/tag/v0.116.0-dev);
consulta [verificación](../development/validation.md) para el alcance de las auditorías.

La combinación general de slices e índices avanzados sigue siendo un área de
compatibilidad separada; el buffering nuevo cubre la ruta completamente
avanzada. Endianness numérico no nativo, object/estructuras, StringDType variable,
subclases Python y compatibilidad completa de API/errores/advertencias siguen
incompletos. Los bloqueos anteriores y el rechazo deliberado del cuelgue de take
siguen separados. Estas cifras no representan un porcentaje de avance global.
