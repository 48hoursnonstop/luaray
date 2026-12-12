---
docs_examples: true
---
# Matemáticas binarias y conversión de entradas

LuaRay 0.109.0-dev añade `fmod` y `float_power` nativos, acepta entradas Lua
ordinarias en las llamadas binarias existentes e implementa concatenación de
cadenas de ancho fijo y promoción booleana. No necesita Python en ejecución.

## Residuos y potencias

```lua
local lr = require('luaray')
assert(lr.fmod(-5, 3):tolist() == -2)
assert(lr.remainder(-5, 3):tolist() == 1)
assert(lr.float_power(2, -3):tolist() == 0.125)
local huge = lr.float_power(lr.array({2}, 'int8'), 300)
assert(huge.dtype == 'float64') -- promueve antes de convertir el exponente
```

`fmod(a,b)` conserva el signo del dividendo. En enteros, divisor cero o mínimo
con signo módulo -1 producen cero, sin división indefinida en C. Half calcula
en float32; los demás flotantes usan fmod a su precisión. No hay firmas para
complejos, cadenas ni tipos temporales. Booleanos usan un bucle entero;
los tipos numéricos mezclados eligen la primera firma con conversión segura.

`float_power(a,b)` calcula al menos en float64 o complex128 y conserva
longdouble/clongdouble cuando corresponde. Admite exponentes enteros negativos.
Los escalares débiles Lua conservan su precisión predeterminada hasta resolver
esa firma; una entrada int8 no provoca desbordamiento prematuro del exponente
300. Una base real negativa con exponente fraccionario produce NaN; se requiere
entrada compleja explícita para resultados complejos. Reutiliza los núcleos
nativos de potencia con una resolución distinta de `power`.

## Entradas Lua ordinarias

```lua
local sum = lr.add({1,2,3}, 2) -- {3,4,5}
local broadcast = lr.multiply({{1},{2}}, {10,20,30}) -- forma {2,3}
local scalar = lr.add(1, 2) -- ndarray int64 de rango cero
print(scalar:tolist()) -- 3

local out = lr.full({3}, 99, 'float64')
assert(rawequal(lr.fmod({5,6,7}, 3, {
  out=out, where=lr.array({true,false,true}),
}), out)) -- {2,99,1}
```

Las llamadas existentes de aritmética, comparación, lógica, bits, extremos,
copysign, arctan2 e hypot aceptan escalares y tablas rectangulares. Dos escalares
ordinarios se materializan con sus tipos naturales. Las tablas usan el
constructor existente. Un escalar ordinario junto a tabla/ndarray conserva la
resolución débil; un ndarray de rango cero conserva su tipo fuerte. Siguen las
limitaciones del constructor, incluidas combinaciones incompletas de ndarrays
anidados, objetos externos y tablas de cadenas convertidas a tipos numéricos.

Las opciones se analizan antes de añadir temporales a la pila. Se requieren
dos operandos no nil. Las firmas `operation(a,b,{out=...,where=...})` y
`operation(a,b,out,where)` usan el mismo broadcasting y escritura. La salida
debe tener la forma exacta, admitir escritura y conversión `same_kind`.
Se devuelve el mismo objeto `out`. Las posiciones no seleccionadas conservan
sus valores; sin salida explícita quedan sin inicializar. Las vistas solapadas
se calculan mediante temporales seguros.

## Cadenas de ancho fijo

```lua
assert(lr.add('λ', '🙂'):tolist() == 'λ🙂')
local a = lr.array({'a\0b', 'x\0'}, 'S4')
local b = lr.array({'c', 'y'}, 'S4')
local c = lr.add(a, b) -- |S8: {'a\0bc', 'xy'}
```

La suma tiene firmas S+S y U+U. El ancho de salida suma los anchos declarados;
el contenido concatena después de quitar el relleno cero final de cada entrada.
Los NUL internos se conservan. Unicode normaliza el orden de bytes antes de
iterar. Las salidas explícitas más estrechas se truncan mediante las conversiones
habituales. Un ancho total superior a INT_MAX bytes se rechaza al resolver los
descriptores, incluso para arrays vacíos. Se rechazan S/U mezclados y sumas
numérico/cadena. StringDType variable no está implementado.

Una cadena Lua normalmente se convierte a Unicode; junto a un array S/U
explícito sigue su clase. No existen clases escalares separadas equivalentes a
str/bytes de Python: elige el dtype explícitamente cuando importen los bytes.
Las conversiones de salida aún pueden fallar; por ejemplo, S a U exige ASCII
si la entrada contiene un byte no ASCII.

## Promoción lógica

El promotor lógico binario de NumPy convierte las entradas compatibles a bool
antes de calcular. Redondear primero el escalar débil al tipo flotante contrario
sería incorrecto: `logical_and(float16_array, 1e-100)` debe ver un escalar
verdadero. LuaRay conserva ese valor de verdad, también para componentes
imaginarias diminutas. Las cadenas se consideran según su contenido almacenado
no vacío, sin interpretación numérica: `'0'` y `'False'` son verdaderos; la
cadena vacía es falsa. La operación unaria logical_not tiene firmas distintas.

## Multiplicación de duraciones

`multiply` admite coeficientes enteros, booleanos y flotantes para timedelta64.
La multiplicación entera comprueba desbordamientos int64 y conserva escrituras
definidas si falla. Consulta el [escalado temporal](temporal_scaling.md).

## Pruebas y alcance pendiente

Las referencias originales de NumPy 2.5.3 cubren **4 986 casos / 514 816
comprobaciones**: fmod 1 428 / 189 111; float_power 1 428 / 205 745;
conversión binaria 784 / 18 244; cadenas/promoción booleana 1 346 / 101 716.
Se comprueban valores, metadatos, errores, identidad, cambios reales en respaldo,
disposiciones, máscaras, solapamiento, extremos, valores especiales, Unicode,
orden de bytes, relleno y desbordamiento de anchos. Fmod, conversión y cadenas
comparan exactamente. Float_power, power, arctan2 e hypot permiten error relativo
2e-12; el máximo observado fue aproximadamente 3.23e-15 en float_power
(absoluto 3.20e-14).

También pasaron las pruebas C y 303 comprobaciones Lua dirigidas. Todo sigue
`implemented_partial`: faltan firmas completas, protocolos dtype/casting/order/
device/subclases, objetos/métodos ufunc, advertencias, estado flotante y todos
los modos de redondeo. Los escalares devuelven ndarrays tipados por diseño.
Estas mediciones no representan un porcentaje global de NumPy completado.

```sh
make -j4 full-test
make reference-test
```

Véanse [matemáticas unarias](unary_math.md), [creación](creation.md) e
[inventario](api_inventory.md). Los hashes se encuentran en
[pinned source hashes](https://github.com/48hoursnonstop/luaray/blob/main/compatibility/numpy-source.sha256); se conserva la atribución BSD de NumPy.

## Representar enteros como texto

`lr.binary_repr(valor, ancho)` escribe dígitos binarios. Con valores
negativos, el ancho selecciona el complemento a dos y se comprueba que
el resultado quepa. `lr.base_repr(valor, base, relleno)` escribe dígitos
en mayúsculas para bases de 2 a 36. El relleno positivo agrega esa cantidad
de ceros. Los valores reales se truncan hacia cero en `base_repr`. Los arrays
de punto flotante se convierten a números Lua antes del cálculo.

```lua
local lr = require("luaray")
assert(lr.binary_repr(-3, 5) == "11101")
assert(lr.base_repr(255, 16, 2) == "00FF")
local maximo = lr.fromstring("18446744073709551615", {dtype = "uint64", sep = " "})
assert(lr.base_repr(maximo:get(1, lr.ellipsis), 16) == "FFFFFFFFFFFFFFFF")
```

Usa un array entero de dimensión cero para conservar todo el rango de `uint64`.

## Elegir la conversión y el orden de memoria

Las operaciones nativas elemento a elemento como `add`, `sqrt` y
`divmod` admiten una regla `casting` y una opción `order`. Las reglas de
conversión son `"no"`, `"equiv"`, `"safe"`, `"same_kind"` y `"unsafe"`.
Una regla explícita comprueba las conversiones hacia el bucle seleccionado
y hacia cualquier arreglo que pases en `out`.

Usa `"C"` para ordenar por filas, `"F"` para ordenar por columnas,
`"A"` para ordenar por columnas si todos los operandos tienen orden
Fortran contiguo y `"K"` para conservar el orden que determina el
iterador. El valor predeterminado es `"K"`. Si pasas `out`, sus strides
determinan dónde se guardan los valores.

```lua
local a = lr.array({{1.5, 2.5}, {3.5, 4.5}})
local column_major = lr.add(a, a, {order = "F"})
assert(column_major.flags.f_contiguous)

local out = lr.zeros({2, 2}, "int16")
assert(rawequal(lr.add(a, a, {out = out, casting = "unsafe"}), out))
assert(lr.array_equal(out, {{3, 5}, {7, 9}}))
```

## Elegir el tipo del cálculo

Pasa `dtype` para elegir el tipo numérico que produce el bucle nativo.
El dtype de `out` controla cómo se guarda el resultado. Puedes combinarlos
con `casting` y `where`. En operaciones con dos salidas, `dtype` fija el
tipo de ambas. Por ejemplo, `modf` admite esta opción, mientras que
`frexp` exige una salida real y un exponente entero.

```lua
local bytes = lr.array({200, 255}, "uint8")
local widened = lr.add(bytes, 300, {dtype = lr.types.float32})
assert(widened.dtype == "float32")
assert(lr.array_equal(widened, {500, 555}))
```

## Fijar una firma del bucle

Usa `signature` para fijar los dtypes de entrada y salida del bucle.
Puedes pasar códigos de dtype unidos por `->` o una lista con una
posición por entrada y salida. En una lista, usa `false` para dejar
una posición abierta a la promoción. `sig` es un alias.

```lua
local fraction, exponent = lr.frexp(lr.array({1.5, 16}, "float64"), {
  signature = {lr.types.float64, lr.types.float64, lr.types.int32}
})
assert(lr.array_equal(fraction, {0.75, 0.5}))
assert(lr.array_equal(exponent, {1, 5}))
```

## Usar una operación como ufunc

`lr.ufunc("add")` devuelve un descriptor invocable para una operación
nativa. Consulta `nin` y `nout` para saber cuántas entradas y salidas tiene,
`identity` para su identidad de reducción cuando existe, y `types` para
obtener una copia de las firmas de sus rutinas nativas.

```lua
local lr = require("luaray")
local sumar = lr.ufunc("add")
assert(sumar.nin == 2 and sumar.nout == 1 and sumar.identity == 0)
assert(lr.array_equal(sumar({1, 2}, {3, 4}), {4, 6}))

local a = lr.array({{1, 2}, {3, 4}})
assert(lr.array_equal(sumar:reduce(a), {4, 6}))
assert(sumar:reduce(a, {axis = false}) == 10)
local pares = sumar:outer({1, 2}, {10, 20, 30})
assert(lr.array_equal(pares, {{11, 21, 31}, {12, 22, 32}}))
```

Las ufuncs binarias ofrecen `outer`. Usa `reduce` para obtener un resultado
por corte, `accumulate` para los resultados intermedios y `reduceat` para
segmentos. El eje predeterminado es 1. Si la reducción admite varios ejes,
`axis = false` los selecciona todos. La suma, la multiplicación y las
operaciones de mínimo y máximo admiten los tres métodos.

```lua
local lr = require("luaray")
local valores = lr.array({5, 3, 7, 2}, "int16")
assert(lr.array_equal(lr.ufunc("minimum"):accumulate(valores), {5, 3, 3, 2}))
assert(lr.array_equal(lr.ufunc("maximum"):reduceat(valores, {1, 3}), {5, 7}))
```

Los mínimos y máximos acumulados conservan por defecto el dtype de
entrada. `fmin` y `fmax` eligen el valor válido al compararlo con NaN o NaT.
Los ejes e índices usan posiciones de base uno. Las posiciones negativas
cuentan desde el final.

`logical_and`, `logical_or` y `logical_xor` también ofrecen las tres
operaciones. `logical_xor:reduce` devuelve verdadero cuando hay una
cantidad impar de valores verdaderos seleccionados. Usa `initial` para
incluir un valor lógico inicial.

```lua
local lr = require("luaray")
local xor = lr.ufunc("logical_xor")
assert(not xor:reduce({true, false, true}))
assert(xor:reduce({true, false, true}, {initial = true}))
assert(lr.array_equal(xor:accumulate({1, 1, 0, 1}), {true, false, false, true}))
```

### Reducir enteros por eje

Usa `bitwise_and` para obtener los bits comunes a todas las entradas y
`bitwise_or` para reunir los bits presentes en al menos una. Con
`bitwise_xor`, cada aparición de un bit cambia su estado. Los tres
aceptan booleanos y enteros. Conservan el dtype de entrada por defecto.

```lua
local lr = require("luaray")
local permisos = lr.array({7, 3, 1, 5}, "uint8")
local comunes = lr.ufunc("bitwise_and")
local union = lr.ufunc("bitwise_or")
assert(comunes:reduce(permisos) == 1)
assert(lr.array_equal(union:accumulate(permisos), {7, 7, 7, 7}))
assert(lr.array_equal(union:reduceat(permisos, {1, 3}), {7, 5}))
assert(comunes:reduce(lr.empty({0}, "uint8")) == 255)
```

`reduce` combina los valores del eje elegido. `accumulate` conserva cada
resultado intermedio. En `reduceat`, los índices empiezan en uno y marcan
el inicio de cada tramo. Si el índice siguiente es igual o menor, ese
tramo solo toma su primer elemento.

`gcd` calcula el máximo común divisor y `lcm` el mínimo común múltiplo.
Ambos requieren un dtype de cálculo entero. Elige un tipo más ancho si
el resultado puede superar el límite del tipo original.

```lua
local lr = require("luaray")
local periodos = lr.array({{6, 9, 12}, {10, 15, 20}}, "int16")
local mcd, mcm = lr.ufunc("gcd"), lr.ufunc("lcm")
assert(lr.array_equal(mcd:reduce(periodos, -1), {3, 5}))
local seleccion = lr.array({true, false, true})
local ciclos = mcm:reduce(periodos, {
  axis = 2, dtype = "int64", where = seleccion, initial = 1
})
assert(lr.array_equal(ciclos, {12, 20}))
```

`lcm:reduce` admite como máximo un eje y requiere `initial` cuando
el eje está vacío o se usa una máscara. Sin valor inicial, conserva
el signo de un elemento único. `gcd:reduce` parte de cero.

`dtype` controla el cálculo y `out` señala el destino. Con AND, una
salida booleana convierte el valor inicial de todos los bits activos en
`true`, que vuelve al cálculo entero como 1. Para conservar todos los bits
de un resultado `uint64` mayor que `math.maxinteger`, usa `keepdims = true`
o una salida de tipo `uint64`.

### Reducir valores en orden

La resta parte del primer valor y resta los siguientes de izquierda a
derecha. Usa `accumulate` para ver el saldo después de cada operación.
Para iniciar un saldo nuevo en las posiciones 1 y 3, pasa esos índices
iniciales a `reduceat`.

```lua
local lr = require("luaray")
local sub = lr.ufunc("subtract")
local x = lr.array({20, 5, 2, 1}, "int16")
assert(sub:reduce(x) == 12)
assert(lr.array_equal(sub:accumulate(x), {20, 15, 13, 12}))
assert(lr.array_equal(sub:reduceat(x, {1, 3}), {15, 1}))
```

Una reducción en orden admite como máximo un eje. Usa `initial` para
fijar el saldo de partida. La resta requiere ese valor si hay una máscara
o si el eje que se reduce está vacío. Aquí cada fila parte de 30 y omite
la columna central.

```lua
local lr = require("luaray")
local x = lr.array({{20, 5, 2}, {15, 3, 1}}, "int16")
local y = lr.ufunc("subtract"):reduce(x, {
  axis = 2, initial = 30, where = lr.array({true, false, true}),
  keepdims = true
})
assert(lr.array_equal(y, {{8}, {14}}))
assert(lr.ufunc("power"):reduce({2, -1}, {dtype = "float64"}) == 0.5)
```

`dtype` elige el tipo de cálculo. Las potencias enteras rechazan exponentes
negativos. `out` puede compartir memoria con la entrada, incluso si es una
vista invertida.

| Operaciones | Reglas de reducción |
| --- | --- |
| `subtract`, `divide`, `floor_divide`, `remainder`, `fmod`, `power`, `float_power` | Conservan el orden. Por defecto, la división real de enteros da un resultado de punto flotante. |
| `left_shift`, `right_shift`, `copysign`, `arctan2`, `heaviside`, `nextafter` | Conservan el orden. Cada paso usa el resultado anterior como operando izquierdo. |
| `equal`, `not_equal`, `less`, `less_equal`, `greater`, `greater_equal` | Usa entradas booleanas. El valor acumulado también es booleano. |
| `hypot`, `logaddexp`, `logaddexp2` | Admiten varios ejes. Para cortes vacíos, `hypot` devuelve cero y las sumas logarítmicas devuelven infinito negativo. |
| `fmin`, `fmax` | Admiten varios ejes. Pasa `initial` si hay máscaras o ejes de reducción vacíos. |
| `ldexp` | Solo admite `reduce`. Combina un acumulador de punto flotante con exponentes enteros. |

Las demás filas también admiten `accumulate` y `reduceat` sobre un eje.
Consulta la [validación](development/validation.md) para ver las diferencias
observadas en `power`, `arctan2` y `ldexp` con algunas optimizaciones de
NumPy para esta CPU.

### Consultar la resolución de dtypes antes de calcular

`operacion:resolve_dtypes(dtypes, opciones)` devuelve una tabla ordenada
con los descriptores de entrada y salida de la rutina nativa. Indica
nombres o descriptores para las entradas tipadas. Un entero, flotante
o complejo Lua indica un escalar débil. La resolución usa su tipo
con independencia de su magnitud.

```lua
local lr = require("luaray")
local sumar = lr.ufunc("add")
local promovidos = sumar:resolve_dtypes({lr.types.int32, "float32"})
assert(promovidos[1] == lr.types.float64 and promovidos[3] == lr.types.float64)
local debil = sumar:resolve_dtypes({lr.types.float32, 0.0})
assert(debil[1] == lr.types.float32 and debil[3] == lr.types.float32)
```

Las posiciones de salida se pueden omitir o indicar con `false`. Un
dtype en una posición de salida comprueba si la rutina elegida puede
convertirse a ese dtype. La regla `casting` vale `"same_kind"` por defecto.
Las ufuncs binarias admiten entradas débiles y tipadas en la misma llamada.
Los descriptores muestran las rutinas que ejecuta LuaRay, incluido
`signbit` directo para enteros y booleanos.

Pasa `signature` para consultar un bucle específico sin ejecutarlo.
Los dtypes de salida dados en la primera lista se comprueban como
destinos de conversión. La firma permite exigir los dtypes del cálculo.

```lua
local lr = require("luaray")
local types = lr.ufunc("add"):resolve_dtypes({"int16", "int16"}, {
  signature = {"float32", "float32", "float32"}
})
assert(types[1] == lr.types.float32 and types[3] == lr.types.float32)
```

### Actualizar elementos por índice

`operacion:at(array, selector, operando)` aplica una ufunc binaria a una
selección. Omite `operando` para una ufunc unaria. Cada resultado se escribe
en el array original, también al operar sobre vistas. Un índice repetido
usa el resultado de la actualización anterior.

```lua
local lr = require("luaray")
local clases = lr.zeros({4}, "int32")
lr.ufunc("add"):at(clases, lr.array({1, 1, 4}), {2, 3, 5})
assert(lr.array_equal(clases, {5, 0, 0, 5}))
lr.ufunc("negative"):at(clases, lr.slice(2, 5))
assert(lr.array_equal(clases, {5, 0, 0, -5}))
```

Puedes usar un entero, un intervalo, un array entero o una máscara
booleana como selector. Para varias dimensiones, usa una tabla Lua
de selectores. Los índices y operandos que comparten memoria con el
destino se leen de copias. Los índices inválidos y las formas
incompatibles se comprueban antes de escribir.
Si una operación genera un error aritmético a mitad del recorrido,
se conservan las actualizaciones ya completadas.
